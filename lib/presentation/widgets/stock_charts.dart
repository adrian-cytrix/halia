import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/models/price_bar.dart';
import '../../domain/stocks/market_profile.dart';
import 'charts.dart';

/// Daily candlesticks and the monthly TPO profile of one stock, drawn with
/// fl_chart.

const _monthAbbr = [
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

/// "5 Dec 2026".
String chartDay(DateTime d) => '${d.day} ${_monthAbbr[d.month - 1]} ${d.year}';

/// "Dec 2026".
String chartMonth(DateTime d) => '${_monthAbbr[d.month - 1]} ${d.year}';

/// Candle colours the owner chose: a plain black-and-white chart. Up days
/// have a white body, down days a black one, and every wick is pure black,
/// so the chart sits on white paper in light and dark mode alike.
abstract final class CandleInk {
  static const ink = Color(0xFF000000);
  static const paper = Color(0xFFFFFFFF);
  static const grid = Color(0xFFE4E4E7);
  static const muted = Color(0xFF52525B);

  // TPO overlay: greys over the white paper, see-through so the candles
  // beneath stay readable.
  static const valueArea = Color(0x14000000);
  static const month = Color(0x0A000000);
  static const bar = Color(0x26000000);
  static const valueBar = Color(0x40000000);
  static const pocBar = Color(0x8C000000);
}

/// Decimals that show a step of [step] on an axis.
int _decimalsFor(double step) {
  if (step >= 1) return 0;
  return math.min(4, (-math.log(step) / math.ln10).ceil());
}

/// Daily candlesticks for [bars] (oldest first): white bodies for up days,
/// black for down days, black wicks. Drag-free; tap a candle for its prices.
///
/// With an [overlay], that month's TPO profile is drawn over the candles on
/// the same price scale: a histogram of letters per row along the right
/// edge, the value area as a band across the chart, the point of control
/// as a line, and the month's candles shaded.
class CandlestickPanel extends StatelessWidget {
  const CandlestickPanel({
    super.key,
    required this.bars,
    this.overlay,
    this.weekly = false,
  });

  final List<PriceBar> bars;

  /// Each bar is a week, dated on its first trading day.
  final bool weekly;
  final MarketProfile? overlay;

  /// Room the price axis takes on the right and the dates below.
  static const _rightAxis = 48.0;
  static const _bottomAxis = 22.0;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    if (bars.isEmpty) return const SizedBox.shrink();
    var lo = bars.first.low.toDouble();
    var hi = bars.first.high.toDouble();
    for (final b in bars) {
      lo = math.min(lo, b.low.toDouble());
      hi = math.max(hi, b.high.toDouble());
    }
    final profile = overlay;
    if (profile != null) {
      lo = math.min(lo, profile.low.toDouble());
      hi = math.max(hi, profile.high.toDouble());
    }
    final span = hi - lo;
    final step = niceStep(span == 0 ? hi.abs() + 1 : span);
    final minY = (lo / step).floor() * step;
    final maxY = math.max((hi / step).ceil() * step, minY + step);
    final decimals = _decimalsFor(step);

    // A month label under the first candle of each month, thinned out so
    // labels don't collide.
    // The first candle's month is left unlabelled: its label would hang
    // off the chart's left edge.
    final monthStarts = <int>[
      for (var i = 1; i < bars.length; i++)
        if (bars[i].day.month != bars[i - 1].day.month) i,
    ];

    final axis = t.text.caption.copyWith(color: CandleInk.muted, fontSize: 10);
    // About one label per 80 px, so they never run into each other.
    Map<int, String> labelsFor(double width) {
      final everyMonth = math.max(
        1,
        (monthStarts.length / math.max(2, width ~/ 80)).ceil(),
      );
      // The year shows on the first label and wherever it changes.
      final labels = <int, String>{};
      int? lastYear;
      for (final (n, i) in monthStarts.indexed) {
        if (n % everyMonth != 0) continue;
        final d = bars[i].day;
        labels[i] = d.year == lastYear
            ? _monthAbbr[d.month - 1]
            : chartMonth(d);
        lastYear = d.year;
      }
      return labels;
    }

    final annotations = <HorizontalRangeAnnotation>[];
    final monthBand = <VerticalRangeAnnotation>[];
    if (profile != null) {
      annotations.add(
        HorizontalRangeAnnotation(
          y1: profile.valueAreaLowPrice.toDouble(),
          y2: profile.valueAreaHighPrice.toDouble(),
          color: CandleInk.valueArea,
        ),
      );
      final inMonth = [
        for (final (i, b) in bars.indexed)
          if (b.day.year == profile.month.year &&
              b.day.month == profile.month.month)
            i,
      ];
      if (inMonth.isNotEmpty) {
        monthBand.add(
          VerticalRangeAnnotation(
            x1: inMonth.first - 0.5,
            x2: inMonth.last + 0.5,
            color: CandleInk.month,
          ),
        );
      }
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: CandleInk.paper,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: t.border),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          MinimalSpacing.s8,
          MinimalSpacing.s16,
          MinimalSpacing.s4,
          MinimalSpacing.s8,
        ),
        child: LayoutBuilder(
          builder: (context, c) {
            final slot = (c.maxWidth - 52) / bars.length;
            final body = (slot * 0.7).clamp(1.0, 14.0);
            final labels = labelsFor(c.maxWidth - _rightAxis);
            final chart = CandlestickChart(
              CandlestickChartData(
                minX: -0.5,
                maxX: bars.length - 0.5,
                minY: minY,
                maxY: maxY,
                candlestickSpots: [
                  for (final (i, b) in bars.indexed)
                    CandlestickSpot(
                      x: i.toDouble(),
                      open: b.open.toDouble(),
                      high: b.high.toDouble(),
                      low: b.low.toDouble(),
                      close: b.close.toDouble(),
                    ),
                ],
                candlestickPainter: DefaultCandlestickPainter(
                  candlestickStyleProvider: (spot, _) => CandlestickStyle(
                    lineColor: CandleInk.ink,
                    lineWidth: 1,
                    bodyStrokeColor: CandleInk.ink,
                    bodyStrokeWidth: 1,
                    bodyFillColor: spot.isUp ? CandleInk.paper : CandleInk.ink,
                    bodyWidth: body,
                    bodyRadius: 0,
                  ),
                ),
                gridData: FlGridData(
                  drawVerticalLine: false,
                  horizontalInterval: step,
                  getDrawingHorizontalLine: (_) =>
                      const FlLine(color: CandleInk.grid, strokeWidth: 0.6),
                ),
                borderData: FlBorderData(show: false),
                rangeAnnotations: RangeAnnotations(
                  horizontalRangeAnnotations: annotations,
                  verticalRangeAnnotations: monthBand,
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  leftTitles: const AxisTitles(),
                  rightTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: _rightAxis,
                      interval: step,
                      getTitlesWidget: (v, meta) => SideTitleWidget(
                        meta: meta,
                        child: Text(v.toStringAsFixed(decimals), style: axis),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: _bottomAxis,
                      interval: 1,
                      getTitlesWidget: (v, meta) {
                        final i = v.round();
                        if (i != v || !labels.containsKey(i)) {
                          return const SizedBox.shrink();
                        }
                        final label = labels[i]!;
                        return SideTitleWidget(
                          meta: meta,
                          child: Text(label, style: axis),
                        );
                      },
                    ),
                  ),
                ),
                candlestickTouchData: CandlestickTouchData(
                  touchTooltipData: CandlestickTouchTooltipData(
                    fitInsideHorizontally: true,
                    fitInsideVertically: true,
                    getTooltipColor: (_) => CandleInk.ink,
                    getTooltipItems: (painter, spot, i) {
                      final b = bars[i];
                      final style = t.text.caption.copyWith(
                        color: CandleInk.paper,
                      );
                      String p(double v) =>
                          v.toStringAsFixed(math.max(2, _decimalsFor(step)));
                      return CandlestickTooltipItem(
                        '${weekly ? 'Week of ' : ''}${chartDay(b.day)}\n',
                        textStyle: style.copyWith(fontWeight: FontWeight.w600),
                        textAlign: TextAlign.left,
                        children: [
                          TextSpan(
                            text:
                                'O ${p(spot.open)}  H ${p(spot.high)}\n'
                                'L ${p(spot.low)}  C ${p(spot.close)}',
                            style: style,
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            );
            if (profile == null) return chart;
            return Stack(
              children: [
                Positioned(
                  left: 0,
                  top: 0,
                  right: _rightAxis,
                  bottom: _bottomAxis,
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _ProfileOverlayPainter(
                        profile: profile,
                        minY: minY,
                        maxY: maxY,
                      ),
                    ),
                  ),
                ),
                // Candles draw over the profile, so none are hidden.
                Positioned.fill(child: chart),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The TPO histogram along the right edge of the candle plot, and the
/// point of control as a line across it.
class _ProfileOverlayPainter extends CustomPainter {
  _ProfileOverlayPainter({
    required this.profile,
    required this.minY,
    required this.maxY,
  });

  final MarketProfile profile;
  final double minY;
  final double maxY;

  /// Share of the plot's width the longest row takes.
  static const reach = 0.3;

  @override
  void paint(Canvas canvas, Size size) {
    double y(double price) =>
        size.height - (price - minY) / (maxY - minY) * size.height;
    final rows = profile.rows;
    final widest = rows.fold<int>(1, (m, r) => math.max(m, r.count));
    final rowSize = profile.rowSize.toDouble();
    final paint = Paint();
    for (final (r, row) in rows.indexed) {
      if (row.count == 0) continue;
      final low = row.low.toDouble();
      final top = y(low + rowSize);
      final bottom = y(low);
      final width = size.width * reach * row.count / widest;
      paint.color = r == profile.pocIndex
          ? CandleInk.pocBar
          : r >= profile.valueAreaLow && r <= profile.valueAreaHigh
          ? CandleInk.valueBar
          : CandleInk.bar;
      // A hairline between rows keeps them apart when they're thin.
      final gap = (bottom - top) > 3 ? 0.5 : 0.0;
      canvas.drawRect(
        Rect.fromLTRB(size.width - width, top + gap, size.width, bottom - gap),
        paint,
      );
    }
    final poc = y(profile.pocPrice.toDouble());
    canvas.drawLine(
      Offset(0, poc),
      Offset(size.width, poc),
      Paint()
        ..color = CandleInk.ink
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_ProfileOverlayPainter old) =>
      old.profile != profile || old.minY != minY || old.maxY != maxY;
}

/// A monthly TPO (market profile) chart: one letter per trading day in
/// every price row its range touched, the value area shaded and the point
/// of control filled.
class TpoPanel extends StatelessWidget {
  const TpoPanel({super.key, required this.profile});

  final MarketProfile profile;

  /// Height of one price row where the panel picks its own height.
  static const rowHeight = 16.0;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    final rows = profile.rows;
    final widest = rows.fold<int>(0, (m, r) => math.max(m, r.count));
    final columns = math.max(widest + 1, 12);
    final decimals = _decimalsFor(profile.rowSize.toDouble());
    final every = math.max(1, (rows.length / 12).ceil());
    final axis = t.text.caption.copyWith(
      color: t.mutedForeground,
      fontSize: 10,
    );

    return LayoutBuilder(
      builder: (context, c) {
        const leftAxis = 48.0;
        final cellW = (c.maxWidth - leftAxis) / columns;
        final cellH = c.hasBoundedHeight
            ? (c.maxHeight - 8) / rows.length
            : rowHeight;
        final cell = Size(cellW, cellH);
        final fontSize = math.min(11.0, math.min(cellW, cellH) * 0.72);
        final spots = <ScatterSpot>[];
        for (final (r, row) in rows.indexed) {
          final isPoc = r == profile.pocIndex;
          final inValue =
              r >= profile.valueAreaLow && r <= profile.valueAreaHigh;
          for (final (j, letter) in row.letters.indexed) {
            spots.add(
              ScatterSpot(
                j + 0.5,
                r + 0.5,
                dotPainter: TpoLetterPainter(
                  letter: letter,
                  size: cell,
                  fill: isPoc
                      ? t.foreground
                      : inValue
                      ? t.muted
                      : null,
                  style: t.text.caption.copyWith(
                    fontSize: fontSize,
                    height: 1,
                    fontWeight: isPoc ? FontWeight.w600 : FontWeight.w400,
                    color: isPoc ? t.background : t.foreground,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            );
          }
        }
        final chart = ScatterChart(
          ScatterChartData(
            minX: 0,
            maxX: columns.toDouble(),
            minY: 0,
            maxY: rows.length.toDouble(),
            scatterSpots: spots,
            scatterTouchData: ScatterTouchData(enabled: false),
            gridData: const FlGridData(show: false),
            borderData: FlBorderData(
              show: true,
              border: Border(left: BorderSide(color: t.border)),
            ),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(),
              rightTitles: const AxisTitles(),
              bottomTitles: const AxisTitles(),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: leftAxis,
                  interval: 1,
                  getTitlesWidget: (v, meta) {
                    final r = v.round();
                    if (r != v || r < 0 || r >= rows.length || r % every != 0) {
                      return const SizedBox.shrink();
                    }
                    return SideTitleWidget(
                      meta: meta,
                      child: Text(
                        rows[r].low.toDouble().toStringAsFixed(decimals),
                        style: axis,
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
        if (c.hasBoundedHeight) return chart;
        return SizedBox(height: rows.length * rowHeight + 8, child: chart);
      },
    );
  }
}

/// Draws one TPO letter centred in its cell, on [fill] when given.
class TpoLetterPainter extends FlDotPainter {
  TpoLetterPainter({
    required this.letter,
    required this.size,
    required this.style,
    this.fill,
  });

  final String letter;
  final Size size;
  final TextStyle style;
  final Color? fill;

  @override
  void draw(Canvas canvas, FlSpot spot, Offset offsetInCanvas) {
    if (fill case final f?) {
      canvas.drawRect(
        Rect.fromCenter(
          center: offsetInCanvas,
          width: size.width,
          height: size.height,
        ),
        Paint()..color = f,
      );
    }
    final tp = TextPainter(
      text: TextSpan(text: letter, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, offsetInCanvas - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  Size getSize(FlSpot spot) => size;

  @override
  Color get mainColor => style.color ?? fill ?? const Color(0xFF000000);

  @override
  FlDotPainter lerp(FlDotPainter a, FlDotPainter b, double t) => b;

  @override
  List<Object?> get props => [letter, size, style, fill];
}
