import '../../domain/models/expense.dart';
import '../../domain/money/money.dart';

/// Pure Dart analytics over an already-loaded list of [Expense], in one
/// [currency]. Expenses in other currencies are left out (they can't be
/// summed with these). Totals are exact [Money]; the `daily*` lists are
/// `double` for chart geometry only.
class ExpenseAnalytics {
  ExpenseAnalytics(List<Expense> allExpenses, this.currency, {DateTime? now})
    : allExpenses = [
        for (final e in allExpenses)
          if (e.amount.currency == currency) e,
      ],
      _now = now ?? DateTime.now();

  final List<Expense> allExpenses;
  final Currency currency;
  final DateTime _now;

  Money _sum(Iterable<Expense> list) => list.map((e) => e.amount).sum(currency);

  static bool _sameMonth(DateTime d, int year, int month) =>
      d.year == year && d.month == month;

  List<Expense> expensesForMonth(int year, int month) =>
      allExpenses.where((e) => _sameMonth(e.date, year, month)).toList();

  // ── This month ────────────────────────────────────────────────────────

  List<Expense> get thisMonthExpenses =>
      expensesForMonth(_now.year, _now.month);

  Money get thisMonthTotal => _sum(thisMonthExpenses);

  /// Per day of the current month (index = day - 1), for charts.
  List<double> get dailyTotalsThisMonth =>
      _daily(_now.year, _now.month, thisMonthExpenses);

  // ── Previous month ────────────────────────────────────────────────────

  DateTime get _prevMonthDate => _now.month == 1
      ? DateTime(_now.year - 1, 12)
      : DateTime(_now.year, _now.month - 1);

  List<Expense> get prevMonthExpenses =>
      expensesForMonth(_prevMonthDate.year, _prevMonthDate.month);

  Money get prevMonthTotal => _sum(prevMonthExpenses);

  /// Per day of the previous month (index = day - 1), for charts.
  List<double> get dailyTotalsPrevMonth =>
      _daily(_prevMonthDate.year, _prevMonthDate.month, prevMonthExpenses);

  List<double> _daily(int year, int month, List<Expense> list) {
    final days = DateTime(year, month + 1, 0).day;
    final totals = List<Money>.filled(days, Money.zero(currency));
    for (final e in list) {
      totals[e.date.day - 1] = totals[e.date.day - 1] + e.amount;
    }
    return [for (final t in totals) t.toDouble()];
  }

  // ── Year to date ──────────────────────────────────────────────────────

  List<Expense> get ytdExpenses =>
      allExpenses.where((e) => e.date.year == _now.year).toList();

  Money get ytdTotal => _sum(ytdExpenses);

  /// Total per month (Jan … current month) this year.
  List<MonthlyTotal> get ytdMonthlyTotals {
    final map = <int, Money>{};
    for (final e in ytdExpenses) {
      map[e.date.month] =
          (map[e.date.month] ?? Money.zero(currency)) + e.amount;
    }
    return List.generate(_now.month, (i) {
      final month = i + 1;
      return MonthlyTotal(
        month: month,
        total: map[month] ?? Money.zero(currency),
      );
    });
  }

  // ── Category breakdown ────────────────────────────────────────────────

  Map<String, Money> categoryTotals(List<Expense> expenses) {
    final map = <String, Money>{};
    for (final e in expenses) {
      map[e.categoryId] =
          (map[e.categoryId] ?? Money.zero(currency)) + e.amount;
    }
    return map;
  }

  Map<String, Money> get categoryTotalsThisMonth =>
      categoryTotals(thisMonthExpenses);

  Map<String, Money> get categoryTotalsYTD => categoryTotals(ytdExpenses);
}

class MonthlyTotal {
  MonthlyTotal({required this.month, required this.total});

  final int month; // 1–12
  final Money total;

  static const monthLabels = [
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

  String get label => monthLabels[month - 1];
}
