import 'package:flutter/widgets.dart' show ValueKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/models/personal_asset.dart';
import 'package:halia/presentation/bloc/asset/asset_bloc.dart';
import 'package:halia/presentation/bloc/expense/expense_bloc.dart';
import 'package:halia/presentation/bloc/income/income_bloc.dart';
import 'package:halia/presentation/router/routes.dart';
import 'package:halia/presentation/screens/assets_screen.dart';
import 'package:minimal_ui/minimal_ui.dart';
import 'package:mocktail/mocktail.dart';

import 'harness.dart';

void main() {
  setUpAll(Harness.registerFallbacks);

  test('life in years', () {
    expect(parseLifeYears('3'), 36);
    expect(parseLifeYears('2.5'), 30);
    expect(parseLifeYears('0'), isNull);
    expect(lifeYearsText(36), '3');
    expect(lifeYearsText(30), '2.5');
    expect(formatLife(36), '3 years');
    expect(formatLife(30), '2 years 6 months');
    expect(formatLife(6), '6 months');
  });

  testWidgets('the assets page shows cost, depreciation and net', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester, location: '/assets');
    expect(find.text('Laptop'), findsOneWidget);
    expect(find.text('COST'), findsWidgets);
    expect(find.text('ACCUM. DEPR.'), findsOneWidget);
    expect(find.text('NET'), findsOneWidget);
    expect(find.text('₱22,290.00'), findsWidgets);
  });

  testWidgets('an asset shows its monthly history', (tester) async {
    final h = Harness();
    await h.pump(tester);
    await h.push(tester, Routes.asset.name, pathParameters: {'assetId': 'as1'});
    expect(find.text('18 May 2026'), findsOneWidget);
    expect(find.text('₱619.17'), findsWidgets);
    expect(find.text('18 Apr 2026 (bought)'), findsOneWidget);
  });

  testWidgets('an asset already owned is added without an account', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester);
    await h.push(tester, Routes.addAsset.name);
    await tester.enterText(find.byType(MinimalTextField).at(0), 'Ref');
    await tester.enterText(find.byType(MinimalTextField).at(1), '15000');
    await tester.enterText(find.byType(MinimalTextField).at(2), '5');
    await tester.pump();
    await tester.tap(find.text('Save asset'));
    await tester.pumpAndSettle();
    final a =
        (verify(() => h.assets.add(captureAny())).captured.last as SaveAsset)
            .asset;
    expect(a.name, 'Ref');
    expect(a.cost, php('15000'));
    expect(a.usefulLifeMonths, 60);
    expect(a.expenseId, '');
  });

  testWidgets('an expense tracked as an asset records it on that date', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester);
    await h.push(tester, Routes.addExpense.name);
    await tester.enterText(find.byType(MinimalTextField).first, '15000');
    await tester.tap(find.widgetWithText(MinimalSelect<String>, 'Who paid?'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gemma paid it directly').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(MinimalTextField, 'Note'),
      'Refrigerator',
    );
    await tester.ensureVisible(find.byType(MinimalSwitch));
    await tester.tap(find.byType(MinimalSwitch));
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('asset-life')), '5');
    await tester.pump();
    await tester.tap(find.text('Save expense'));
    await tester.pumpAndSettle();

    final e =
        (verify(() => h.expenses.add(captureAny())).captured.last as AddExpense)
            .expense;
    final a =
        (verify(() => h.assets.add(captureAny())).captured.last as SaveAsset)
            .asset;
    expect(a.id, assetIdForExpense(e.id));
    expect(a.expenseId, e.id);
    expect(a.name, 'Refrigerator');
    expect(a.cost, php('15000'));
    expect(a.usefulLifeMonths, 60);
    expect(e.paidByLender, isTrue);
  });

  testWidgets('selling an asset records the money and the sale', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester);
    await h.push(tester, Routes.asset.name, pathParameters: {'assetId': 'as1'});
    await tester.tap(find.text('Sell or dispose'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(MinimalTextField, 'Sold for (PHP)'),
      '15000',
    );
    await tester.pump();
    await tester.tap(
      find.widgetWithText(MinimalSelect<String>, 'Money received into'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wallet').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Take off my assets'));
    await tester.pumpAndSettle();

    final i =
        (verify(() => h.incomes.add(captureAny())).captured.last as AddIncome)
            .income;
    expect(i.amount, php('15000'));
    expect(i.accountId, 'a1');
    expect(i.note, 'Sold Laptop');
    final a =
        (verify(() => h.assets.add(captureAny())).captured.last as SaveAsset)
            .asset;
    expect(a.isSold, isTrue);
    expect(a.saleProceeds, php('15000'));
    expect(a.saleIncomeId, i.id);
  });

  testWidgets('a sold asset can be put back', (tester) async {
    final h = Harness();
    final sold = laptop.copyWith(
      soldOn: () => DateTime(2026, 10, 1),
      saleProceeds: () => php('15000'),
      saleIncomeId: 'asset-sale-as1',
    );
    when(() => h.assets.state).thenReturn(AssetLoaded([sold]));
    await h.pump(tester, location: '/assets');
    expect(find.text('SOLD OR DISPOSED'), findsOneWidget);
    await h.push(tester, Routes.asset.name, pathParameters: {'assetId': 'as1'});
    expect(find.text('Sell or dispose'), findsNothing);
    await tester.tap(find.textContaining('tap to undo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo sale'));
    await tester.pumpAndSettle();
    final d =
        verify(() => h.incomes.add(captureAny())).captured.last as DeleteIncome;
    expect(d.id, 'asset-sale-as1');
    final a =
        (verify(() => h.assets.add(captureAny())).captured.last as SaveAsset)
            .asset;
    expect(a.isSold, isFalse);
  });

  testWidgets('deleting a tracked expense removes its asset', (tester) async {
    final h = Harness();
    when(() => h.assets.state).thenReturn(
      AssetLoaded([
        laptop
            .copyWith(expenseId: lunch.id)
            .withId(assetIdForExpense(lunch.id)),
      ]),
    );
    await h.pump(tester);
    await h.push(
      tester,
      Routes.editExpense.name,
      pathParameters: {'expenseId': lunch.id},
    );
    expect(find.text('Useful life (years)'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    final d =
        verify(() => h.assets.add(captureAny())).captured.last as DeleteAsset;
    expect(d.id, assetIdForExpense(lunch.id));
  });
}

extension on PersonalAsset {
  PersonalAsset withId(String id) => PersonalAsset(
    id: id,
    name: name,
    cost: cost,
    acquiredOn: acquiredOn,
    usefulLifeMonths: usefulLifeMonths,
    expenseId: expenseId,
  );
}
