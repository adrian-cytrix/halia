import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/ledger/account_ledger.dart';
import 'package:halia/domain/ledger/statement_months.dart';
import 'package:halia/domain/models/account.dart';
import 'package:halia/domain/models/expense.dart';
import 'package:halia/domain/models/reconciliation.dart';
import 'package:halia/domain/money/money.dart';

void main() {
  final zero = Money.zero(Currency.php);

  Reconciliation to(int y, int m, int d, {bool open = false}) => Reconciliation(
    id: '$y-$m-$d',
    accountId: 'a1',
    statementDate: DateTime(y, m, d),
    endingBalance: zero,
    adjustment: zero,
    finishedAt: open ? null : DateTime(2027, 6),
  );

  /// "yyyy-mm-dd status", and "+" where a later statement covers the month.
  List<String> months(
    DateTime? firstRecord,
    List<Reconciliation> statements,
    DateTime today,
  ) => [
    for (final m in statementMonths(
      ledger: AccountLedger.build(
        account: Account(
          id: 'a1',
          name: 'Bank',
          type: AccountType.bank,
          balance: zero,
          iconKey: 'building-bank',
          colorHex: 0,
        ),
        expenses: [
          if (firstRecord != null)
            Expense(
              id: 'e1',
              amount: Money.parse('1', Currency.php),
              categoryId: 'food',
              date: firstRecord,
              budgetId: '',
              accountId: 'a1',
            ),
        ],
        incomes: const [],
        transfers: const [],
        loanEntries: const [],
        trades: const [],
        reconciliations: statements,
      ),
      reconciliations: statements,
      today: today,
    ))
      '${m.ending.toIso8601String().split('T').first} ${m.status.name}'
          '${m.isIncluded ? '+' : ''}',
  ];

  test('from the first record to the last full month', () {
    expect(months(DateTime(2026, 10, 9), const [], DateTime(2026, 12, 24)), [
      '2026-10-31 notDone',
      '2026-11-30 notDone',
    ]);
  });

  test('nothing is due in an account with no records, or a new one', () {
    expect(months(null, const [], DateTime(2026, 12, 24)), isEmpty);
    expect(
      months(DateTime(2026, 12, 2), const [], DateTime(2026, 12, 24)),
      isEmpty,
    );
  });

  test('a month is due the day after it ends', () {
    final first = DateTime(2026, 12, 2);
    expect(months(first, const [], DateTime(2026, 12, 31, 23)), isEmpty);
    expect(months(first, const [], DateTime(2027)), ['2026-12-31 notDone']);
  });

  test('done, in progress and still to do', () {
    expect(
      months(DateTime(2026, 9, 3), [
        to(2026, 11, 30, open: true),
        to(2026, 10, 31),
        to(2026, 9, 30),
      ], DateTime(2027, 1, 2)),
      [
        '2026-09-30 reconciled',
        '2026-10-31 reconciled',
        '2026-11-30 inProgress',
        '2026-12-31 notDone',
      ],
    );
  });

  test('one statement for several months covers the earlier ones', () {
    expect(
      months(DateTime(2026, 9, 3), [to(2026, 11, 30)], DateTime(2026, 12, 24)),
      [
        '2026-09-30 reconciled+',
        '2026-10-31 reconciled+',
        '2026-11-30 reconciled',
      ],
    );
  });

  test('statements that end mid-month stay on that day', () {
    expect(
      months(DateTime(2026, 11), [to(2026, 11, 15)], DateTime(2027, 1, 16)),
      ['2026-11-15 reconciled', '2026-12-15 notDone', '2027-01-15 notDone'],
    );
  });

  test('month ends follow the length of the month', () {
    expect(months(DateTime(2027, 2), [to(2027, 2, 28)], DateTime(2027, 5)), [
      '2027-02-28 reconciled',
      '2027-03-31 notDone',
      '2027-04-30 notDone',
    ]);
    expect(months(DateTime(2027), [to(2027, 1, 30)], DateTime(2027, 4)), [
      '2027-01-30 reconciled',
      '2027-02-28 notDone',
      '2027-03-30 notDone',
    ]);
  });

  test('the later of two statements in a month speaks for it', () {
    expect(
      months(DateTime(2026, 11), [
        to(2026, 11, 30, open: true),
        to(2026, 11, 15),
      ], DateTime(2026, 12, 24)),
      ['2026-11-30 inProgress'],
    );
  });

  test('a statement older than every record is still listed', () {
    expect(
      months(DateTime(2026, 11, 5), [to(2026, 10, 31)], DateTime(2026, 11, 9)),
      ['2026-10-31 reconciled'],
    );
  });
}
