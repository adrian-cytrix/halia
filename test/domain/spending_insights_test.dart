import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/analytics/spending_insights.dart';
import 'package:halia/domain/models/budget_goal.dart';
import 'package:halia/domain/models/expense.dart';
import 'package:halia/domain/models/income.dart';
import 'package:halia/domain/money/money.dart';

void main() {
  Money m(String s) => Money.parse(s, Currency.php);
  var n = 0;
  Expense e(String amount, DateTime d, {String cat = 'food'}) => Expense(
    id: 'e${n++}',
    amount: m(amount),
    categoryId: cat,
    date: d,
    budgetId: '',
    accountId: 'a1',
  );
  final now = DateTime(2026, 12, 5);

  // Oct and Nov: 1,000 by the 5th, 3,000 for the whole month.
  final history = [
    e('1', DateTime(2026, 10, 1)),
    for (final mo in [10, 11]) ...[
      e('1000', DateTime(2026, mo, 3)),
      e('2000', DateTime(2026, mo, 20), cat: 'bills'),
    ],
  ];

  test('pace compares with the same day of earlier months', () {
    final i = SpendingInsights(
      expenses: [...history, e('1500', DateTime(2026, 12, 2))],
      incomes: const [],
      budgets: const [],
      currency: Currency.php,
      now: now,
    );
    expect(i.hasHistory, isTrue);
    expect(i.spentSoFar, m('1500'));
    expect(i.usualByToday, m('1000.50'));
    expect(i.aheadOfUsual, m('499.50'));
    expect(i.usualMonth, m('3000.50'));
    expect(i.projectedMonth, m('3500'));
    final c = i.categoriesAboveUsual.single;
    expect(c.categoryId, 'food');
    expect(c.now - c.usual, m('499.50'));
  });

  test('a month tracked from the 1st counts as history', () {
    final i = SpendingInsights(
      expenses: [
        e('1000', DateTime(2026, 11, 1)),
        e('100', DateTime(2026, 12, 1)),
      ],
      incomes: const [],
      budgets: const [],
      currency: Currency.php,
      now: now,
    );
    expect(i.usualByToday, m('1000'));
  });

  test('a month tracked from partway through is not history', () {
    final i = SpendingInsights(
      expenses: [
        e('50', DateTime(2026, 11, 12)),
        e('100', DateTime(2026, 12, 1)),
      ],
      incomes: const [],
      budgets: const [],
      currency: Currency.php,
      now: now,
    );
    expect(i.hasHistory, isFalse);
  });

  test('no history projects from the daily rate', () {
    final i = SpendingInsights(
      expenses: [e('500', DateTime(2026, 12, 1))],
      incomes: const [],
      budgets: const [],
      currency: Currency.php,
      now: now,
    );
    expect(i.hasHistory, isFalse);
    expect(i.projectedMonth, m('3100'));
    expect(i.categoriesAboveUsual, isEmpty);
  });

  test('left over and per day from this month income', () {
    final i = SpendingInsights(
      expenses: [e('1000', DateTime(2026, 12, 2))],
      incomes: [
        Income(
          id: 'i1',
          amount: m('7200'),
          categoryId: 'salary',
          date: DateTime(2026, 12, 1),
          accountId: 'a1',
        ),
      ],
      budgets: const [],
      currency: Currency.php,
      now: now,
    );
    expect(i.leftOver, m('6200'));
    expect(i.daysLeft, 26);
    expect(i.perDayToBreakEven, m('238.46'));
  });

  test('a budget spent faster than its days is flagged', () {
    final b = BudgetGoal(
      id: 'b1',
      name: 'Food',
      targetAmount: m('3100'),
      spent: m('1000'),
      startDate: DateTime(2026, 12, 1),
      endDate: DateTime(2026, 12, 31),
    );
    final i = SpendingInsights(
      expenses: const [],
      incomes: const [],
      budgets: [b],
      currency: Currency.php,
      now: now,
    );
    final r = i.budgetsAtRisk.single;
    expect(r.projected, m('6200'));
    expect(r.daysLeft, 26);
    expect(r.perDayLeft, m('80.76'));
  });
}
