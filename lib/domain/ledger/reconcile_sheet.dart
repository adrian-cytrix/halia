import '../models/reconciliation.dart';
import '../money/money.dart';
import 'account_ledger.dart';
import 'statement_months.dart';

enum EntryStatus {
  /// On no statement yet.
  uncleared,

  /// Ticked in the reconciliation being worked on.
  ticked,

  /// Part of a finished reconciliation.
  reconciled,

  /// Part of a finished one, but its amount was edited since.
  changed,
}

/// One account's ledger set against its statements: what is reconciled,
/// what is ticked now, and how far that is from the open statement.
class ReconcileSheet {
  ReconcileSheet._({
    required this.ledger,
    required this.open,
    required this.finished,
    required this.beginning,
    required this.months,
    required this._status,
  });

  factory ReconcileSheet.build({
    required AccountLedger ledger,
    required List<Reconciliation> reconciliations,
    required List<ClearedEntry> cleared,
    required DateTime today,
  }) {
    final open = reconciliations.where((r) => r.isOpen).firstOrNull;
    final finished = reconciliations.where((r) => !r.isOpen).toList()
      ..sort((a, b) {
        final byDate = b.statementDate.compareTo(a.statementDate);
        return byDate != 0 ? byDate : b.finishedAt!.compareTo(a.finishedAt!);
      });
    final done = {for (final r in finished) r.id};
    final byKey = {for (final c in cleared) c.entryKey: c};
    final status = {
      for (final e in ledger.entries)
        e.key: switch (byKey[e.key]) {
          _ when e.kind == LedgerKind.adjustment => EntryStatus.reconciled,
          null => EntryStatus.uncleared,
          final c when c.reconciliationId == open?.id => EntryStatus.ticked,
          final c when !done.contains(c.reconciliationId) =>
            EntryStatus.uncleared,
          final c =>
            c.amount == e.amount ? EntryStatus.reconciled : EntryStatus.changed,
        },
    };
    final currency = ledger.account.currency;
    return ReconcileSheet._(
      ledger: ledger,
      open: open,
      finished: List.unmodifiable(finished),
      beginning:
          ledger.opening +
          ledger.entries
              .where(
                (e) => switch (status[e.key]!) {
                  EntryStatus.reconciled || EntryStatus.changed => true,
                  _ => false,
                },
              )
              .map((e) => e.amount)
              .sum(currency),
      months: statementMonths(
        ledger: ledger,
        reconciliations: reconciliations,
        today: today,
      ),
      status: status,
    );
  }

  /// A record can be a few days later than the bank's posting date, so
  /// entries this long after the statement's end are still offered.
  static const daysAfterStatement = 5;

  final AccountLedger ledger;

  /// The reconciliation being worked on.
  final Reconciliation? open;

  /// Newest statement first.
  final List<Reconciliation> finished;

  /// What the account held after everything reconciled so far.
  final Money beginning;

  /// Each month from the first record on, oldest first.
  final List<StatementMonth> months;
  final Map<String, EntryStatus> _status;

  EntryStatus statusOf(LedgerEntry e) =>
      _status[e.key] ?? EntryStatus.uncleared;

  /// The oldest month that still needs a statement; null when up to date.
  StatementMonth? get nextMonth =>
      months.where((m) => m.status == MonthStatus.notDone).firstOrNull;

  Reconciliation? get last => finished.firstOrNull;

  /// How far reconciled records have moved from the last statement's ending
  /// balance since it was finished: something reconciled was edited or
  /// deleted, or the balance was typed over. Zero when nothing changed.
  Money get drift => last == null
      ? Money.zero(ledger.account.currency)
      : beginning - last!.endingBalance;

  /// What can be ticked in the open reconciliation, oldest first.
  late final List<LedgerEntry> candidates = [
    if (open case final o?)
      for (final e in ledger.entries)
        if (statusOf(e) == EntryStatus.ticked ||
            statusOf(e) == EntryStatus.uncleared &&
                !e.day.isAfter(
                  DateTime(
                    o.statementDate.year,
                    o.statementDate.month,
                    o.statementDate.day + daysAfterStatement,
                  ),
                ))
          e,
  ];

  late final List<LedgerEntry> ticked = [
    for (final e in candidates)
      if (statusOf(e) == EntryStatus.ticked) e,
  ];

  /// [beginning] plus everything ticked.
  Money get clearedBalance =>
      beginning + ticked.map((e) => e.amount).sum(ledger.account.currency);

  /// Statement less cleared: zero when the two agree. Null with no open
  /// reconciliation.
  Money? get difference =>
      open == null ? null : open!.endingBalance - clearedBalance;
}
