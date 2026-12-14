import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/analytics/cash_flow.dart';
import '../../domain/analytics/cash_flow_commentary.dart';
import '../../domain/analytics/period.dart';
import '../../domain/money/money.dart';
import '../icons.dart';
import '../widgets/charts.dart';
import '../widgets/private_amounts.dart';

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

/// The "Income & expenses" tab: commentary on money in against money out,
/// then monthly bars with the net as a line, running totals, the account
/// total week by week, and income by source.
class CashFlowTab extends StatelessWidget {
  const CashFlowTab({
    super.key,
    required this.flow,
    required this.period,
    required this.incomeName,
    required this.incomeColor,
    required this.expenseName,
  });

  final CashFlow flow;
  final AnalyticsPeriod period;

  bool get year => period.year;
  final String Function(String id) incomeName;
  final Color Function(String id) incomeColor;
  final String Function(String id) expenseName;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    final c = flow.currency;
    final hidden = context.amountsHidden;
    String m(Money v) => maskAmount(v, hidden);
    String fmt(double v) => m(Money.parse(v.toStringAsFixed(c.scale), c));

    if (flow.incomes.isEmpty && flow.expenses.isEmpty) {
      return const MinimalEmptyState(
        icon: LucideIcons.chartColumn,
        title: 'Nothing recorded yet',
        body: 'Add income and expenses to compare them here.',
      );
    }

    final today = flow.today;
    final from = year
        ? DateTime(today.year)
        : DateTime(today.year, today.month);
    final income = flow.incomeBetween(from, today);
    final spent = flow.spentBetween(from, today);
    final net = income - spent;

    final comments = CashFlowCommentary(
      flow,
      year: year,
      format: m,
      incomeName: incomeName,
      expenseName: expenseName,
    ).build();

    final months = year ? flow.yearMonths : flow.months(6);
    final inColor = t.success;
    final outColor = t.destructive;

    // Running totals: days of this month, or months of this year.
    final List<String> runLabels;
    final List<double> runIn;
    final List<double> runOut;
    if (year) {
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

    final balance = flow.explainedBalance(
      DateTime(from.year, from.month, from.day - 1),
    );
    final sources = flow.incomeBySource(from, today);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: MinimalInsets.screen,
          child: MinimalStatRow(
            children: [
              MinimalStat(label: 'Came in', value: m(income)),
              MinimalStat(label: 'Went out', value: m(spent)),
              MinimalStat(
                label: net.isNegative ? 'Short by' : 'Kept',
                value: m(net.abs()),
                tone: net.isNegative ? MinimalTone.destructive : null,
              ),
            ],
          ),
        ),
        const MinimalSectionHeader('Commentary'),
        for (final x in comments)
          Padding(
            padding: MinimalInsets.horizontal16Vertical8,
            child: MinimalBanner(
              tone: switch (x.tone) {
                CommentTone.good => MinimalTone.success,
                CommentTone.caution => MinimalTone.warning,
                CommentTone.bad => MinimalTone.destructive,
                CommentTone.neutral => MinimalTone.neutral,
              },
              icon: switch (x.tone) {
                CommentTone.good => LucideIcons.trendingUp,
                CommentTone.caution => LucideIcons.triangleAlert,
                CommentTone.bad => LucideIcons.trendingDown,
                CommentTone.neutral => LucideIcons.info,
              },
              title: x.title,
              message: x.message,
            ),
          ),
        if (months.isNotEmpty)
          ChartPanel(
            title: year
                ? 'Each month ${period.current ? 'this year' : 'of ${period.start.year}'}'
                : 'Last ${months.length} months',
            note: 'Bars: in and out. Line: what was left. Tap a point.',
            legend: [
              ('Came in', inColor),
              ('Went out', outColor),
              ('Left over', t.primary),
            ],
            child: CombinedChart(
              labels: [for (final x in months) _monthNames[x.month.month - 1]],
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
        ChartPanel(
          title: 'Running total ${period.span}',
          note:
              'When the red line is above the green, more has gone out '
              'than came in.',
          legend: [('Came in', inColor), ('Went out', outColor)],
          child: LinesChart(
            labels: runLabels,
            labelEvery: year ? 1 : (runLabels.length / 6).ceil().clamp(1, 7),
            series: [
              ChartSeries('Came in', runIn, color: inColor),
              ChartSeries('Went out', runOut, color: outColor),
            ],
            format: fmt,
          ),
        ),
        if (balance.length >= 2 && flow.accounts.isNotEmpty)
          ChartPanel(
            title: 'Money in your accounts',
            note:
                'Total at the end of each day, worked back from today\'s '
                'balances through your records. Tap for the amount.',
            child: LinesChart(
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
        if (sources.isNotEmpty) ...[
          const MinimalSectionHeader('Income by source'),
          Padding(
            padding: MinimalInsets.horizontal16Vertical8,
            child: Center(
              child: MinimalPieChart(
                slices: [
                  for (final s in sources)
                    MinimalChartSlice(
                      incomeName(s.key),
                      s.value.toDouble(),
                      color: incomeColor(s.key),
                    ),
                ],
                centerLabel: 'Total',
                centerValue: m(income),
                legend: false,
                format: fmt,
              ),
            ),
          ),
          MinimalListSection(
            children: [
              for (final s in sources)
                MinimalListTile(
                  title: incomeName(s.key),
                  icon: LucideIcons.circle,
                  iconColor: incomeColor(s.key),
                  subtitle: '${(s.value.ratioTo(income) * 100).round()}%',
                  meta: m(s.value),
                ),
            ],
          ),
        ],
        const MinimalGap(MinimalSpacing.s24),
      ],
    );
  }
}
