import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../data/core/expense_analytics.dart';
import '../../domain/analytics/cash_flow.dart';
import '../../domain/analytics/cash_flow_commentary.dart';
import '../../domain/analytics/period.dart';
import '../../domain/analytics/spending_breakdown.dart';
import '../../domain/analytics/spending_insights.dart';
import '../../domain/models/expense.dart';
import '../../domain/money/money.dart';
import '../format/due_dates.dart';
import '../icons.dart';
import '../widgets/charts.dart';
import '../widgets/private_amounts.dart';

/// Analytics on one screen for a computer window: three columns of cards
/// that share the height, no scrolling. Phones keep the scrolling page.

/// Whether the window is big enough for the one-screen layout.
bool analyticsFitsOneScreen(BuildContext context) {
  final s = MediaQuery.sizeOf(context);
  return s.width >= 1000 && s.height >= 560;
}

const _gap = MinimalSpacing.s12;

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

/// A bordered card with a small title, an optional legend, and its content
/// filling the rest.
class DashCard extends StatelessWidget {
  const DashCard({
    super.key,
    required this.title,
    this.legend,
    required this.child,
  });

  final String title;
  final List<(String, Color)>? legend;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.card,
        border: Border.all(color: t.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Flexible(
                  flex: 2,
                  child: Text(
                    title.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.text.caption.copyWith(
                      color: t.mutedForeground,
                      letterSpacing: 0.6,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: MinimalSpacing.s8),
                if (legend != null)
                  Flexible(
                    flex: 3,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: ChartLegend(legend!),
                    ),
                  ),
              ],
            ),
            const MinimalGap(MinimalSpacing.s8),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

/// [build] with the height the card left for it.
Widget _fill(Widget Function(double height) build) =>
    LayoutBuilder(builder: (_, c) => build(c.maxHeight));

/// Two cards stacked in a column, sharing its height.
Widget _column(List<Widget> cards, {List<int>? flex}) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    for (final (i, c) in cards.indexed) ...[
      if (i > 0) const SizedBox(height: _gap),
      Expanded(flex: flex?[i] ?? 1, child: c),
    ],
  ],
);

Widget _grid(List<Widget> columns) => Padding(
  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, c) in columns.indexed) ...[
        if (i > 0) const SizedBox(width: _gap),
        Expanded(child: c),
      ],
    ],
  ),
);

/// A figure with its label, for the cards on the left.
class _Figure extends StatelessWidget {
  const _Figure(this.label, this.value, {this.color, this.large = false});

  final String label;
  final String value;
  final Color? color;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: t.text.caption.copyWith(color: t.mutedForeground),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        Text(
          value,
          style: t.text.mono.copyWith(
            fontSize: (large ? t.text.h2 : t.text.bodyLarge).fontSize,
            color: color ?? t.foreground,
            fontWeight: FontWeight.w600,
          ),
          maxLines: 1,
        ),
      ],
    );
  }
}

/// A short finding: an icon, a line in bold, a line of detail.
class _Note extends StatelessWidget {
  const _Note(this.title, this.detail, {required this.icon, this.color});

  final String title;
  final String? detail;
  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: MinimalSpacing.s8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 15, color: color ?? t.mutedForeground),
          ),
          const SizedBox(width: MinimalSpacing.s8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: t.text.bodySmall.copyWith(
                    color: t.foreground,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (detail != null)
                  Text(
                    detail!,
                    style: t.text.caption.copyWith(color: t.mutedForeground),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Shows as many [notes] as fit in the height, in order.
Widget _notes(List<Widget> notes, {double each = 58}) => _fill((h) {
  final n = math.max(1, (h / each).floor());
  return ClipRect(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: notes.take(n).toList(),
    ),
  );
});

/// A donut with the biggest slices listed beside it.
class _Donut extends StatelessWidget {
  const _Donut({
    required this.slices,
    required this.total,
    required this.format,
  });

  final List<(String, Money, Color)> slices;
  final Money total;
  final String Function(double) format;

  @override
  Widget build(BuildContext context) {
    final hidden = context.amountsHidden;
    String money(Money v) => maskAmount(v, hidden);
    final t = context.minimalTheme;
    return LayoutBuilder(
      builder: (_, c) {
        final size = math.min(c.maxHeight, c.maxWidth * 0.38);
        final rows = math.max(1, (c.maxHeight / 26).floor());
        final shown = slices.take(rows).toList();
        return Row(
          children: [
            SizedBox(
              width: size,
              height: size,
              child: MinimalPieChart(
                size: size,
                thickness: math.max(10, size * 0.13),
                slices: [
                  for (final (n, v, col) in slices)
                    MinimalChartSlice(n, v.toDouble(), color: col),
                ],
                legend: false,
                format: format,
              ),
            ),
            const SizedBox(width: MinimalSpacing.s12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final (n, v, col) in shown)
                    SizedBox(
                      height: 26,
                      child: Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: col,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              n,
                              style: t.text.caption.copyWith(
                                color: t.foreground,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            total.isZero
                                ? ''
                                : '${(v.ratioTo(total) * 100).round()}%  ',
                            style: t.text.caption.copyWith(
                              color: t.mutedForeground,
                            ),
                          ),
                          Text(
                            money(v),
                            style: t.text.mono.copyWith(
                              fontSize: t.text.caption.fontSize,
                              color: t.foreground,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The Spending tab on one screen.
class SpendingDashboard extends StatelessWidget {
  const SpendingDashboard({
    super.key,
    required this.expenses,
    required this.currency,
    required this.period,
    required this.firstExpense,
    required this.insights,
    required this.comparePrevious,
    required this.categoryName,
    required this.categoryColor,
    required this.format,
  });

  final List<Expense> expenses;
  final Currency currency;
  final AnalyticsPeriod period;
  final DateTime? firstExpense;

  /// Pace and income guidance, for the running month only.
  final SpendingInsights? insights;
  final bool comparePrevious;
  final String Function(String id) categoryName;
  final Color Function(String id) categoryColor;
  final String Function(double) format;

  @override
  Widget build(BuildContext context) {
    final hidden = context.amountsHidden;
    String money(Money v) => maskAmount(v, hidden);
    final t = context.minimalTheme;
    final p = period;
    final today = p.end;
    final year = p.year;
    final a = ExpenseAnalytics(expenses, currency, now: today);
    final b = SpendingBreakdown(
      expenses,
      currency: currency,
      from: p.start,
      to: today,
    );
    final total = year ? a.ytdTotal : a.thisMonthTotal;
    final prev = a.prevMonthTotal;
    final habits = b.habits();

    // Left: the figure and what stands out.
    final notes = <Widget>[];
    final i = insights;
    if (i != null) {
      final byDay = 'by the ${ordinal(i.dayOfMonth)}';
      final ahead = i.aheadOfUsual;
      notes.add(
        !i.hasHistory
            ? _Note(
                'On pace for about ${money(i.projectedMonth)}',
                '${money(i.spentSoFar)} in ${i.dayOfMonth} days, kept up for '
                    'the month.',
                icon: LucideIcons.gauge,
              )
            : ahead.isPositive
            ? _Note(
                '${money(ahead)} more than usual $byDay',
                'Usual month: ${money(i.usualMonth)}. Heading for '
                    '${money(i.projectedMonth)}.',
                icon: LucideIcons.trendingUp,
                color: t.warning,
              )
            : _Note(
                '${money(ahead.abs())} less than usual $byDay',
                'Usual month: ${money(i.usualMonth)}. Heading for '
                    '${money(i.projectedMonth)}.',
                icon: LucideIcons.trendingDown,
                color: t.success,
              ),
      );
      if (i.earnedSoFar.isPositive) {
        notes.add(
          i.leftOver.isNegative
              ? _Note(
                  'Spent ${money(i.leftOver.abs())} more than came in',
                  '${money(i.earnedSoFar)} in, ${money(i.spentSoFar)} out so far.',
                  icon: LucideIcons.circleAlert,
                  color: t.destructive,
                )
              : _Note(
                  '${money(i.leftOver)} left from income',
                  i.perDayToBreakEven == null
                      ? null
                      : 'Stay within ${money(i.perDayToBreakEven!)} a day for '
                            '${i.daysLeft} days.',
                  icon: LucideIcons.piggyBank,
                ),
        );
      }
      for (final c in i.categoriesAboveUsual.take(2)) {
        notes.add(
          _Note(
            '${categoryName(c.categoryId)} +${money(c.now - c.usual)}',
            c.usual.isZero
                ? 'Usually nothing $byDay'
                : 'Usually ${money(c.usual)} $byDay',
            icon: LucideIcons.arrowUpRight,
            color: t.warning,
          ),
        );
      }
    }
    // Average per weekday, Monday first.
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final weekday = b.weekdayAverages();
    var busiest = 0;
    for (var k = 1; k < 7; k++) {
      if (weekday[k] > weekday[busiest]) busiest = k;
    }

    final left = _column([
      DashCard(
        title: 'Spent ${p.span}',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Figure('Total', money(total), large: true),
            const Spacer(),
            if (!year && comparePrevious)
              _Figure(
                p.previousName,
                '${money(prev)}  (${(total - prev).isNegative ? '−' : '+'}'
                '${money((total - prev).abs())})',
                color: (total - prev).isPositive
                    ? t.destructiveInk
                    : t.successInk,
              )
            else if (year)
              _Figure(
                'Monthly average',
                money(
                  a.ytdMonthlyTotals.isEmpty
                      ? Money.zero(currency)
                      : total.allocate(a.ytdMonthlyTotals.length).first,
                ),
              ),
          ],
        ),
      ),
      if (notes.isNotEmpty)
        DashCard(title: 'What stands out', child: _notes(notes)),
      DashCard(
        title: 'By weekday',
        legend: [
          (
            '${days[busiest]} heaviest, ${money(weekday[busiest])} a day',
            t.primary,
          ),
        ],
        child: _fill(
          (h) => SpokesChart(
            height: h,
            labels: days,
            series: [
              ChartSeries('Average', [
                for (final m in weekday) m.toDouble(),
              ], color: t.primary),
            ],
          ),
        ),
      ),
    ], flex: notes.isEmpty ? [2, 5] : [2, 3, 4]);

    // Middle: by day (or month), and the top categories.
    final daily = a.dailyTotalsThisMonth;
    final ytd = a.ytdMonthlyTotals;
    final ranked = b.topCategories(6);
    final lastStart = DateTime(today.year, today.month - 1);
    final lastDays = DateTime(today.year, today.month, 0).day;
    final last = SpendingBreakdown(
      expenses,
      currency: currency,
      from: lastStart,
      to: DateTime(
        lastStart.year,
        lastStart.month,
        today.day > lastDays ? lastDays : today.day,
      ),
    );
    final lastFull =
        !year && firstExpense != null && !firstExpense!.isAfter(lastStart);
    double totalOf(SpendingBreakdown s, String id) => s.expenses
        .where((e) => e.categoryId == id)
        .fold(0.0, (v, e) => v + e.amount.toDouble());

    final middle = _column([
      DashCard(
        title: year ? 'By month' : 'By day',
        child: _fill(
          (h) => year
              ? BarsChart(
                  height: h,
                  labels: [for (final m in ytd) m.label],
                  series: [
                    ChartSeries('Spent', [
                      for (final m in ytd) m.total.toDouble(),
                    ], color: t.primary),
                  ],
                  format: format,
                )
              : BarsChart(
                  height: h,
                  labels: [for (var d = 1; d <= daily.length; d++) '$d'],
                  labelEvery: 5,
                  series: [ChartSeries('Spent', daily, color: t.primary)],
                  format: format,
                ),
        ),
      ),
      DashCard(
        title: lastFull
            ? 'Top categories vs ${p.previousName}'
            : 'Top categories',
        legend: lastFull
            ? [(p.name, t.foreground), (p.previousName, t.textTertiary)]
            : null,
        child: ranked.isEmpty
            ? const SizedBox.shrink()
            : _fill(
                (h) => BarsChart(
                  horizontal: true,
                  height: h,
                  labels: [for (final id in ranked) categoryName(id)],
                  barColors: [for (final id in ranked) categoryColor(id)],
                  series: [
                    ChartSeries(p.name, [
                      for (final id in ranked) totalOf(b, id),
                    ], color: t.primary),
                    if (lastFull)
                      ChartSeries(p.previousName, [
                        for (final id in ranked) totalOf(last, id),
                      ], color: t.textTertiary),
                  ],
                  format: format,
                ),
              ),
      ),
    ]);

    // Right: share by category, and weeks (or months) by category.
    final keep = b.topCategories(4);
    final buckets = year ? b.byMonth(keep) : b.byWeek(keep);
    final stackKeys = [
      ...keep,
      if (buckets.any((x) => x.byCategory[SpendingBreakdown.other]!.isPositive))
        SpendingBreakdown.other,
    ];
    String name(String id) =>
        id == SpendingBreakdown.other ? 'Other' : categoryName(id);
    Color color(String id) =>
        id == SpendingBreakdown.other ? t.textTertiary : categoryColor(id);

    final right = _column([
      DashCard(
        title: 'By category',
        child: _Donut(
          slices: [
            for (final h in habits)
              (
                categoryName(h.categoryId),
                h.total,
                categoryColor(h.categoryId),
              ),
          ],
          total: total,
          format: format,
        ),
      ),
      DashCard(
        title: year ? 'Months by category' : 'Weeks by category',
        legend: [for (final k in stackKeys) (name(k), color(k))],
        child: _fill(
          (h) => BarsChart(
            stacked: true,
            height: h,
            labels: [for (final x in buckets) x.label],
            series: [
              for (final k in stackKeys)
                ChartSeries(name(k), [
                  for (final x in buckets) x.byCategory[k]!.toDouble(),
                ], color: color(k)),
            ],
            format: format,
          ),
        ),
      ),
    ]);

    if (b.expenses.isEmpty) {
      return MinimalEmptyState(
        icon: LucideIcons.chartPie,
        title: 'Nothing spent ${p.span}',
      );
    }
    return _grid([left, middle, right]);
  }
}

/// The Income & expenses tab on one screen.
class CashFlowDashboard extends StatelessWidget {
  const CashFlowDashboard({
    super.key,
    required this.flow,
    required this.period,
    required this.incomeName,
    required this.incomeColor,
    required this.expenseName,
  });

  final CashFlow flow;
  final AnalyticsPeriod period;
  final String Function(String id) incomeName;
  final Color Function(String id) incomeColor;
  final String Function(String id) expenseName;

  @override
  Widget build(BuildContext context) {
    final hidden = context.amountsHidden;
    String money(Money v) => maskAmount(v, hidden);
    final t = context.minimalTheme;
    final p = period;
    final c = flow.currency;
    String fmt(double v) => money(Money.parse(v.toStringAsFixed(c.scale), c));
    final today = flow.today;
    final from = p.start;
    final income = flow.incomeBetween(from, today);
    final spent = flow.spentBetween(from, today);
    final net = income - spent;
    final inColor = t.success;
    final outColor = t.destructive;

    final comments = CashFlowCommentary(
      flow,
      year: p.year,
      format: money,
      incomeName: incomeName,
      expenseName: expenseName,
    ).build();

    final left = _column(
      [
        DashCard(
          title: p.name,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _Figure('Came in', money(income), color: t.successInk),
              _Figure('Went out', money(spent), color: t.destructiveInk),
              _Figure(
                net.isNegative ? 'Short by' : 'Kept',
                money(net.abs()),
                color: net.isNegative ? t.destructiveInk : t.foreground,
                large: true,
              ),
            ],
          ),
        ),
        DashCard(
          title: 'Commentary',
          child: _notes([
            for (final x in comments)
              _Note(
                x.title,
                x.message,
                icon: switch (x.tone) {
                  CommentTone.good => LucideIcons.trendingUp,
                  CommentTone.caution => LucideIcons.triangleAlert,
                  CommentTone.bad => LucideIcons.trendingDown,
                  CommentTone.neutral => LucideIcons.info,
                },
                color: switch (x.tone) {
                  CommentTone.good => t.success,
                  CommentTone.caution => t.warning,
                  CommentTone.bad => t.destructive,
                  CommentTone.neutral => null,
                },
              ),
          ], each: 62),
        ),
      ],
      flex: [3, 5],
    );

    final months = p.year ? flow.yearMonths : flow.months(6);
    final List<String> runLabels;
    final List<double> runIn;
    final List<double> runOut;
    if (p.year) {
      runLabels = [for (final x in months) _monthNames[x.month.month - 1]];
      var a = 0.0;
      var b = 0.0;
      runIn = [for (final x in months) a += x.income.toDouble()];
      runOut = [for (final x in months) b += x.spent.toDouble()];
    } else {
      final r = flow.runningThisMonth();
      runLabels = [for (var d = 1; d <= r.income.length; d++) '$d'];
      runIn = r.income;
      runOut = r.spent;
    }
    final inOut = [('In', inColor), ('Out', outColor)];

    final middle = _column([
      DashCard(
        title: p.year ? 'Each month' : 'Last ${months.length} months',
        legend: [...inOut, ('Left over', t.primary)],
        child: months.isEmpty
            ? const SizedBox.shrink()
            : _fill(
                (h) => CombinedChart(
                  height: h,
                  labels: [
                    for (final x in months) _monthNames[x.month.month - 1],
                  ],
                  bars: [
                    ChartSeries('Came in', [
                      for (final x in months) x.income.toDouble(),
                    ], color: inColor),
                    ChartSeries('Went out', [
                      for (final x in months) x.spent.toDouble(),
                    ], color: outColor),
                  ],
                  line: ChartSeries('Left over', [
                    for (final x in months) x.net.toDouble(),
                  ], color: t.primary),
                  format: fmt,
                ),
              ),
      ),
      DashCard(
        title: 'Running total',
        legend: inOut,
        child: _fill(
          (h) => LinesChart(
            height: h,
            labels: runLabels,
            labelEvery: p.year ? 1 : (runLabels.length / 6).ceil().clamp(1, 7),
            series: [
              ChartSeries('Came in', runIn, color: inColor),
              ChartSeries('Went out', runOut, color: outColor),
            ],
            format: fmt,
          ),
        ),
      ),
    ]);

    final balance = flow.explainedBalance(
      DateTime(from.year, from.month, from.day - 1),
    );
    final sources = flow.incomeBySource(from, today);
    final right = _column([
      DashCard(
        title: 'Money in your accounts',
        child: balance.length < 2 || flow.accounts.isEmpty
            ? _Empty(
                'Your records explain your balances from '
                '${_dayName(flow.explainedBalance(DateTime(2000)).firstOrNull?.$1)} '
                'on.',
              )
            : _fill(
                (h) => LinesChart(
                  height: h,
                  labels: [
                    for (final (d, _) in balance)
                      '${d.day} ${_monthNames[d.month - 1]}',
                  ],
                  labelEvery: (balance.length / 4).ceil().clamp(1, 400),
                  series: [
                    ChartSeries('In accounts', [
                      for (final (_, v) in balance) v.toDouble(),
                    ], color: t.primary),
                  ],
                  format: fmt,
                ),
              ),
      ),
      DashCard(
        title: 'Income by source',
        child: sources.isEmpty
            ? _Empty('No income ${p.span}.')
            : _Donut(
                slices: [
                  for (final s in sources)
                    (incomeName(s.key), s.value, incomeColor(s.key)),
                ],
                total: income,
                format: fmt,
              ),
      ),
    ]);

    return _grid([left, middle, right]);
  }

  static String _dayName(DateTime? d) =>
      d == null ? 'today' : '${d.day} ${_monthNames[d.month - 1]}';
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    return Center(
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: t.text.caption.copyWith(color: t.mutedForeground),
      ),
    );
  }
}
