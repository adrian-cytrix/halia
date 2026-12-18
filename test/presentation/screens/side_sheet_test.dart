import 'package:flutter_test/flutter_test.dart';
import 'package:halia/presentation/router/routes.dart';
import 'package:halia/presentation/widgets/side_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import 'harness.dart';

void main() {
  setUpAll(Harness.registerFallbacks);

  /// The route the expense form's title stands in.
  ModalRoute<Object?> routeOf(WidgetTester tester, String title) =>
      ModalRoute.of(tester.element(find.text(title).last))!;

  for (final (name, title) in [
    (Routes.addExpense.name, 'New expense'),
    (Routes.addIncome.name, 'New income'),
    (Routes.trade.name, 'Trade'),
    (Routes.cashDividend.name, 'Cash dividend'),
  ]) {
    testWidgets('$title opens as a side sheet on desktop', (tester) async {
      final h = Harness();
      await h.pump(tester, size: const Size(1500, 735));
      await h.push(tester, name);

      expect(routeOf(tester, title), isA<RawSideSheetRoute<Object?>>());
      // The page underneath still shows through.
      expect(find.text('Wallet', skipOffstage: false), findsWidgets);
      // The sheet stands at the right edge, SideSheetPage.width wide.
      final rect = tester.getRect(find.byType(MinimalScaffold).last);
      expect(rect.right, 1500);
      expect(rect.width, SideSheetPage.width);

      // Its close x shuts it.
      await tester.tap(find.bySemanticsLabel('Close').last);
      await tester.pumpAndSettle();
      expect(find.text(title), findsNothing);
    });
  }

  testWidgets('the form is a full page on a phone', (tester) async {
    final h = Harness();
    await h.pump(tester);
    await h.push(tester, Routes.addExpense.name);

    final route = routeOf(tester, 'New expense');
    expect(route, isA<PageRoute<Object?>>());
    expect(route, isNot(isA<RawSideSheetRoute<Object?>>()));
    expect(tester.getRect(find.byType(MinimalScaffold).last).width, 390);
  });

  testWidgets('an existing expense opens in the sheet too', (tester) async {
    final h = Harness();
    await h.pump(tester, size: const Size(1280, 800));
    await h.push(
      tester,
      Routes.editExpense.name,
      pathParameters: {'expenseId': lunch.id},
    );
    expect(routeOf(tester, 'Edit expense'), isA<RawSideSheetRoute<Object?>>());
  });
}
