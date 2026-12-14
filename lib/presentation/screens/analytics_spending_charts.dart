import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/analytics/period.dart';
import '../../domain/analytics/spending_breakdown.dart';
import '../../domain/models/expense.dart';
import '../../domain/money/money.dart';
import '../widgets/charts.dart';

const _monthNames = [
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

/// The extra spending charts on Analytics: by week (or month) and
/// category, against last month, by weekday, every expense, and how often
/// against how much per category.
class SpendingCharts extends StatelessWidget {
  const SpendingCharts({
    super.key,
    required this.expenses,
    required this.currency,
    required this.period,
    required this.firstRecord,
    required this.categoryName,
    required this.categoryColor,
    required this.format,
  });

  final List<Expense> expenses;
  final Currency currency;
  final AnalyticsPeriod period;

  DateTime get today => period.end;
  bool get year => period.year;
  final DateTime? firstRecord;
  final String Function(String id) categoryName;
  final Color Function(String id) categoryColor;
  final String Function(double) format;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    final from = year
        ? DateTime(today.year)
        : DateTime(today.year, today.month);
    final now = SpendingBreakdown(
      expenses,
      currency: currency,
      from: from,
      to: today,
    );
    if (now.expenses.isEmpty) return const SizedBox.shrink();

    String name(String id) =>
        id == SpendingBreakdown.other ? 'Other' : categoryName(id);
    Color color(String id) =>
        id == SpendingBreakdown.other ? t.textTertiary : categoryColor(id);

    // Stacked: weeks of this month, or months of this year.
    final keep = now.topCategories(4);
    final buckets = year ? now.byMonth(keep) : now.byWeek(keep);
    final stackKeys = [
      ...keep,
      if (buckets.any((b) => b.byCategory[SpendingBreakdown.other]!.isPositive))
        SpendingBreakdown.other,
    ];

    // Against last month by the same day, when last month was recorded
    // from its 1st; otherwise just the ranking.
    final lastStart = DateTime(today.year, today.month - 1);
    final lastDays = DateTime(today.year, today.month, 0).day;
    final lastEnd = DateTime(
      lastStart.year,
      lastStart.month,
      today.day > lastDays ? lastDays : today.day,
    );
    final lastFull =
        firstRecord != null && !firstRecord!.isAfter(lastStart) && !year;
    final last = SpendingBreakdown(
      expenses,
      currency: currency,
      from: lastStart,
      to: lastEnd,
    );
    final ranked = now.topCategories(6);
    double totalOf(SpendingBreakdown b, String id) => b.expenses
        .where((e) => e.categoryId == id)
        .fold(0.0, (s, e) => s + e.amount.toDouble());

    // Weekday averages, Monday first.
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final weekday = now.weekdayAverages();
    var busiest = 0;
    for (var i = 1; i < 7; i++) {
      if (weekday[i] > weekday[busiest]) busiest = i;
    }

    // Every expense.
    final span = today.difference(from).inDays + 1;
    String dayLabel(double x) {
      if (!year) return x < 1 ? '' : '${x.round()}';
      final d = from.add(Duration(days: x.round()));
      return _monthNames[d.month - 1];
    }

    final habits = now.habits();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ChartPanel(
          title: year ? 'Months by category' : 'Weeks by category',
          note: 'Stacked bars. Tap a bar for the split.',
          legend: [for (final k in stackKeys) (name(k), color(k))],
          child: BarsChart(
            stacked: true,
            labels: [for (final b in buckets) b.label],
            series: [
              for (final k in stackKeys)
                ChartSeries(name(k), [
                  for (final b in buckets) b.byCategory[k]!.toDouble(),
                ], color: color(k)),
            ],
            format: format,
          ),
        ),
        ChartPanel(
          title: lastFull
              ? 'Against ${period.current ? 'last month' : period.previousName}'
              : 'Top categories',
          note: lastFull
              ? 'Day 1 to ${today.day} of each month.'
              : year
              ? null
              : 'Comparisons with the month before start once a whole '
                    'month is recorded.',
          legend: lastFull
              ? [
                  ('${period.name} (solid)', t.foreground),
                  ('${period.previousName} (faded)', t.textTertiary),
                ]
              : null,
          child: BarsChart(
            horizontal: true,
            height: 40.0 + 34 * ranked.length,
            labels: [for (final id in ranked) categoryName(id)],
            barColors: [for (final id in ranked) categoryColor(id)],
            series: [
              ChartSeries(period.name, [
                for (final id in ranked) totalOf(now, id),
              ], color: t.primary),
              if (lastFull)
                ChartSeries(period.previousName, [
                  for (final id in ranked) totalOf(last, id),
                ], color: t.textTertiary),
            ],
            format: format,
          ),
        ),
        if (weekday.any((m) => m.isPositive))
          ChartPanel(
            title: 'By weekday',
            note:
                'Average per day. ${days[busiest]} is the heaviest at '
                '${format(weekday[busiest].toDouble())}.',
            child: SpokesChart(
              labels: days,
              series: [
                ChartSeries('Average', [
                  for (final m in weekday) m.toDouble(),
                ], color: t.primary),
              ],
            ),
          ),
        ChartPanel(
          title: 'Every expense',
          note: 'One dot per expense. Pinch or drag sideways to zoom.',
          child: DotsChart(
            minX: 0,
            maxX: (year ? span : DateTime(today.year, today.month + 1, 0).day)
                .toDouble(),
            xStep: year ? 30.5 : 5,
            xLabel: dayLabel,
            points: [
              for (final e in now.expenses)
                ScatterPoint(
                  e.date.difference(from).inDays.toDouble() + (year ? 0 : 1),
                  e.amount.toDouble(),
                  color: categoryColor(e.categoryId),
                  label:
                      '${e.note.isEmpty ? categoryName(e.categoryId) : e.note}'
                      '\n${format(e.amount.toDouble())} · '
                      '${e.date.day} ${_monthNames[e.date.month - 1]}',
                ),
            ],
          ),
        ),
        if (habits.length >= 2)
          ChartPanel(
            title: 'How often and how much',
            note:
                'Across: number of expenses. Up: average size. Bubble: '
                'total.',
            child: DotsChart(
              minX: 0,
              maxX:
                  (habits.map((h) => h.count).reduce((a, b) => a > b ? a : b) *
                          1.15)
                      .ceilToDouble() +
                  1,
              xLabel: (x) => x == x.roundToDouble() ? '${x.round()}' : '',
              points: [
                for (final h in habits)
                  ScatterPoint(
                    h.count.toDouble(),
                    h.average.toDouble(),
                    size: h.total.toDouble(),
                    color: categoryColor(h.categoryId),
                    label:
                        '${categoryName(h.categoryId)}\n'
                        '${h.count} × about ${format(h.average.toDouble())}'
                        '\n= ${format(h.total.toDouble())}',
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
