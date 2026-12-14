import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

/// Interactive charts (touch read-outs, pinch and drag to zoom) drawn with
/// fl_chart and dressed in the minimal_ui theme, for the chart types
/// minimal_ui doesn't have: stacked, grouped and horizontal bars, combined
/// bar and line, scatter, bubble and radar.

/// One named series of values, one per label.
class ChartSeries {
  const ChartSeries(this.name, this.values, {required this.color});

  final String name;
  final List<double> values;
  final Color color;
}

/// "1.2k", "20k", "1.5M": axis labels that fit.
String compactAmount(double v) {
  final a = v.abs();
  final sign = v < 0 ? '-' : '';
  if (a >= 1e6) return '$sign${_trim(a / 1e6)}M';
  if (a >= 1e3) return '$sign${_trim(a / 1e3)}k';
  return '$sign${a.round()}';
}

String _trim(double v) =>
    v >= 10 ? v.round().toString() : v.toStringAsFixed(1).replaceAll('.0', '');

/// A round step for about four grid lines up to [max].
double niceStep(double max) {
  if (max <= 0) return 1;
  final rough = max / 4;
  final p = math.pow(10, (math.log(rough) / math.ln10).floor()).toDouble();
  final f = rough / p;
  final s = f <= 1 ? 1 : (f <= 2 ? 2 : (f <= 5 ? 5 : 10));
  return s * p;
}

double _niceMax(double max) {
  final step = niceStep(max);
  return (max / step).ceil() * step;
}

/// Hides the amounts on chart axes below it, while amounts are hidden.
class ChartAmountsHidden extends InheritedWidget {
  const ChartAmountsHidden({
    super.key,
    required this.hidden,
    required super.child,
  });

  final bool hidden;

  static bool of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<ChartAmountsHidden>()
          ?.hidden ??
      false;

  @override
  bool updateShouldNotify(ChartAmountsHidden old) => old.hidden != hidden;
}

class _Look {
  _Look(BuildContext context)
    : t = context.minimalTheme,
      hidden = ChartAmountsHidden.of(context);

  final MinimalThemeData t;

  /// Amounts are hidden: axes show no figures.
  final bool hidden;

  TextStyle get axis =>
      t.text.caption.copyWith(color: t.mutedForeground, fontSize: 10);
  TextStyle get tip => t.text.caption.copyWith(color: t.background);
  TextStyle get tipStrong =>
      t.text.caption.copyWith(color: t.background, fontWeight: FontWeight.w600);
  Color get tipBg => t.foreground;
  Color get grid => t.border;

  FlGridData gridData(double step, {bool vertical = false}) => FlGridData(
    drawVerticalLine: vertical,
    drawHorizontalLine: !vertical,
    horizontalInterval: step,
    verticalInterval: step,
    getDrawingHorizontalLine: (_) => FlLine(color: grid, strokeWidth: 0.6),
    getDrawingVerticalLine: (_) => FlLine(color: grid, strokeWidth: 0.6),
  );

  AxisTitles amountAxis(double step, {double reserved = 36}) => AxisTitles(
    sideTitles: SideTitles(
      showTitles: true,
      reservedSize: reserved,
      interval: step,
      getTitlesWidget: (v, meta) => SideTitleWidget(
        meta: meta,
        child: Text(hidden ? '' : compactAmount(v), style: axis),
      ),
    ),
  );

  AxisTitles labelAxis(
    List<String> labels, {
    int every = 1,
    double reserved = 22,
  }) => AxisTitles(
    sideTitles: SideTitles(
      showTitles: true,
      reservedSize: reserved,
      interval: 1,
      getTitlesWidget: (v, meta) {
        final i = v.round();
        if (i != v || i < 0 || i >= labels.length || i % every != 0) {
          return const SizedBox.shrink();
        }
        return SideTitleWidget(
          meta: meta,
          child: Text(labels[i], style: axis),
        );
      },
    ),
  );

  static const none = AxisTitles();
}

/// Coloured dots with names, wrapped to fit.
class ChartLegend extends StatelessWidget {
  const ChartLegend(this.items, {super.key});

  final List<(String, Color)> items;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    return Wrap(
      spacing: MinimalSpacing.s12,
      runSpacing: MinimalSpacing.s4,
      children: [
        for (final (name, color) in items)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const MinimalGap(MinimalSpacing.s4),
              Flexible(
                child: Text(
                  name,
                  style: t.text.caption.copyWith(color: t.mutedForeground),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// A chart under a section header, with a one-line note and a legend.
class ChartPanel extends StatelessWidget {
  const ChartPanel({
    super.key,
    required this.title,
    this.note,
    this.legend,
    required this.child,
  });

  final String title;
  final String? note;
  final List<(String, Color)>? legend;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MinimalSectionHeader(title),
        Padding(
          padding: MinimalInsets.horizontal16Vertical8,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (note != null) ...[
                Text(
                  note!,
                  style: t.text.caption.copyWith(color: t.mutedForeground),
                ),
                const MinimalGap(MinimalSpacing.s8),
              ],
              if (legend != null && legend!.isNotEmpty) ...[
                ChartLegend(legend!),
                const MinimalGap(MinimalSpacing.s8),
              ],
              child,
            ],
          ),
        ),
      ],
    );
  }
}

/// Bars per label, either side by side ([stacked] false) or on top of each
/// other; [horizontal] lays them on their side. [average] draws a dashed
/// limit line.
class BarsChart extends StatelessWidget {
  const BarsChart({
    super.key,
    required this.labels,
    required this.series,
    required this.format,
    this.stacked = false,
    this.horizontal = false,
    this.average,
    this.averageLabel = 'Average',
    this.height = 200,
    this.labelEvery = 1,
    this.barColors,
  });

  final List<String> labels;
  final List<ChartSeries> series;
  final String Function(double) format;

  /// One colour per label, overriding the series colours of side-by-side
  /// bars: the first series in it, the others faded.
  final List<Color>? barColors;
  final bool stacked;
  final bool horizontal;
  final double? average;
  final String averageLabel;
  final double height;
  final int labelEvery;

  @override
  Widget build(BuildContext context) {
    final look = _Look(context);
    final n = labels.length;
    var top = 0.0;
    for (var i = 0; i < n; i++) {
      if (stacked) {
        top = math.max(top, series.fold(0.0, (s, x) => s + x.values[i]));
      } else {
        for (final s in series) {
          top = math.max(top, s.values[i]);
        }
      }
    }
    if (average != null) top = math.max(top, average!);
    final maxY = _niceMax(top <= 0 ? 1 : top);
    final step = niceStep(maxY);
    final groupWidth = horizontal ? 150.0 : 280.0;
    final rodWidth = stacked || series.length == 1
        ? math.min(22.0, groupWidth / math.max(n, 1) * 0.9)
        : math.min(10.0, groupWidth / math.max(n, 1) / series.length);

    final groups = [
      for (var i = 0; i < n; i++)
        if (stacked)
          BarChartGroupData(
            x: i,
            barRods: [
              () {
                var from = 0.0;
                final items = <BarChartRodStackItem>[];
                for (final s in series) {
                  final v = s.values[i];
                  if (v > 0) {
                    items.add(BarChartRodStackItem(from, from + v, s.color));
                  }
                  from += v;
                }
                return BarChartRodData(
                  toY: from,
                  width: rodWidth,
                  rodStackItems: items,
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(3),
                );
              }(),
            ],
          )
        else
          BarChartGroupData(
            x: i,
            barsSpace: 2,
            barRods: [
              for (final (k, s) in series.indexed)
                BarChartRodData(
                  toY: s.values[i],
                  width: rodWidth,
                  color: barColors == null
                      ? s.color
                      : k == 0
                      ? barColors![i]
                      : barColors![i].withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(3),
                ),
            ],
          ),
    ];

    final labelAxis = look.labelAxis(
      labels,
      every: labelEvery,
      reserved: horizontal ? 72 : 22,
    );
    return SizedBox(
      height: height,
      child: BarChart(
        BarChartData(
          maxY: maxY,
          minY: 0,
          rotationQuarterTurns: horizontal ? 1 : 0,
          alignment: BarChartAlignment.spaceAround,
          barGroups: groups,
          gridData: look.gridData(step),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            leftTitles: horizontal ? _Look.none : look.amountAxis(step),
            rightTitles: horizontal
                ? look.amountAxis(step, reserved: 24)
                : _Look.none,
            topTitles: _Look.none,
            bottomTitles: labelAxis,
          ),
          extraLinesData: average == null
              ? null
              : ExtraLinesData(
                  horizontalLines: [
                    HorizontalLine(
                      y: average!,
                      color: look.t.warning,
                      strokeWidth: 1,
                      dashArray: [4, 4],
                      label: HorizontalLineLabel(
                        show: true,
                        alignment: Alignment.topRight,
                        style: look.axis.copyWith(color: look.t.warning),
                        labelResolver: (_) => look.hidden
                            ? averageLabel
                            : '$averageLabel ${compactAmount(average!)}',
                      ),
                    ),
                  ],
                ),
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              getTooltipColor: (_) => look.tipBg,
              fitInsideHorizontally: true,
              fitInsideVertically: true,
              getTooltipItem: (group, gi, rod, ri) {
                final lines = stacked
                    ? [
                        for (final s in series)
                          if (s.values[gi] > 0)
                            '${s.name}: ${format(s.values[gi])}',
                      ]
                    : ['${series[ri].name}: ${format(rod.toY)}'];
                return BarTooltipItem(
                  '${labels[gi]}\n',
                  look.tipStrong,
                  children: [TextSpan(text: lines.join('\n'), style: look.tip)],
                  textAlign: TextAlign.left,
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Lines over labels; [filled] shades under each line. A dashed line marks
/// [limit] when given.
class LinesChart extends StatelessWidget {
  const LinesChart({
    super.key,
    required this.labels,
    required this.series,
    required this.format,
    this.filled = true,
    this.height = 200,
    this.labelEvery = 1,
  });

  final List<String> labels;
  final List<ChartSeries> series;
  final String Function(double) format;
  final bool filled;
  final double height;
  final int labelEvery;

  @override
  Widget build(BuildContext context) {
    final look = _Look(context);
    var top = 0.0;
    for (final s in series) {
      for (final v in s.values) {
        top = math.max(top, v);
      }
    }
    final maxY = _niceMax(top <= 0 ? 1 : top);
    final step = niceStep(maxY);
    return SizedBox(
      height: height,
      child: LineChart(
        LineChartData(
          minY: 0,
          maxY: maxY,
          minX: 0,
          maxX: math.max(labels.length - 1, 1).toDouble(),
          gridData: look.gridData(step),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            leftTitles: look.amountAxis(step),
            rightTitles: _Look.none,
            topTitles: _Look.none,
            bottomTitles: look.labelAxis(labels, every: labelEvery),
          ),
          lineBarsData: [
            for (final s in series)
              LineChartBarData(
                spots: [
                  for (var i = 0; i < s.values.length; i++)
                    FlSpot(i.toDouble(), s.values[i]),
                ],
                color: s.color,
                barWidth: 2,
                isCurved: false,
                dotData: FlDotData(show: s.values.length <= 12),
                belowBarData: BarAreaData(
                  show: filled,
                  color: s.color.withValues(alpha: 0.12),
                ),
              ),
          ],
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => look.tipBg,
              fitInsideHorizontally: true,
              fitInsideVertically: true,
              getTooltipItems: (spots) => [
                for (final (k, s) in spots.indexed)
                  LineTooltipItem(
                    k == 0 ? '${labels[s.x.round()]}\n' : '',
                    look.tipStrong,
                    children: [
                      TextSpan(
                        text: '${series[s.barIndex].name}: ${format(s.y)}',
                        style: look.tip,
                      ),
                    ],
                    textAlign: TextAlign.left,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bars side by side per label with a line drawn over them on the same
/// scale, like income and spending bars with the net as a line. The line
/// may go below zero.
class CombinedChart extends StatelessWidget {
  const CombinedChart({
    super.key,
    required this.labels,
    required this.bars,
    required this.line,
    required this.format,
    this.height = 220,
  });

  final List<String> labels;
  final List<ChartSeries> bars;
  final ChartSeries line;
  final String Function(double) format;
  final double height;

  @override
  Widget build(BuildContext context) {
    final look = _Look(context);
    final n = labels.length;
    var top = 0.0;
    var bottom = 0.0;
    for (final s in [...bars, line]) {
      for (final v in s.values) {
        top = math.max(top, v);
        bottom = math.min(bottom, v);
      }
    }
    final step = niceStep(math.max(top - bottom, 1));
    final maxY = (top / step).ceil() * step;
    final minY = (bottom / step).floor() * step;
    final titles = FlTitlesData(
      leftTitles: look.amountAxis(step, reserved: 40),
      rightTitles: _Look.none,
      topTitles: _Look.none,
      bottomTitles: look.labelAxis(labels),
    );
    final rod = math.min(14.0, 260 / math.max(n, 1) / bars.length * 0.8);
    return SizedBox(
      height: height,
      child: Stack(
        children: [
          BarChart(
            BarChartData(
              minY: minY,
              maxY: maxY,
              alignment: BarChartAlignment.spaceAround,
              gridData: look.gridData(step),
              borderData: FlBorderData(show: false),
              titlesData: titles,
              barTouchData: BarTouchData(enabled: false),
              barGroups: [
                for (var i = 0; i < n; i++)
                  BarChartGroupData(
                    x: i,
                    barsSpace: 3,
                    barRods: [
                      for (final s in bars)
                        BarChartRodData(
                          toY: s.values[i],
                          width: rod,
                          color: s.color,
                          borderRadius: BorderRadius.circular(3),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          // Same axes as the bars; x runs from -0.5 to n-0.5 so point i
          // sits over the middle of bar group i.
          LineChart(
            LineChartData(
              minY: minY,
              maxY: maxY,
              minX: -0.5,
              maxX: n - 0.5,
              gridData: const FlGridData(show: false),
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 40,
                    interval: step,
                    getTitlesWidget: (_, _) => const SizedBox.shrink(),
                  ),
                ),
                rightTitles: _Look.none,
                topTitles: _Look.none,
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 22,
                    getTitlesWidget: (_, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
              extraLinesData: ExtraLinesData(
                horizontalLines: [
                  if (minY < 0)
                    HorizontalLine(
                      y: 0,
                      color: look.t.mutedForeground,
                      strokeWidth: 0.8,
                    ),
                ],
              ),
              lineBarsData: [
                LineChartBarData(
                  spots: [
                    for (var i = 0; i < n; i++)
                      FlSpot(i.toDouble(), line.values[i]),
                  ],
                  color: line.color,
                  barWidth: 2,
                  dotData: const FlDotData(show: true),
                ),
              ],
              lineTouchData: LineTouchData(
                touchSpotThreshold: 60,
                touchTooltipData: LineTouchTooltipData(
                  getTooltipColor: (_) => look.tipBg,
                  fitInsideHorizontally: true,
                  fitInsideVertically: true,
                  getTooltipItems: (spots) => [
                    for (final s in spots)
                      LineTooltipItem(
                        '${labels[s.x.round()]}\n',
                        look.tipStrong,
                        textAlign: TextAlign.left,
                        children: [
                          TextSpan(
                            text: [
                              for (final b in bars)
                                '${b.name}: ${format(b.values[s.x.round()])}',
                              '${line.name}: ${format(s.y)}',
                            ].join('\n'),
                            style: look.tip,
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A dot for each point; a [ScatterPoint.size] above zero makes it a
/// bubble chart. Pinch or drag to zoom along x.
class ScatterPoint {
  const ScatterPoint(
    this.x,
    this.y, {
    required this.color,
    required this.label,
    this.size = 0,
  });

  final double x;
  final double y;
  final Color color;
  final String label;

  /// Relative size, 0 for a plain dot.
  final double size;
}

class DotsChart extends StatelessWidget {
  const DotsChart({
    super.key,
    required this.points,
    required this.xLabel,
    required this.minX,
    required this.maxX,
    this.xStep,
    this.yFormat = compactAmount,
    this.height = 220,
  });

  final List<ScatterPoint> points;
  final String Function(double x) xLabel;
  final double minX;
  final double maxX;
  final double? xStep;
  final String Function(double) yFormat;
  final double height;

  @override
  Widget build(BuildContext context) {
    final look = _Look(context);
    var top = 0.0;
    var biggest = 0.0;
    for (final p in points) {
      top = math.max(top, p.y);
      biggest = math.max(biggest, p.size);
    }
    final maxY = _niceMax(top <= 0 ? 1 : top * 1.1);
    final step = niceStep(maxY);
    final xs = xStep ?? niceStep(maxX - minX);
    double radius(ScatterPoint p) =>
        biggest == 0 || p.size == 0 ? 4 : 5 + 17 * math.sqrt(p.size / biggest);
    return SizedBox(
      height: height,
      child: ScatterChart(
        ScatterChartData(
          minX: minX,
          maxX: maxX,
          minY: 0,
          maxY: maxY,
          gridData: look.gridData(step),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            leftTitles: look.amountAxis(step),
            rightTitles: _Look.none,
            topTitles: _Look.none,
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 22,
                interval: xs,
                getTitlesWidget: (v, meta) => SideTitleWidget(
                  meta: meta,
                  child: Text(xLabel(v), style: look.axis),
                ),
              ),
            ),
          ),
          scatterSpots: [
            for (final p in points)
              ScatterSpot(
                p.x,
                p.y,
                dotPainter: FlDotCirclePainter(
                  radius: radius(p),
                  color: p.color.withValues(alpha: p.size > 0 ? 0.55 : 0.85),
                  strokeWidth: p.size > 0 ? 1 : 0,
                  strokeColor: p.color,
                ),
              ),
          ],
          scatterTouchData: ScatterTouchData(
            touchTooltipData: ScatterTouchTooltipData(
              getTooltipColor: (_) => look.tipBg,
              fitInsideHorizontally: true,
              fitInsideVertically: true,
              getTooltipItems: (spot) {
                final p = points.firstWhere(
                  (p) => p.x == spot.x && p.y == spot.y,
                  orElse: () => points.first,
                );
                return ScatterTooltipItem(
                  p.label,
                  textStyle: look.tip,
                  textAlign: TextAlign.left,
                );
              },
            ),
          ),
        ),
        transformationConfig: const FlTransformationConfig(
          scaleAxis: FlScaleAxis.horizontal,
          maxScale: 4,
        ),
      ),
    );
  }
}

/// Values around a circle, one spoke per label; at least three labels.
class SpokesChart extends StatelessWidget {
  const SpokesChart({
    super.key,
    required this.labels,
    required this.series,
    this.height = 240,
  });

  final List<String> labels;
  final List<ChartSeries> series;
  final double height;

  @override
  Widget build(BuildContext context) {
    final look = _Look(context);
    return SizedBox(
      height: height,
      child: RadarChart(
        RadarChartData(
          radarShape: RadarShape.polygon,
          dataSets: [
            for (final s in series)
              RadarDataSet(
                dataEntries: [for (final v in s.values) RadarEntry(value: v)],
                fillColor: s.color.withValues(alpha: 0.18),
                borderColor: s.color,
                borderWidth: 2,
                entryRadius: 2.5,
              ),
          ],
          radarBorderData: BorderSide(color: look.grid),
          gridBorderData: BorderSide(color: look.grid, width: 0.8),
          tickBorderData: BorderSide(color: look.grid, width: 0.6),
          tickCount: 3,
          ticksTextStyle: look.axis.copyWith(color: Colors.transparent),
          titleTextStyle: look.axis.copyWith(fontSize: 11),
          titlePositionPercentageOffset: 0.12,
          getTitle: (i, _) => RadarChartTitle(text: labels[i]),
        ),
      ),
    );
  }
}
