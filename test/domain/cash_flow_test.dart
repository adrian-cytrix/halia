import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/analytics/cash_flow.dart';
import 'package:halia/domain/analytics/cash_flow_commentary.dart';
import 'package:halia/domain/analytics/period.dart';
import 'package:halia/domain/analytics/spending_breakdown.dart';
import 'package:halia/domain/models/account.dart';
import 'package:halia/domain/models/expense.dart';
import 'package:halia/domain/models/income.dart';
import 'package:halia/domain/models/transfer.dart';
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
  Income i(String amount, DateTime d, {String cat = 'salary'}) => Income(
    id: 'i${n++}',
    amount: m(amount),
    categoryId: cat,
    date: d,
    accountId: 'a1',
  );
  Account acc(String balance) => Account(
    id: 'a1',
    name: 'Wallet',
    type: AccountType.wallet,
    balance: m(balance),
    iconKey: 'wallet',
    colorHex: 0,
  );
  final now = DateTime(2026, 12, 5);

  test('monthly totals start at the first record', () {
    final f = CashFlow(
      expenses: [
        e('100', DateTime(2026, 11, 15)),
        e('50', DateTime(2026, 12, 2)),
      ],
      incomes: [i('1000', DateTime(2026, 11, 30))],
      accounts: [acc('850')],
      currency: Currency.php,
      now: now,
    );
    final months = f.months(6);
    expect(months.map((x) => x.month.month), [11, 12]);
    expect(months.first.net, m('900'));
    expect(months.last.net, m('-50'));
    expect(f.lateIncomeLastMonth()?.amount, m('1000'));
    // November began mid-month, so it isn't a full month.
    expect(f.fullMonthsBefore, isEmpty);
  });

  test('balances are worked back from today through the records', () {
    final f = CashFlow(
      expenses: [e('100', DateTime(2026, 12, 2))],
      incomes: [i('500', DateTime(2026, 12, 1))],
      accounts: [acc('1400')],
      transfers: [
        Transfer(
          id: 't',
          fromAccountId: 'loan',
          toAccountId: 'a1',
          amount: m('200'),
          date: DateTime(2026, 12, 3),
        ),
      ],
      currency: Currency.php,
      now: now,
    );
    final days = f.dailyBalance(DateTime(2026, 11, 30));
    expect(days.first.$2, m('800'));
    expect(days[1].$2, m('1300'));
    expect(days[2].$2, m('1200'));
    expect(days[3].$2, m('1400'));
    expect(days.last.$2, m('1400'));
  });

  test('days the records cannot explain are left out', () {
    // 5,000 came in on 10 Nov but only 1,000 is in the account today: the
    // balance was typed in after the fact, so before 10 Nov the worked-back
    // total would be negative.
    final f = CashFlow(
      expenses: [e('100', DateTime(2026, 11, 3))],
      incomes: [i('5000', DateTime(2026, 11, 10))],
      accounts: [acc('1000')],
      currency: Currency.php,
      now: now,
    );
    final days = f.explainedBalance(DateTime(2026, 11, 1));
    expect(days.first.$1, DateTime(2026, 11, 10));
    expect(days.every((d) => !d.$2.isNegative), isTrue);
    expect(days.last.$2, m('1000'));
  });

  test('commentary does not show percentages of a tiny income', () {
    final f = CashFlow(
      expenses: [e('3000', DateTime(2026, 12, 2))],
      incomes: [i('7', DateTime(2026, 12, 1), cat: 'other')],
      accounts: [acc('1000')],
      currency: Currency.php,
      now: now,
    );
    final lines = CashFlowCommentary(
      f,
      year: false,
      format: (v) => v.toString(),
      incomeName: (id) => id,
      expenseName: (id) => id,
    ).build();
    expect(lines.first.tone, CommentTone.bad);
    for (final l in lines) {
      expect(l.title + l.message, isNot(matches(RegExp(r'\d{4,}%'))));
    }
    expect(lines.map((l) => l.title), contains('food is the biggest expense'));
  });

  test('breakdown by weekday, week and habit', () {
    final b = SpendingBreakdown(
      [
        e('70', DateTime(2026, 12, 5)), // Saturday
        e('30', DateTime(2026, 12, 1), cat: 'bus'), // Tuesday
        e('20', DateTime(2026, 12, 2), cat: 'bus'),
      ],
      currency: Currency.php,
      from: DateTime(2026, 12),
      to: now,
    );
    final w = b.weekdayAverages();
    expect(w[5], m('70'));
    expect(w[1], m('30'));
    expect(b.habits().first.categoryId, 'food');
    expect(b.habits().last.average, m('25'));
    final weeks = b.byWeek(['food']);
    expect(weeks.first.label, '1–6');
    expect(weeks.first.byCategory[SpendingBreakdown.other], m('50'));
    expect(weeks.length, 5);
  });

  periods();
}

void periods() {
  test('an earlier month is named and ends on its last day', () {
    final today = DateTime(2026, 12, 6);
    final p = AnalyticsPeriod(year: false, anchor: today, today: today);
    expect(p.current, isTrue);
    expect(p.name, 'This month');
    final nov = p.shift(-1);
    expect(nov.current, isFalse);
    expect(nov.end, DateTime(2026, 11, 30));
    expect(nov.span, 'in November 2026');
    expect(nov.previousName, 'October 2026');
    final y = AnalyticsPeriod(
      year: true,
      anchor: DateTime(2025, 3),
      today: today,
    );
    expect(y.end, DateTime(2025, 12, 31));
    expect(y.name, '2025');
  });

  test('balances for an earlier month still start from today', () {
    Money m(String s) => Money.parse(s, Currency.php);
    final f = CashFlow(
      expenses: [
        Expense(
          id: 'x',
          amount: m('100'),
          categoryId: 'food',
          date: DateTime(2026, 12, 2),
          budgetId: '',
          accountId: 'a1',
        ),
      ],
      incomes: const [],
      accounts: [
        Account(
          id: 'a1',
          name: 'W',
          type: AccountType.wallet,
          balance: m('900'),
          iconKey: 'wallet',
          colorHex: 0,
        ),
      ],
      currency: Currency.php,
      now: DateTime(2026, 12, 6),
      asOf: DateTime(2026, 11, 30),
    );
    final days = f.dailyBalance(DateTime(2026, 11, 29));
    expect(days.last.$1, DateTime(2026, 11, 30));
    expect(days.last.$2, m('1000'));
  });
}
