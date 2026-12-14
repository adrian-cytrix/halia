import '../models/expense.dart';
import '../money/money.dart';

/// How often and how much one category was spent on.
class CategoryHabit {
  const CategoryHabit(this.categoryId, this.count, this.total);

  final String categoryId;
  final int count;
  final Money total;

  Money get average => total.allocate(count).first;
}

/// A slice of time with spending split by category.
class SpendingBucket {
  const SpendingBucket(this.label, this.byCategory);

  final String label;

  /// Category id → amount; [SpendingBreakdown.other] collects the rest.
  final Map<String, Money> byCategory;
}

/// Spending between [from] and [to] cut different ways for charts:
/// by weekday, by category habit, and by week or month and category.
class SpendingBreakdown {
  SpendingBreakdown(
    List<Expense> expenses, {
    required this.currency,
    required this.from,
    required this.to,
  }) : expenses = [
         for (final e in expenses)
           if (e.amount.currency == currency &&
               !_day(e.date).isBefore(from) &&
               !_day(e.date).isAfter(to))
             e,
       ];

  /// Stands for every category outside the top ones.
  static const other = '_other';

  final List<Expense> expenses;
  final Currency currency;
  final DateTime from;
  final DateTime to;

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  Money get _zero => Money.zero(currency);

  /// Average spent on each weekday (Monday first), per occurrence of that
  /// weekday between the first expense in range (or [from]) and [to].
  List<Money> weekdayAverages() {
    final totals = List.filled(7, _zero);
    for (final e in expenses) {
      totals[e.date.weekday - 1] += e.amount;
    }
    var start = from;
    for (final e in expenses) {
      if (_day(e.date).isBefore(start)) start = _day(e.date);
    }
    final counts = List.filled(7, 0);
    for (
      var d = start;
      !d.isAfter(to);
      d = DateTime(d.year, d.month, d.day + 1)
    ) {
      counts[d.weekday - 1]++;
    }
    return [
      for (var i = 0; i < 7; i++)
        counts[i] == 0 ? _zero : totals[i].allocate(counts[i]).first,
    ];
  }

  /// Per category: number of expenses and total, biggest total first.
  List<CategoryHabit> habits() {
    final count = <String, int>{};
    final total = <String, Money>{};
    for (final e in expenses) {
      count[e.categoryId] = (count[e.categoryId] ?? 0) + 1;
      total[e.categoryId] = (total[e.categoryId] ?? _zero) + e.amount;
    }
    return [
      for (final id in total.keys) CategoryHabit(id, count[id]!, total[id]!),
    ]..sort((a, b) => b.total.compareTo(a.total));
  }

  /// The [top] categories by total, biggest first.
  List<String> topCategories([int top = 4]) => [
    for (final h in habits().take(top)) h.categoryId,
  ];

  Map<String, Money> _split(Iterable<Expense> list, List<String> keep) {
    final out = <String, Money>{
      for (final k in [...keep, other]) k: _zero,
    };
    for (final e in list) {
      final k = keep.contains(e.categoryId) ? e.categoryId : other;
      out[k] = out[k]! + e.amount;
    }
    return out;
  }

  /// Weeks of the month of [to], Monday to Sunday, clipped to the month.
  List<SpendingBucket> byWeek(List<String> keep) {
    final first = DateTime(to.year, to.month);
    final last = DateTime(to.year, to.month + 1, 0);
    final out = <SpendingBucket>[];
    var start = first;
    while (!start.isAfter(last)) {
      var end = DateTime(
        start.year,
        start.month,
        start.day + (7 - start.weekday),
      );
      if (end.isAfter(last)) end = last;
      final s = start;
      final e = end;
      out.add(
        SpendingBucket(
          s.day == e.day ? '${s.day}' : '${s.day}–${e.day}',
          _split(
            expenses.where(
              (x) => !_day(x.date).isBefore(s) && !_day(x.date).isAfter(e),
            ),
            keep,
          ),
        ),
      );
      start = DateTime(end.year, end.month, end.day + 1);
    }
    return out;
  }

  /// Months from [from] to [to].
  List<SpendingBucket> byMonth(List<String> keep) {
    const names = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final out = <SpendingBucket>[];
    for (
      var m = DateTime(from.year, from.month);
      !m.isAfter(to);
      m = DateTime(m.year, m.month + 1)
    ) {
      final mm = m;
      out.add(
        SpendingBucket(
          names[mm.month - 1],
          _split(
            expenses.where(
              (x) => x.date.year == mm.year && x.date.month == mm.month,
            ),
            keep,
          ),
        ),
      );
    }
    return out;
  }
}
