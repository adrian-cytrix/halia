import '../models/budget_goal.dart';
import '../models/expense.dart';
import '../models/income.dart';
import '../money/money.dart';

/// A category spending more than usual by this point of the month.
typedef CategoryChange = ({String categoryId, Money now, Money usual});

/// A budget that will run past its target at the current rate.
typedef BudgetRisk = ({
  BudgetGoal budget,
  Money projected,
  Money perDayLeft,
  int daysLeft,
});

/// Guidance for the current month, worked out from records only, in one
/// [currency]: how fast money is going compared with earlier months,
/// where it goes more than usual, what is left, and which budgets will run
/// over. Every figure is exact [Money]; nothing is stored.
class SpendingInsights {
  SpendingInsights({
    required List<Expense> expenses,
    required List<Income> incomes,
    required List<BudgetGoal> budgets,
    required this.currency,
    DateTime? now,
  }) : _expenses = [
         for (final e in expenses)
           if (e.amount.currency == currency) e,
       ],
       _incomes = [
         for (final i in incomes)
           if (i.amount.currency == currency) i,
       ],
       _budgets = [
         for (final b in budgets)
           if (b.currency == currency) b,
       ],
       today = _day(now ?? DateTime.now());

  final List<Expense> _expenses;
  final List<Income> _incomes;
  final List<BudgetGoal> _budgets;
  final Currency currency;
  final DateTime today;

  /// How many earlier months "usual" is averaged over.
  static const lookback = 3;

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  Money get _zero => Money.zero(currency);

  int get dayOfMonth => today.day;
  int get daysInMonth => DateTime(today.year, today.month + 1, 0).day;
  int get daysLeft => daysInMonth - dayOfMonth;

  /// Month [back] months before this one, as its first day.
  DateTime _monthStart(int back) => DateTime(today.year, today.month - back);

  /// Spending in the month [back] months ago, up to day [upToDay]
  /// (clamped to that month's length).
  Money _spentIn(int back, {int? upToDay, String? categoryId}) {
    final start = _monthStart(back);
    final last = DateTime(start.year, start.month + 1, 0).day;
    final cut = upToDay == null ? last : (upToDay > last ? last : upToDay);
    var sum = _zero;
    for (final e in _expenses) {
      if (e.date.year == start.year &&
          e.date.month == start.month &&
          e.date.day <= cut &&
          (categoryId == null || e.categoryId == categoryId)) {
        sum += e.amount;
      }
    }
    return sum;
  }

  /// Earlier months fully recorded, newest first, at most [lookback]. The
  /// month of the first record is left out unless that record is on the
  /// 1st: it was only partly tracked, so it would make "usual" look low.
  List<int> get _history {
    if (_expenses.isEmpty) return const [];
    final first = _expenses
        .map((e) => e.date)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    final firstFull = first.day == 1
        ? DateTime(first.year, first.month)
        : DateTime(first.year, first.month + 1);
    return [
      for (var back = 1; back <= lookback; back++)
        if (!_monthStart(back).isBefore(firstFull)) back,
    ];
  }

  bool get hasHistory => _history.isNotEmpty;

  Money _average(Iterable<Money> values) {
    final list = values.toList();
    if (list.isEmpty) return _zero;
    return Money.rounded(
      (list.sum(currency).amount / Decimal.fromInt(list.length)).toDecimal(
        scaleOnInfinitePrecision: 12,
      ),
      currency,
    );
  }

  // ── Pace ──────────────────────────────────────────────────────────────

  Money get spentSoFar => _spentIn(0);

  /// What earlier months had spent by this day of the month, on average.
  Money get usualByToday =>
      _average([for (final b in _history) _spentIn(b, upToDay: dayOfMonth)]);

  /// A whole earlier month, on average.
  Money get usualMonth => _average([for (final b in _history) _spentIn(b)]);

  /// This month's spending if the rest of it goes like the usual months
  /// did after this day; with no history, the daily rate so far.
  Money get projectedMonth {
    if (hasHistory) return spentSoFar + (usualMonth - usualByToday);
    return Money.rounded(
      (spentSoFar.amount *
              Decimal.fromInt(daysInMonth) /
              Decimal.fromInt(dayOfMonth))
          .toDecimal(scaleOnInfinitePrecision: 12),
      currency,
    );
  }

  /// Spent so far minus what is usual by today; positive is ahead.
  Money get aheadOfUsual => spentSoFar - usualByToday;

  // ── Income ────────────────────────────────────────────────────────────

  Money get earnedSoFar => _incomes
      .where((i) => i.date.year == today.year && i.date.month == today.month)
      .map((i) => i.amount)
      .sum(currency);

  /// Income this month minus spending this month.
  Money get leftOver => earnedSoFar - spentSoFar;

  /// What can still be spent per day without spending more than came in.
  Money? get perDayToBreakEven {
    if (!leftOver.isPositive || daysLeft == 0) return null;
    return leftOver.allocate(daysLeft).last;
  }

  // ── Categories ────────────────────────────────────────────────────────

  /// Categories ahead of their usual by this day, biggest gap first. Only
  /// gaps of at least 10 % of the usual pace, or with no usual at all, and
  /// at least 1 % of the usual month, so small change doesn't show.
  List<CategoryChange> get categoriesAboveUsual {
    if (!hasHistory) return const [];
    final ids = {
      for (final e in _expenses)
        if (e.date.year == today.year && e.date.month == today.month)
          e.categoryId,
    };
    final floor = Money.rounded(
      (usualMonth.amount / Decimal.fromInt(100)).toDecimal(
        scaleOnInfinitePrecision: 12,
      ),
      currency,
    );
    final out = <CategoryChange>[];
    for (final id in ids) {
      final now = _spentIn(0, categoryId: id);
      final usual = _average([
        for (final b in _history)
          _spentIn(b, upToDay: dayOfMonth, categoryId: id),
      ]);
      final gap = now - usual;
      if (gap <= floor) continue;
      if (!usual.isZero && gap.amount * Decimal.fromInt(10) < usual.amount) {
        continue;
      }
      out.add((categoryId: id, now: now, usual: usual));
    }
    out.sort((a, b) => (b.now - b.usual).compareTo(a.now - a.usual));
    return out;
  }

  // ── Biggest expenses ──────────────────────────────────────────────────

  List<Expense> biggestThisMonth([int n = 3]) {
    final list = [
      for (final e in _expenses)
        if (e.date.year == today.year && e.date.month == today.month) e,
    ]..sort((a, b) => b.amount.compareTo(a.amount));
    return list.take(n).toList();
  }

  // ── Budgets ───────────────────────────────────────────────────────────

  /// Budgets running today that will pass their target at the rate spent
  /// so far, with how much a day is left to stay inside.
  List<BudgetRisk> get budgetsAtRisk {
    final out = <BudgetRisk>[];
    for (final b in _budgets) {
      final start = _day(b.startDate), end = _day(b.endDate);
      if (today.isBefore(start) || today.isAfter(end)) continue;
      final total = end.difference(start).inDays + 1;
      final elapsed = today.difference(start).inDays + 1;
      final left = total - elapsed;
      final projected = Money.rounded(
        (b.spent.amount * Decimal.fromInt(total) / Decimal.fromInt(elapsed))
            .toDecimal(scaleOnInfinitePrecision: 12),
        currency,
      );
      if (projected <= b.targetAmount) continue;
      final remaining = b.remaining;
      out.add((
        budget: b,
        projected: projected,
        perDayLeft: !remaining.isPositive || left == 0
            ? _zero
            : remaining.allocate(left).last,
        daysLeft: left,
      ));
    }
    out.sort(
      (a, b) => (b.projected - b.budget.targetAmount).compareTo(
        a.projected - a.budget.targetAmount,
      ),
    );
    return out;
  }
}
