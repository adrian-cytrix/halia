import '../models/reconciliation.dart';
import 'account_ledger.dart';

enum MonthStatus { notDone, inProgress, reconciled }

/// One month of an account and how far its reconciliation is.
class StatementMonth {
  const StatementMonth({
    required this.ending,
    required this.status,
    this.statement,
  });

  /// The last day of this month's statement: the real one once it is
  /// entered, until then the day it should end on.
  final DateTime ending;
  final MonthStatus status;

  /// The statement that covers this month. It can end in a later month, when
  /// one statement was used for several.
  final Reconciliation? statement;

  /// The first day of the month.
  DateTime get month => DateTime(ending.year, ending.month);

  /// Whether the covering statement ends in a later month.
  bool get isIncluded =>
      statement != null &&
      (statement!.statementDate.year != ending.year ||
          statement!.statementDate.month != ending.month);
}

/// The months of an account from its first record to its latest statement
/// that should be out by [today], oldest first.
///
/// A month belongs to the statement that ends in it. Statements are expected
/// monthly on the day the last one ended, or at month end.
List<StatementMonth> statementMonths({
  required AccountLedger ledger,
  required List<Reconciliation> reconciliations,
  required DateTime today,
}) {
  final statements = [...reconciliations]
    ..sort((a, b) {
      final byDate = a.statementDate.compareTo(b.statementDate);
      if (byDate != 0) return byDate;
      return a.isOpen == b.isOpen ? 0 : (a.isOpen ? 1 : -1);
    });
  final firstDays = [
    ?ledger.entries.firstOrNull?.day,
    ?statements.firstOrNull?.statementDate,
  ]..sort();
  if (firstDays.isEmpty) return const [];

  final months = <StatementMonth>[];
  var month = _index(firstDays.first);
  for (var i = 0; i < statements.length; i++) {
    final s = statements[i];
    final end = _index(s.statementDate);
    // Two statements ending in one month: the later one speaks for it.
    if (i + 1 < statements.length &&
        _index(statements[i + 1].statementDate) == end) {
      continue;
    }
    for (; month <= end; month++) {
      months.add(
        StatementMonth(
          ending: month == end ? s.statementDate : _dayIn(month, 31),
          status: s.isOpen ? MonthStatus.inProgress : MonthStatus.reconciled,
          statement: s,
        ),
      );
    }
  }

  final day = switch (statements.lastOrNull?.statementDate) {
    final d? when !_isMonthEnd(d) => d.day,
    _ => 31,
  };
  // A statement that ends today isn't out yet.
  final now = DateTime(today.year, today.month, today.day);
  for (; _dayIn(month, day).isBefore(now); month++) {
    months.add(
      StatementMonth(ending: _dayIn(month, day), status: MonthStatus.notDone),
    );
  }
  return List.unmodifiable(months);
}

int _index(DateTime d) => d.year * 12 + d.month - 1;

/// [day] of the month at [index], or its last day when it is shorter.
DateTime _dayIn(int index, int day) {
  final last = DateTime(index ~/ 12, index % 12 + 2, 0);
  return day >= last.day ? last : DateTime(last.year, last.month, day);
}

bool _isMonthEnd(DateTime d) => DateTime(d.year, d.month, d.day + 1).day == 1;
