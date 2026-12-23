import 'package:equatable/equatable.dart';

import '../models/account.dart';
import '../models/expense.dart';
import '../models/income.dart';
import '../models/loan_entry.dart';
import '../models/reconciliation.dart';
import '../models/stock_transaction.dart';
import '../models/transfer.dart';
import '../money/money.dart';

/// The kinds of record that move an account's balance. The names are stored
/// with cleared entries, so don't rename them.
enum LedgerKind { expense, income, transfer, loan, trade, adjustment }

/// One movement of money in or out of an account.
class LedgerEntry extends Equatable {
  const LedgerEntry({
    required this.kind,
    required this.id,
    required this.date,
    required this.amount,
    this.note = '',
    this.about = '',
  });

  final LedgerKind kind;

  /// The record's id in its own collection.
  final String id;
  final DateTime date;

  /// The effect on the account: negative for money out.
  final Money amount;
  final String note;

  /// What the entry is about: a category id (expense, income), the other
  /// account's id (transfer), a loan's id, or a stock symbol (trade).
  final String about;

  /// Unique within one account's ledger.
  String get key => keyOf(kind, id);

  static String keyOf(LedgerKind kind, String id) => '${kind.name}:$id';

  /// The calendar day, without a time.
  DateTime get day => DateTime(date.year, date.month, date.day);

  @override
  List<Object?> get props => [kind, id, date, amount, note, about];
}

/// An entry with the account's balance right after it.
typedef LedgerRow = ({LedgerEntry entry, Money balance});

/// Everything that moved one account's balance, oldest first, with a
/// running balance that ends on the account's current balance.
class AccountLedger extends Equatable {
  const AccountLedger._({
    required this.account,
    required this.opening,
    required this.rows,
  });

  factory AccountLedger.build({
    required Account account,
    required Iterable<Expense> expenses,
    required Iterable<Income> incomes,
    required Iterable<Transfer> transfers,
    required Iterable<LoanEntry> loanEntries,
    required Iterable<StockTransaction> trades,
    required Iterable<Reconciliation> reconciliations,
  }) {
    final id = account.id;
    final entries =
        <LedgerEntry>[
            for (final e in expenses)
              if (e.accountId == id)
                LedgerEntry(
                  kind: LedgerKind.expense,
                  id: e.id,
                  date: e.date,
                  amount: -e.amount,
                  note: e.note,
                  about: e.categoryId,
                ),
            for (final i in incomes)
              if (i.accountId == id)
                LedgerEntry(
                  kind: LedgerKind.income,
                  id: i.id,
                  date: i.date,
                  amount: i.amount,
                  note: i.note,
                  about: i.categoryId,
                ),
            for (final t in transfers)
              // A recovered transfer with no known amount moves nothing here.
              if (!t.amount.isZero &&
                  (t.fromAccountId == id) != (t.toAccountId == id))
                LedgerEntry(
                  kind: LedgerKind.transfer,
                  id: t.id,
                  date: t.date,
                  amount: t.fromAccountId == id ? -t.amount : t.amount,
                  note: t.note,
                  about: t.fromAccountId == id
                      ? t.toAccountId
                      : t.fromAccountId,
                ),
            for (final l in loanEntries)
              if (l.accountId == id)
                LedgerEntry(
                  kind: LedgerKind.loan,
                  id: l.id,
                  date: l.date,
                  amount: l.signed,
                  note: l.note,
                  about: l.loanId,
                ),
            for (final t in trades)
              if (t.accountId == id)
                LedgerEntry(
                  kind: LedgerKind.trade,
                  id: t.id,
                  date: t.date,
                  amount: t.isBuy ? -t.totalWithFees : t.totalWithFees,
                  about: t.symbol,
                ),
            for (final r in reconciliations)
              if (r.accountId == id && !r.isOpen && !r.adjustment.isZero)
                LedgerEntry(
                  kind: LedgerKind.adjustment,
                  id: r.id,
                  date: r.statementDate,
                  amount: r.adjustment,
                ),
          ]
          // Records in another currency never moved this balance.
          ..removeWhere((e) => e.amount.currency != account.currency)
          ..sort((a, b) {
            final byDate = a.date.compareTo(b.date);
            return byDate != 0 ? byDate : a.key.compareTo(b.key);
          });

    final opening =
        account.balance - entries.map((e) => e.amount).sum(account.currency);
    var running = opening;
    return AccountLedger._(
      account: account,
      opening: opening,
      rows: List.unmodifiable([
        for (final e in entries)
          (entry: e, balance: running = running + e.amount),
      ]),
    );
  }

  final Account account;

  /// The current balance less every record: what the account started with,
  /// plus any balance typed in by hand since.
  final Money opening;

  /// Oldest first.
  final List<LedgerRow> rows;

  Iterable<LedgerEntry> get entries => rows.map((r) => r.entry);

  @override
  List<Object?> get props => [account, opening, rows];
}
