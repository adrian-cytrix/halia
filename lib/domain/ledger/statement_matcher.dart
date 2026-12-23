import 'account_ledger.dart';
import 'statement_parser.dart';

/// Pairs the lines read off a statement with the records in Halia.
class StatementMatch {
  const StatementMatch._(this.pairs);

  /// Pairs each line with at most one entry of the same amount and
  /// direction dated within [windowDays] of it. Closest dates pair first,
  /// so two equal amounts in one week don't swap.
  factory StatementMatch.of(
    List<StatementLine> lines,
    Iterable<LedgerEntry> entries, {
    int windowDays = 5,
  }) {
    // Reconciliation adjustments are Halia's own and are on no statement.
    final pool = [
      for (final e in entries)
        if (e.kind != LedgerKind.adjustment) e,
    ];
    final options =
        <({int line, int entry, int days})>[
          for (var l = 0; l < lines.length; l++)
            for (var e = 0; e < pool.length; e++)
              if (_sameAmount(lines[l], pool[e]))
                if (_daysApart(lines[l].date, pool[e].date) case final d
                    when d <= windowDays)
                  (line: l, entry: e, days: d),
        ]..sort((a, b) {
          if (a.days != b.days) return a.days.compareTo(b.days);
          if (a.line != b.line) return a.line.compareTo(b.line);
          return a.entry.compareTo(b.entry);
        });
    final byLine = <int, LedgerEntry>{};
    final used = <int>{};
    for (final o in options) {
      if (byLine.containsKey(o.line) || !used.add(o.entry)) continue;
      byLine[o.line] = pool[o.entry];
    }
    return StatementMatch._([
      for (var l = 0; l < lines.length; l++) (line: lines[l], entry: byLine[l]),
    ]);
  }

  static const none = StatementMatch._([]);

  final List<({StatementLine line, LedgerEntry? entry})> pairs;

  /// On the statement but not in Halia.
  List<StatementLine> get missing => [
    for (final p in pairs)
      if (p.entry == null) p.line,
  ];

  /// Keys of the entries found on the statement.
  Set<String> get matchedKeys => {
    for (final p in pairs)
      if (p.entry case final e?) e.key,
  };

  static bool _sameAmount(StatementLine line, LedgerEntry e) =>
      line.directionKnown
      ? line.amount == e.amount
      : line.amount.abs() == e.amount.abs();

  static int _daysApart(DateTime a, DateTime b) => DateTime.utc(
    a.year,
    a.month,
    a.day,
  ).difference(DateTime.utc(b.year, b.month, b.day)).inDays.abs();
}
