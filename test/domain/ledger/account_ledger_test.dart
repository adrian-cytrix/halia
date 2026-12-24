import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/ledger/account_ledger.dart';
import 'package:halia/domain/ledger/reconcile_sheet.dart';
import 'package:halia/domain/ledger/statement_matcher.dart';
import 'package:halia/domain/ledger/statement_parser.dart';
import 'package:halia/domain/models/account.dart';
import 'package:halia/domain/models/expense.dart';
import 'package:halia/domain/models/income.dart';
import 'package:halia/domain/models/loan_entry.dart';
import 'package:halia/domain/models/reconciliation.dart';
import 'package:halia/domain/models/stock_transaction.dart';
import 'package:halia/domain/models/transfer.dart';
import 'package:halia/domain/money/money.dart';

void main() {
  Money m(String s) => Money.parse(s, Currency.php);
  DateTime nov(int d) => DateTime(2026, 11, d, 9);

  Account bank(String balance) => Account(
    id: 'a1',
    name: 'Bank',
    type: AccountType.bank,
    balance: m(balance),
    iconKey: 'building-bank',
    colorHex: 0,
  );
  Expense out(String id, int day, String amount, {String account = 'a1'}) =>
      Expense(
        id: id,
        amount: m(amount),
        categoryId: 'food',
        date: nov(day),
        budgetId: '',
        accountId: account,
      );

  AccountLedger ledger({
    String balance = '1000',
    List<Expense> expenses = const [],
    List<Transfer> transfers = const [],
    List<Reconciliation> reconciliations = const [],
  }) => AccountLedger.build(
    account: bank(balance),
    expenses: expenses,
    incomes: const [],
    transfers: transfers,
    loanEntries: const [],
    trades: const [],
    reconciliations: reconciliations,
  );

  Reconciliation recon(
    String id,
    int day,
    String ending, {
    bool open = false,
    String adjustment = '0',
  }) => Reconciliation(
    id: id,
    accountId: 'a1',
    statementDate: DateTime(2026, 11, day),
    endingBalance: m(ending),
    adjustment: m(adjustment),
    finishedAt: open ? null : DateTime(2026, 12),
  );
  ClearedEntry tick(String reconId, String expenseId, String amount) =>
      ClearedEntry(
        reconciliationId: reconId,
        entryKey: 'expense:$expenseId',
        amount: m(amount),
      );

  group('ledger', () {
    test('every kind of record, both ways, ending on the balance', () {
      Transfer move(String id, String from, String to, String amount) =>
          Transfer(
            id: id,
            fromAccountId: from,
            toAccountId: to,
            amount: m(amount),
            date: nov(3),
          );
      final l = AccountLedger.build(
        account: bank('1000'),
        expenses: [
          out('e1', 1, '100'),
          out('e2', 1, '5', account: 'a2'),
        ],
        incomes: [
          Income(
            id: 'i1',
            amount: m('0.10'),
            categoryId: 'salary',
            date: nov(2),
            accountId: 'a1',
          ),
        ],
        transfers: [
          move('t1', 'a1', 'a2', '50'),
          move('t2', 'a2', 'a1', '20'),
          move('t3', 'a2', 'a3', '7'),
          move('recovered-1', 'a1', 'a2', '0'),
        ],
        loanEntries: [
          LoanEntry(
            id: 'l1',
            loanId: 'sam',
            kind: LoanEntryKind.repay,
            accountId: 'a1',
            amount: m('30'),
            date: nov(4),
          ),
        ],
        trades: [
          StockTransaction(
            id: 's1',
            symbol: 'COL',
            shares: 10,
            price: Decimal.one,
            averageCost: Decimal.one,
            type: StockTransactionType.buy,
            date: nov(5),
            accountId: 'a1',
            totalWithFees: m('10.05'),
          ),
        ],
        reconciliations: const [],
      );
      expect(
        [for (final r in l.rows) (r.entry.key, r.entry.amount.amount)],
        [
          ('expense:e1', Decimal.parse('-100')),
          ('income:i1', Decimal.parse('0.1')),
          ('transfer:t1', Decimal.parse('-50')),
          ('transfer:t2', Decimal.parse('20')),
          ('loan:l1', Decimal.parse('-30')),
          ('trade:s1', Decimal.parse('-10.05')),
        ],
      );
      expect(l.opening, m('1169.95'));
      expect(l.rows.first.balance, m('1069.95'));
      expect(l.rows.last.balance, m('1000'));
    });

    test('an account with no records opens at its balance', () {
      final l = ledger();
      expect(l.rows, isEmpty);
      expect(l.opening, m('1000'));
    });
  });

  group('sheet', () {
    test('difference closes as entries are ticked', () {
      // Opening 1130; the statement of 10 Nov saw e1 and e2 only.
      final l = ledger(
        expenses: [
          out('e1', 1, '100'),
          out('e2', 9, '20'),
          out('e3', 25, '10'),
        ],
      );
      ReconcileSheet sheet(List<ClearedEntry> cleared) => ReconcileSheet.build(
        ledger: l,
        reconciliations: [recon('r1', 10, '1010', open: true)],
        cleared: cleared,
        today: DateTime(2026, 12, 5),
      );
      final before = sheet(const []);
      expect(before.beginning, m('1130'));
      expect(before.difference, m('-120'));
      expect(before.candidates.map((e) => e.id), ['e1', 'e2']);
      final after = sheet([tick('r1', 'e1', '-100'), tick('r1', 'e2', '-20')]);
      expect(after.clearedBalance, m('1010'));
      expect(after.difference, m('0'));
    });

    test('the next one begins where the last ended, adjustment included', () {
      final s = ReconcileSheet.build(
        ledger: ledger(
          expenses: [out('e1', 1, '100'), out('e2', 20, '20')],
          reconciliations: [recon('r1', 10, '1020', adjustment: '-5')],
        ),
        reconciliations: [recon('r1', 10, '1020', adjustment: '-5')],
        cleared: [tick('r1', 'e1', '-100')],
        today: DateTime(2026, 12, 5),
      );
      expect(s.ledger.opening, m('1125'));
      expect(s.beginning, m('1020'));
      expect(s.drift, m('0'));
      expect(s.difference, isNull);
      expect(s.ledger.entries.map(s.statusOf), [
        EntryStatus.reconciled,
        EntryStatus.reconciled,
        EntryStatus.uncleared,
      ]);
    });

    test('an edit after finishing shows as changed and as drift', () {
      final s = ReconcileSheet.build(
        ledger: ledger(expenses: [out('e1', 1, '90')]),
        reconciliations: [recon('r1', 10, '990')],
        cleared: [tick('r1', 'e1', '-100')],
        today: DateTime(2026, 12, 5),
      );
      expect(s.statusOf(s.ledger.rows.single.entry), EntryStatus.changed);
      expect(s.drift, m('10'));
    });
  });

  group('matching', () {
    StatementLine line(int day, String amount, {bool known = true}) =>
        StatementLine(
          date: DateTime(2026, 11, day),
          amount: m(amount),
          description: '',
          directionKnown: known,
        );
    List<String?> match(List<StatementLine> lines, List<Expense> expenses) => [
      for (final p in StatementMatch.of(
        lines,
        ledger(expenses: expenses).entries,
      ).pairs)
        p.entry?.id,
    ];

    test('same amount within five days, closest dates first', () {
      expect(
        match(
          [line(4, '-50'), line(6, '-50'), line(20, '-50'), line(6, '-51')],
          [out('e1', 6, '50'), out('e2', 3, '50'), out('e3', 14, '50')],
        ),
        ['e2', 'e1', null, null],
      );
    });

    test('never pairs one record twice, or money in with money out', () {
      expect(match([line(4, '-50'), line(4, '-50')], [out('e1', 4, '50')]), [
        'e1',
        null,
      ]);
      expect(match([line(4, '50')], [out('e1', 4, '50')]), [null]);
      expect(match([line(4, '50', known: false)], [out('e1', 4, '50')]), [
        'e1',
      ]);
    });
  });
}
