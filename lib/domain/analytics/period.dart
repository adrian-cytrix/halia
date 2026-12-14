/// The month or year Analytics is showing, and how to name it.
class AnalyticsPeriod {
  AnalyticsPeriod({
    required this.year,
    required DateTime anchor,
    required DateTime today,
  }) : start = year
           ? DateTime(anchor.year)
           : DateTime(anchor.year, anchor.month),
       today = DateTime(today.year, today.month, today.day);

  /// A whole year, else one month.
  final bool year;

  /// Its first day.
  final DateTime start;

  /// The real today.
  final DateTime today;

  static const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  /// Whether it holds today.
  bool get current => year
      ? start.year == today.year
      : start.year == today.year && start.month == today.month;

  /// Its last day, or today while it's running.
  DateTime get end {
    if (current) return today;
    return year
        ? DateTime(start.year, 12, 31)
        : DateTime(start.year, start.month + 1, 0);
  }

  /// "This month", "November 2026", "This year", "2025".
  String get name => year
      ? (current ? 'This year' : '${start.year}')
      : (current ? 'This month' : '${months[start.month - 1]} ${start.year}');

  /// "this month", "in November 2026", "this year", "in 2025".
  String get span => current ? name.toLowerCase() : 'in $name';

  /// The month before: "Last month" or "October 2026".
  String get previousName {
    final p = DateTime(start.year, start.month - 1);
    return current ? 'Last month' : '${months[p.month - 1]} ${p.year}';
  }

  AnalyticsPeriod shift(int by) => AnalyticsPeriod(
    year: year,
    anchor: year
        ? DateTime(start.year + by)
        : DateTime(start.year, start.month + by),
    today: today,
  );
}
