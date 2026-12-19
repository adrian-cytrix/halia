import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/models/expense.dart';
import 'package:halia/domain/models/income.dart';
import 'package:halia/presentation/bloc/expense/expense_bloc.dart';
import 'package:halia/presentation/bloc/income/income_bloc.dart';
import 'package:mocktail/mocktail.dart';

import 'harness.dart';

final groceries = Expense(
  id: 'e2',
  amount: php('80'),
  categoryId: 'c1',
  date: today,
  note: 'Groceries',
  budgetId: '',
  accountId: 'a2',
);

final interest = Income(
  id: 'i2',
  amount: php('5'),
  categoryId: 'interest',
  date: today,
  note: 'Interest',
  accountId: 'a2',
);

Future<void> pickWallet(WidgetTester tester, String name) async {
  await tester.tap(find.text('All wallets'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(name).last);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(Harness.registerFallbacks);

  testWidgets('history shows one wallet only', (tester) async {
    final h = Harness();
    when(() => h.expenses.state).thenReturn(ExpenseLoaded([lunch, groceries]));
    when(() => h.incomes.state).thenReturn(IncomeLoaded([salary, interest]));
    await h.pump(tester, location: '/history');
    expect(find.textContaining('Lunch'), findsOneWidget);
    expect(find.textContaining('Groceries'), findsOneWidget);

    await pickWallet(tester, 'Savings');
    expect(find.textContaining('Lunch'), findsNothing);
    expect(find.textContaining('Groceries'), findsOneWidget);
    expect(find.textContaining('Interest'), findsOneWidget);
    // Money moved into the wallet stays listed.
    expect(find.text('Wallet to Savings'), findsOneWidget);
    // The month's net is that wallet's: 5 in, 80 out.
    expect(find.text('-₱75.00'), findsOneWidget);

    await tester.tap(find.text('Expenses'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Groceries'), findsOneWidget);
    expect(find.textContaining('Interest'), findsNothing);
  });

  testWidgets('analytics narrows to one wallet', (tester) async {
    final h = Harness();
    await h.pump(tester, location: '/analytics');
    expect(
      find.text("₱1,879.50 left from this month's income"),
      findsOneWidget,
    );

    await pickWallet(tester, 'Savings');
    expect(find.text('No spending from this wallet'), findsOneWidget);

    await tester.tap(find.text('Income & expenses'));
    await tester.pumpAndSettle();
    expect(find.text('You kept ₱1,879.50, 94% of income'), findsNothing);
  });

  testWidgets('analytics wallet picker fits a computer window', (tester) async {
    final h = Harness();
    await h.pump(tester, location: '/analytics', size: const Size(1040, 600));
    expect(find.text('All wallets'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await h.pump(tester, location: '/analytics', size: const Size(1500, 735));
    expect(tester.takeException(), isNull);
  });
}
