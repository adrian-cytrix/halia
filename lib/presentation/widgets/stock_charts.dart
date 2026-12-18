import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/models/price_bar.dart';
import '../../domain/stocks/indicators.dart';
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

  // Indicator lines: distinct hues over the white paper.
  static const ma20 = Color(0xFF2563EB);
  static const ma50 = Color(0xFFF59E0B);
  static const ema9 = Color(0xFF7C3AED);
  static const ema21 = Color(0xFFDB2777);
  static const bb = Color(0xFF0891B2);
  static const bbFill = Color(0x140891B2);
  static const tenkan = Color(0xFFE11D48);
  static const kijun = Color(0xFF1E40AF);
  static const spanA = Color(0xFF16A34A);
  static const spanB = Color(0xFFDC2626);
  static const cloud = Color(0x1A16A34A);
  static const lagging = Color(0xFF84CC16);
  static const volumeUp = Color(0xFFA1A1AA);
  static const volumeDown = Color(0xFF3F3F46);
  static const volumeMa = Color(0xFFF59E0B);
}

/// What can be drawn over (or under) the candles.
enum ChartIndicator {
  tpo('TPO'),
  ma('MA'),
  ema('EMA'),
  bb('BB'),
  ichimoku('Ichimoku'),
  volume('Vol');

  const ChartIndicator(this.label);

  final String label;

  /// Legend entries: the lines this indicator draws and their colours.
  List<(String, Color)> get legend => switch (this) {
    tpo => const [('TPO POC / value area', CandleInk.pocBar)],
    ma => const [('MA 20', CandleInk.ma20), ('MA 50', CandleInk.ma50)],
    ema => const [('EMA 9', CandleInk.ema9), ('EMA 21', CandleInk.ema21)],
    bb => const [('BB 20, 2', CandleInk.bb)],
    ichimoku => const [
      ('Tenkan 9', CandleInk.tenkan),
      ('Kijun 26', CandleInk.kijun),
      ('Span A', CandleInk.spanA),
      ('Span B 52', CandleInk.spanB),
      ('Chikou', CandleInk.lagging),
    ],
    volume => const [
      ('Volume', CandleInk.volumeDown),
      ('Vol MA 20', CandleInk.volumeMa),
    ],
  };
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
///
/// [indicators] adds moving averages, Bollinger bands, Ichimoku and a
/// volume pane, computed over [history] (the whole series at the same bar
/// size, where `history[from]` is `bars[0]`) so they are already settled at
/// the left edge.
class CandlestickPanel extends StatelessWidget {
  const CandlestickPanel({
    super.key,
    required this.bars,
    this.overlay,
    this.weekly = false,
    this.indicators = const {},
    this.history,
    this.from = 0,
  });

  final List<PriceBar> bars;
  final Set<ChartIndicator> indicators;
  final List<PriceBar>? history;
  final int from;

  /// Bars the Ichimoku cloud is drawn ahead of the latest bar.
  static const _ahead = 26;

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
    final lines = _IndicatorLines.of(
      history ?? bars,
      from: history == null ? 0 : from,
      count: bars.length,
      indicators: indicators,
    );
    for (final v in lines.priceValues) {
      lo = math.min(lo, v);
      hi = math.max(hi, v);
    }
    final ahead = indicators.contains(ChartIndicator.ichimoku) ? _ahead : 0;
    final maxX = bars.length - 0.5 + ahead;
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
            final slot = (c.maxWidth - 52) / (bars.length + ahead);
            final body = (slot * 0.7).clamp(1.0, 14.0);
            final labels = labelsFor(c.maxWidth - _rightAxis);
            final chart = CandlestickChart(
              CandlestickChartData(
                minX: -0.5,
                maxX: maxX,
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
            final priced = Stack(
              children: [
                if (profile != null)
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
                if (lines.bars.isNotEmpty)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: LineChart(
                        LineChartData(
                          minX: -0.5,
                          maxX: maxX,
                          minY: minY,
                          maxY: maxY,
                          lineBarsData: lines.bars,
                          betweenBarsData: lines.fills,
                          lineTouchData: const LineTouchData(enabled: false),
                          gridData: const FlGridData(show: false),
                          borderData: FlBorderData(show: false),
                          clipData: const FlClipData.all(),
                          titlesData: const FlTitlesData(
                            topTitles: AxisTitles(),
                            leftTitles: AxisTitles(),
                            rightTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: _rightAxis,
                                getTitlesWidget: _noTitle,
                              ),
                            ),
                            bottomTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: _bottomAxis,
                                getTitlesWidget: _noTitle,
                              ),
                            ),
                          ),
                        ),
                        duration: Duration.zero,
                      ),
                    ),
                  ),
              ],
            );
            if (!indicators.contains(ChartIndicator.volume)) return priced;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: priced),
                SizedBox(
                  height: math.max(48, c.maxHeight * 0.2),
                  child: Padding(
                    padding: const EdgeInsets.only(top: MinimalSpacing.s4),
                    child: CustomPaint(
                      painter: _VolumePainter(
                        bars: bars,
                        average: lines.volumeAverage,
                        maxX: maxX,
                        rightAxis: _rightAxis,
                        bodyWidth: body,
                        label: axis,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  static Widget _noTitle(double value, TitleMeta meta) =>
      const SizedBox.shrink();
}

/// The indicator lines for the shown bars, from the whole history.
class _IndicatorLines {
  _IndicatorLines(this.bars, this.fills, this.priceValues, this.volumeAverage);

  final List<LineChartBarData> bars;
  final List<BetweenBarsData> fills;

  /// Every plotted price, to fit the y axis.
  final List<double> priceValues;

  /// 20-bar volume average for the shown bars (null where unsettled).
  final List<double?> volumeAverage;

  static _IndicatorLines of(
    List<PriceBar> history, {
    required int from,
    required int count,
    required Set<ChartIndicator> indicators,
  }) {
    final closes = [for (final b in history) b.close.toDouble()];
    final bars = <LineChartBarData>[];
    final fills = <BetweenBarsData>[];
    final values = <double>[];

    // x of history index i is i - from; only shown x (and the cloud ahead)
    // are kept.
    LineChartBarData line(
      List<double?> v,
      Color color, {
      double width = 1.2,
      List<int>? dash,
      int extra = 0,
    }) {
      final spots = <FlSpot>[];
      for (var i = from; i < math.min(v.length, from + count + extra); i++) {
        final y = v[i];
        if (y == null) {
          if (spots.isNotEmpty && spots.last != FlSpot.nullSpot) {
            spots.add(FlSpot.nullSpot);
          }
          continue;
        }
        spots.add(FlSpot((i - from).toDouble(), y));
        values.add(y);
      }
      while (spots.isNotEmpty && spots.last == FlSpot.nullSpot) {
        spots.removeLast();
      }
      return LineChartBarData(
        spots: spots,
        color: color,
        barWidth: width,
        dashArray: dash,
        dotData: const FlDotData(show: false),
        isCurved: false,
      );
    }

    void add(LineChartBarData l) {
      if (l.spots.isNotEmpty) bars.add(l);
    }

    if (indicators.contains(ChartIndicator.ma)) {
      add(line(sma(closes, 20), CandleInk.ma20));
      add(line(sma(closes, 50), CandleInk.ma50));
    }
    if (indicators.contains(ChartIndicator.ema)) {
      add(line(ema(closes, 9), CandleInk.ema9));
      add(line(ema(closes, 21), CandleInk.ema21));
    }
    if (indicators.contains(ChartIndicator.bb)) {
      final b = bollinger(closes);
      final upper = line(b.upper, CandleInk.bb, width: 1);
      final lower = line(b.lower, CandleInk.bb, width: 1);
      if (upper.spots.isNotEmpty && lower.spots.isNotEmpty) {
        bars
          ..add(upper)
          ..add(lower);
        fills.add(
          BetweenBarsData(
            fromIndex: bars.length - 2,
            toIndex: bars.length - 1,
            color: CandleInk.bbFill,
          ),
        );
      }
      add(line(b.middle, CandleInk.bb, width: 1, dash: const [4, 3]));
    }
    if (indicators.contains(ChartIndicator.ichimoku)) {
      final k = ichimoku(
        [for (final b in history) b.high.toDouble()],
        [for (final b in history) b.low.toDouble()],
        closes,
      );
      // The cloud is drawn only where both spans exist, so the fill
      // between them lines up.
      List<double?> both(List<double?> v) => [
        for (var i = 0; i < v.length; i++)
          k.spanA[i] != null && k.spanB[i] != null ? v[i] : null,
      ];
      final a = line(
        both(k.spanA),
        CandleInk.spanA,
        width: 0.8,
        extra: CandlestickPanel._ahead,
      );
      final b = line(
        both(k.spanB),
        CandleInk.spanB,
        width: 0.8,
        extra: CandlestickPanel._ahead,
      );
      if (a.spots.isNotEmpty && b.spots.isNotEmpty) {
        bars
          ..add(a)
          ..add(b);
        fills.add(
          BetweenBarsData(
            fromIndex: bars.length - 2,
            toIndex: bars.length - 1,
            color: CandleInk.cloud,
          ),
        );
      }
      add(line(k.conversion, CandleInk.tenkan));
      add(line(k.base, CandleInk.kijun));
      add(line(k.lagging, CandleInk.lagging, width: 1));
    }
    List<double?> volumeAverage = const [];
    if (indicators.contains(ChartIndicator.volume)) {
      final avg = sma([for (final b in history) b.volume.toDouble()], 20);
      volumeAverage = avg.sublist(from, math.min(avg.length, from + count));
    }
    return _IndicatorLines(bars, fills, values, volumeAverage);
  }
}

/// Volume bars under the candles on the same x positions, with their
/// 20-bar average as a line and the largest bar's size on the right.
class _VolumePainter extends CustomPainter {
  _VolumePainter({
    required this.bars,
    required this.average,
    required this.maxX,
    required this.rightAxis,
    required this.bodyWidth,
    required this.label,
  });

  final List<PriceBar> bars;
  final List<double?> average;
  final double maxX;
  final double rightAxis;
  final double bodyWidth;
  final TextStyle label;

  @override
  void paint(Canvas canvas, Size size) {
    final plotW = size.width - rightAxis;
    final top = math.max(
      bars.fold<int>(0, (m, b) => math.max(m, b.volume)).toDouble(),
      average.fold<double>(0, (m, v) => math.max(m, v ?? 0)),
    );
    if (top <= 0) return;
    double x(int i) => (i + 0.5) / (maxX + 0.5) * plotW;
    double y(double v) => size.height - v / top * size.height;
    final paint = Paint();
    for (final (i, b) in bars.indexed) {
      paint.color = b.isUp ? CandleInk.volumeUp : CandleInk.volumeDown;
      canvas.drawRect(
        Rect.fromLTRB(
          x(i) - bodyWidth / 2,
          y(b.volume.toDouble()),
          x(i) + bodyWidth / 2,
          size.height,
        ),
        paint,
      );
    }
    final path = Path();
    var started = false;
    for (final (i, v) in average.indexed) {
      if (v == null) {
        started = false;
        continue;
      }
      started ? path.lineTo(x(i), y(v)) : path.moveTo(x(i), y(v));
      started = true;
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = CandleInk.volumeMa
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    final tp = TextPainter(
      text: TextSpan(text: 'Vol ${compactAmount(top)}', style: label),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: rightAxis);
    tp.paint(canvas, Offset(plotW + 4, 0));
  }

  @override
  bool shouldRepaint(_VolumePainter old) =>
      old.bars != bars || old.average != average || old.maxX != maxX;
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
