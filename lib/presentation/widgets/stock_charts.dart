import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/models/price_bar.dart';
import '../../domain/stocks/chart_indicator.dart';
import '../../domain/stocks/indicator_plots.dart';
import '../../domain/stocks/indicators.dart';
import '../../domain/stocks/market_profile.dart';
import '../../domain/stocks/weekly_bars.dart';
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

/// "08:00".
String chartTime(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:'
    '${d.minute.toString().padLeft(2, '0')}';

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

  // TPO overlay: the value-area band and the month's candles, in greys
  // light enough for the candles to read through.
  static const valueArea = Color(0x1F000000);
  static const month = Color(0x0A000000);

  // TPO letter blocks and levels, market-profile style.
  static const tpoOutside = Color(0xE67CB342);
  static const tpoValue = Color(0xE64A7EC2);
  static const tpoPoc = Color(0xF2D9534F);

  /// The Time chart's line, as on the WebView chart.
  static const closes = Color(0xFF2962FF);

  /// Oscillators: signal lines and the MACD histogram.
  static const signal = Color(0xFFFF6D00);

  /// The legend's close and change: up and down, as on TradingView.
  static const up = Color(0xFF089981);
  static const down = Color(0xFFF23645);
  static const histogram = Color(0xFF26A69A);
  static const vahLine = Color(0xFF65A30D);
  static const pocLine = Color(0xFFE11D48);
  static const valLine = Color(0xFF7C3AED);

  // Ichimoku lines, as on TradingView (and the WebView chart).
  static const tenkan = Color(0xFF2962FF);
  static const kijun = Color(0xFFB71C1C);
  static const spanA = Color(0xFFA5D6A7);
  static const spanB = Color(0xFFEF9A9A);
  static const cloud = Color(0x1F43A047);
  static const lagging = Color(0xFF43A047);
  static const volumeUp = Color(0xFFA1A1AA);
  static const volumeDown = Color(0xFF3F3F46);

  // Ichimoku Impulse blocks, as in the Pine Script it comes from.
  static const impulseUp = Color(0xFF00E676);
  static const impulseFlat = Color(0xFF2979FF);
  static const impulseDown = Color(0xFFFF1744);
}

/// Legend entries for [c]: the lines it draws and their colours.
/// The colour of [c]'s plot [id] after the user's style.
Color _plotColor(IndicatorConfig c, String id) =>
    Color(IndicatorPlots.look(c, id)?.color ?? c.color);

List<(String, Color)> indicatorLegend(IndicatorConfig c) => switch (c.kind) {
  IndicatorKind.tpo => const [
    ('TPO', CandleInk.tpoValue),
    ('POC', CandleInk.tpoPoc),
    ('Outside VA', CandleInk.tpoOutside),
  ],
  IndicatorKind.impulse => const [
    ('Up', CandleInk.impulseUp),
    ('Neither', CandleInk.impulseFlat),
    ('Down', CandleInk.impulseDown),
  ],
  IndicatorKind.ichimoku => [
    ('Tenkan ${c.conversion}', _plotColor(c, 'tenkan')),
    ('Kijun ${c.base}', _plotColor(c, 'kijun')),
    ('Span A', _plotColor(c, 'spanA')),
    ('Span B ${c.spanB}', _plotColor(c, 'spanB')),
    ('Chikou ${c.displacement}', _plotColor(c, 'lagging')),
  ],
  IndicatorKind.macd => [
    ('MACD', Color(IndicatorPlots.mainColor(c))),
    ('Signal', CandleInk.signal),
    ('Histogram', CandleInk.histogram),
  ],
  IndicatorKind.stoch => [
    ('%K', Color(IndicatorPlots.mainColor(c))),
    ('%D', CandleInk.signal),
  ],
  IndicatorKind.squeeze => const [
    ('Up', CandleInk.impulseUp),
    ('Down', CandleInk.impulseDown),
    ('Squeeze on', CandleInk.ink),
  ],
  IndicatorKind.footprint => [
    ('Buying', Color(c.insideColor)),
    ('Selling', Color(c.outsideColor)),
  ],
  _ => [(c.label, Color(IndicatorPlots.mainColor(c)))],
};

/// Decimals that show a step of [step] on an axis.
int _decimalsFor(double step) {
  if (step >= 1) return 0;
  return math.min(10, (-math.log(step) / math.ln10).ceil());
}

/// Daily candlesticks for [bars] (oldest first): white bodies for up days,
/// black for down days, black wicks. Drag-free; tap a candle for its prices.
///
/// Each of [profiles] (monthly TPO profiles) is drawn over its own month's
/// candles on the same price scale: letter blocks from the month's first
/// candle, its value area as a grey band and its VAH, POC and VAL as lines
/// across that month. The latest month's levels are labelled on the right.
///
/// [indicators] adds moving averages, Bollinger bands, Ichimoku and a
/// volume pane, computed over [history] (the whole series at the same bar
/// size, where `history[from]` is `bars[0]`) so they are already settled at
/// the left edge.
class CandlestickPanel extends StatelessWidget {
  const CandlestickPanel({
    super.key,
    required this.bars,
    this.profiles = const [],
    this.size = BarSize.day,
    this.indicators = const [],
    this.history,
    this.from = 0,
    this.square = false,
  });

  final List<PriceBar> bars;

  /// Visible indicators, in drawing order. A TPO entry is drawn from
  /// [profiles]; the others are computed here.
  final List<IndicatorConfig> indicators;
  final List<PriceBar>? history;
  final int from;

  /// Square corners (full screen) instead of the card's rounded ones.
  final bool square;

  /// What each bar covers; a bar longer than a day is dated on its first
  /// trading day.
  final BarSize size;
  final List<MarketProfile> profiles;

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
    final tpoOpacity =
        (indicators
                .where((i) => i.kind == IndicatorKind.tpo)
                .firstOrNull
                ?.tpoOpacity ??
            30) /
        100;
    // Each profile over the candles of its own month.
    final segments = <_ProfileSegment>[];
    for (final p in profiles) {
      // The bars that cover the profile's days (with weekly bars, the
      // weeks they fall in, and so on).
      DateTime at(DateTime d) => size.startOf(d);
      final first = at(p.days.first.day);
      final last = at(p.days.last.day);
      final inMonth = [
        for (final (i, b) in bars.indexed)
          if (!at(b.day).isBefore(first) && !at(b.day).isAfter(last)) i,
      ];
      if (inMonth.isEmpty) continue;
      segments.add(_ProfileSegment(p, inMonth.first, inMonth.last));
      lo = math.min(lo, p.low.toDouble());
      hi = math.max(hi, p.high.toDouble());
    }
    final lines = _IndicatorLines.of(
      history ?? bars,
      from: history == null ? 0 : from,
      count: bars.length,
      indicators: indicators,
      closes: size == BarSize.line,
    );
    final impulseConfig = indicators
        .where((i) => i.kind == IndicatorKind.impulse)
        .firstOrNull;
    final impulse = impulseConfig == null
        ? null
        : () {
            final all = history ?? bars;
            final start = history == null ? 0 : from;
            final rows = ichimokuImpulse(
              [for (final b in all) b.high.toDouble()],
              [for (final b in all) b.low.toDouble()],
              [for (final b in all) b.close.toDouble()],
              conversionPeriod: impulseConfig.conversion,
              basePeriod: impulseConfig.base,
              spanBPeriod: impulseConfig.spanB,
              displacement: impulseConfig.displacement,
            );
            return rows.sublist(
              math.min(start, rows.length),
              math.min(rows.length, start + bars.length),
            );
          }();
    for (final v in lines.priceValues) {
      lo = math.min(lo, v);
      hi = math.max(hi, v);
    }
    final ahead = [
      for (final i in indicators)
        if (i.kind == IndicatorKind.ichimoku) i.displacement,
    ].fold<int>(0, math.max);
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
    // Bars shorter than a day get a label under each day instead.
    final intraday = size.intraday;
    // On the Time chart the candles stay unseen under their line.
    final asLine = size == BarSize.line;
    final ink = asLine ? CandleInk.ink.withValues(alpha: 0) : CandleInk.ink;
    DateTime local(PriceBar b) => intraday ? b.day.toLocal() : b.day;
    final monthStarts = <int>[
      for (var i = 1; i < bars.length; i++)
        if (intraday
            ? local(bars[i]).day != local(bars[i - 1]).day
            : bars[i].day.month != bars[i - 1].day.month)
          i,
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
        final d = local(bars[i]);
        if (intraday) {
          labels[i] = '${d.day} ${_monthAbbr[d.month - 1]}';
          continue;
        }
        labels[i] = d.year == lastYear
            ? _monthAbbr[d.month - 1]
            : chartMonth(d);
        lastYear = d.year;
      }
      return labels;
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: CandleInk.paper,
        borderRadius: BorderRadius.circular(square ? 0 : 12),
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
                    lineColor: ink,
                    lineWidth: 1,
                    bodyStrokeColor: ink,
                    bodyStrokeWidth: 1,
                    bodyFillColor: spot.isUp && !asLine ? CandleInk.paper : ink,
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
                        '${switch (size) {
                          BarSize.week => 'Week of ',
                          BarSize.month => 'Month of ',
                          BarSize.quarter => 'Quarter of ',
                          BarSize.threeDays => 'From ',
                          _ => '',
                        }}${chartDay(local(b))}${intraday ? ' ${chartTime(local(b))}' : ''}\n',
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
                if (segments.isNotEmpty)
                  Positioned(
                    left: 0,
                    top: 0,
                    right: _rightAxis,
                    bottom: _bottomAxis,
                    child: IgnorePointer(
                      child: CustomPaint(
                        painter: _ProfileOverlayPainter(
                          segments: segments,
                          maxX: maxX,
                          minY: minY,
                          maxY: maxY,
                          letters: false,
                          label: axis,
                          decimals: math.max(2, decimals),
                        ),
                      ),
                    ),
                  ),
                // Candles draw over the TPO lines; the letter blocks go on
                // top, at the left edge, as on a market-profile chart.
                Positioned.fill(child: chart),
                if (segments.isNotEmpty)
                  Positioned(
                    left: 0,
                    top: 0,
                    right: _rightAxis,
                    bottom: _bottomAxis,
                    child: IgnorePointer(
                      child: CustomPaint(
                        painter: _ProfileOverlayPainter(
                          segments: segments,
                          maxX: maxX,
                          minY: minY,
                          maxY: maxY,
                          letters: true,
                          label: axis,
                          decimals: math.max(2, decimals),
                          opacity: tpoOpacity,
                        ),
                      ),
                    ),
                  ),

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
            final hasVolume = indicators.any(
              (i) => i.kind == IndicatorKind.volume,
            );
            if (!hasVolume && impulse == null) return priced;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: priced),
                if (hasVolume)
                  SizedBox(
                    height: math.max(48, c.maxHeight * 0.2),
                    child: Padding(
                      padding: const EdgeInsets.only(top: MinimalSpacing.s4),
                      child: CustomPaint(
                        painter: _VolumePainter(
                          bars: bars,
                          average: lines.volumeAverage,
                          averageColor: lines.volumeColor,
                          maxX: maxX,
                          rightAxis: _rightAxis,
                          bodyWidth: body,
                          label: axis,
                        ),
                      ),
                    ),
                  ),
                if (impulse != null)
                  SizedBox(
                    height: math.max(45, c.maxHeight * 0.14),
                    child: Padding(
                      padding: const EdgeInsets.only(top: MinimalSpacing.s4),
                      child: CustomPaint(
                        painter: _ImpulsePainter(
                          rows: impulse,
                          showLabels: impulseConfig?.impulseLabels ?? false,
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
  _IndicatorLines(
    this.bars,
    this.fills,
    this.priceValues,
    this.volumeAverage,
    this.volumeColor,
  );

  final List<LineChartBarData> bars;
  final List<BetweenBarsData> fills;

  /// Every plotted price, to fit the y axis.
  final List<double> priceValues;

  /// The volume average for the shown bars (null where unsettled).
  final List<double?> volumeAverage;
  final Color volumeColor;

  static List<double> _source(List<PriceBar> h, PriceSource s) => [
    for (final b in h)
      switch (s) {
        PriceSource.close => b.close.toDouble(),
        PriceSource.open => b.open.toDouble(),
        PriceSource.high => b.high.toDouble(),
        PriceSource.low => b.low.toDouble(),
        PriceSource.hl2 => (b.high.toDouble() + b.low.toDouble()) / 2,
        PriceSource.hlc3 =>
          (b.high.toDouble() + b.low.toDouble() + b.close.toDouble()) / 3,
        PriceSource.ohlc4 =>
          (b.open.toDouble() +
                  b.high.toDouble() +
                  b.low.toDouble() +
                  b.close.toDouble()) /
              4,
      },
  ];

  static _IndicatorLines of(
    List<PriceBar> history, {
    required int from,
    required int count,
    required List<IndicatorConfig> indicators,
    bool closes = false,
  }) {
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

    // The Time chart: the closes take the candles' place.
    if (closes) {
      add(
        line(_source(history, PriceSource.close), CandleInk.closes, width: 1.6),
      );
    }

    void band(LineChartBarData upper, LineChartBarData lower, Color fill) {
      if (upper.spots.isEmpty || lower.spots.isEmpty) return;
      bars
        ..add(upper)
        ..add(lower);
      fills.add(
        BetweenBarsData(
          fromIndex: bars.length - 2,
          toIndex: bars.length - 1,
          color: fill,
        ),
      );
    }

    List<double?> volumeAverage = const [];
    var volumeColor = CandleInk.volumeDown;
    for (final c in indicators) {
      final color = Color(c.color);
      switch (c.kind) {
        case IndicatorKind.sma:
          add(
            line(
              sma(_source(history, c.source), c.length),
              color,
              width: c.width,
            ),
          );
        case IndicatorKind.ema:
          add(
            line(
              ema(_source(history, c.source), c.length),
              color,
              width: c.width,
            ),
          );
        case IndicatorKind.bb:
          final b = bollinger(
            _source(history, c.source),
            n: c.length,
            width: c.stdDev,
          );
          band(
            line(b.upper, color, width: c.width),
            line(b.lower, color, width: c.width),
            color.withValues(alpha: 0.08),
          );
          add(line(b.middle, color, width: 1, dash: const [4, 3]));
        case IndicatorKind.ichimoku:
          final k = ichimoku(
            [for (final b in history) b.high.toDouble()],
            [for (final b in history) b.low.toDouble()],
            [for (final b in history) b.close.toDouble()],
            conversionPeriod: c.conversion,
            basePeriod: c.base,
            spanBPeriod: c.spanB,
            displacement: c.displacement,
          );
          // The cloud is drawn only where both spans exist, so the fill
          // between them lines up.
          List<double?> both(List<double?> v) => [
            for (var i = 0; i < v.length; i++)
              k.spanA[i] != null && k.spanB[i] != null ? v[i] : null,
          ];
          band(
            line(
              both(k.spanA),
              CandleInk.spanA,
              width: 0.8,
              extra: c.displacement,
            ),
            line(
              both(k.spanB),
              CandleInk.spanB,
              width: 0.8,
              extra: c.displacement,
            ),
            CandleInk.cloud,
          );
          add(line(k.conversion, CandleInk.tenkan, width: c.width));
          add(line(k.base, CandleInk.kijun, width: c.width));
          add(line(k.lagging, CandleInk.lagging, width: 1));
        case IndicatorKind.volume:
          final avg = sma([
            for (final b in history) b.volume.toDouble(),
          ], c.length);
          volumeAverage = avg.sublist(from, math.min(avg.length, from + count));
          volumeColor = color;
        case IndicatorKind.wma:
          add(
            line(
              wma(_source(history, c.source), c.length),
              color,
              width: c.width,
            ),
          );
        case IndicatorKind.hma:
          add(
            line(
              hma(_source(history, c.source), c.length),
              color,
              width: c.width,
            ),
          );
        case IndicatorKind.keltner ||
            IndicatorKind.donchian ||
            IndicatorKind.psar ||
            IndicatorKind.supertrend ||
            IndicatorKind.roc ||
            IndicatorKind.momentum ||
            IndicatorKind.adx ||
            IndicatorKind.williamsR ||
            IndicatorKind.cci ||
            IndicatorKind.awesome ||
            IndicatorKind.stochRsi ||
            IndicatorKind.obv ||
            IndicatorKind.mfi ||
            IndicatorKind.cmf ||
            IndicatorKind.patterns ||
            IndicatorKind.tpo ||
            IndicatorKind.impulse ||
            IndicatorKind.macd ||
            IndicatorKind.rsi ||
            IndicatorKind.stoch ||
            IndicatorKind.ravi ||
            IndicatorKind.raviTk ||
            IndicatorKind.bbPercent ||
            IndicatorKind.squeeze ||
            IndicatorKind.footprint ||
            IndicatorKind.cvd:
          // Oscillators are drawn by the TradingView chart only.
          break;
      }
    }
    return _IndicatorLines(bars, fills, values, volumeAverage, volumeColor);
  }
}

/// The Ichimoku Impulse matrix under the candles: five rows of blocks on
/// the candles' x positions (Tenkan, Kijun, Chikou, Kumo, TK Mom), lime for up,
/// red for down, blue for neither, with the row names on the right when
/// [showLabels] is on.
class _ImpulsePainter extends CustomPainter {
  _ImpulsePainter({
    required this.rows,
    required this.maxX,
    required this.rightAxis,
    required this.bodyWidth,
    required this.label,
    this.showLabels = false,
  });

  final List<({int? tenkan, int? kijun, int? chikou, int? kumo, int? tk})> rows;
  final double maxX;
  final double rightAxis;
  final double bodyWidth;
  final TextStyle label;
  final bool showLabels;

  static const names = ['Tenkan', 'Kijun', 'Chikou', 'Kumo', 'TK Mom'];

  @override
  void paint(Canvas canvas, Size size) {
    final plotW = size.width - rightAxis;
    final rowH = size.height / names.length;
    final gap = rowH > 6 ? 1.5 : 0.5;
    double x(int i) => (i + 0.5) / (maxX + 0.5) * plotW;
    final paint = Paint();
    for (final (i, r) in rows.indexed) {
      for (final (j, v) in [
        r.tenkan,
        r.kijun,
        r.chikou,
        r.kumo,
        r.tk,
      ].indexed) {
        if (v == null) continue;
        paint.color = v > 0
            ? CandleInk.impulseUp
            : v < 0
            ? CandleInk.impulseDown
            : CandleInk.impulseFlat;
        canvas.drawRect(
          Rect.fromLTWH(
            x(i) - bodyWidth / 2,
            j * rowH + gap / 2,
            math.max(1, bodyWidth),
            rowH - gap,
          ),
          paint,
        );
      }
    }
    if (!showLabels) return;
    for (final (j, name) in names.indexed) {
      final tp = TextPainter(
        text: TextSpan(
          text: name,
          style: label.copyWith(fontSize: math.min(10, rowH * 0.8)),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(plotW + 4, j * rowH + (rowH - tp.height) / 2));
    }
  }

  @override
  bool shouldRepaint(_ImpulsePainter old) =>
      old.rows != rows ||
      old.maxX != maxX ||
      old.bodyWidth != bodyWidth ||
      old.showLabels != showLabels;
}

/// Volume bars under the candles on the same x positions, with their
/// 20-bar average as a line and the largest bar's size on the right.
class _VolumePainter extends CustomPainter {
  _VolumePainter({
    required this.bars,
    required this.average,
    required this.averageColor,
    required this.maxX,
    required this.rightAxis,
    required this.bodyWidth,
    required this.label,
  });

  final List<PriceBar> bars;
  final List<double?> average;
  final Color averageColor;
  final double maxX;
  final double rightAxis;
  final double bodyWidth;
  final TextStyle label;

  @override
  void paint(Canvas canvas, Size size) {
    final plotW = size.width - rightAxis;
    final top = math.max(
      bars.fold<double>(0, (m, b) => math.max(m, b.volume.toDouble())),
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
        ..color = averageColor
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

/// One month's profile and the first and last bar of that month on the
/// candle chart.
class _ProfileSegment {
  const _ProfileSegment(this.profile, this.first, this.last);

  final MarketProfile profile;
  final int first;
  final int last;

  @override
  bool operator ==(Object other) =>
      other is _ProfileSegment &&
      other.profile == profile &&
      other.first == first &&
      other.last == last;

  @override
  int get hashCode => Object.hash(profile, first, last);
}

/// Monthly TPO profiles over the candles, each across its own month as on
/// GoCharting: letter blocks from the month's first candle (green outside
/// the value area, blue inside it, red on the point of control), the value
/// area as a grey band, and VAH, POC and VAL lines across the month. The
/// latest month's prices are labelled at the right edge.
///
/// [letters] picks the layer: band and lines go under the candles, letter
/// blocks and labels over them.
class _ProfileOverlayPainter extends CustomPainter {
  _ProfileOverlayPainter({
    required this.segments,
    required this.maxX,
    required this.minY,
    required this.maxY,
    required this.letters,
    required this.label,
    this.decimals = 2,
    this.opacity = 0.3,
  });

  final List<_ProfileSegment> segments;
  final double maxX;
  final double minY;
  final double maxY;
  final bool letters;
  final TextStyle label;
  final int decimals;

  /// Opacity of the letter blocks (the TPO setting, 0.05 to 1).
  final double opacity;

  /// Share of its month's width the longest row may take.
  static const reach = 0.85;

  @override
  void paint(Canvas canvas, Size size) {
    double y(double price) =>
        size.height - (price - minY) / (maxY - minY) * size.height;
    // Bar i is centred at i on an axis from -0.5 to maxX.
    final slot = size.width / (maxX + 0.5);
    for (final seg in segments) {
      final left = seg.first * slot;
      final right = math.min(size.width, (seg.last + 1) * slot);
      if (letters) {
        _letters(canvas, seg.profile, left, right, y);
      } else {
        _lines(canvas, seg.profile, left, right, y);
      }
    }
    if (letters && segments.isNotEmpty) {
      _labels(canvas, size, segments.last.profile, y);
    }
  }

  static List<(double, Color, String)> _levels(MarketProfile p) => [
    (p.valueAreaHighPrice.toDouble(), CandleInk.vahLine, 'VAH'),
    (p.pocPrice.toDouble(), CandleInk.pocLine, 'POC'),
    (p.valueAreaLowPrice.toDouble(), CandleInk.valLine, 'VAL'),
  ];

  /// The value-area band and the VAH, POC and VAL lines across the month.
  void _lines(
    Canvas canvas,
    MarketProfile p,
    double left,
    double right,
    double Function(double) y,
  ) {
    final rowSize = p.rowSize.toDouble();
    canvas.drawRect(
      Rect.fromLTRB(
        left,
        y(p.valueAreaHighPrice.toDouble() + rowSize / 2),
        right,
        y(p.valueAreaLowPrice.toDouble() - rowSize / 2),
      ),
      Paint()..color = CandleInk.valueArea,
    );
    for (final (price, color, _) in _levels(p)) {
      final at = y(price);
      canvas.drawLine(
        Offset(left, at),
        Offset(right, at),
        Paint()
          ..color = color
          ..strokeWidth = 1,
      );
    }
  }

  /// The latest month's prices at the right, pushed apart where they
  /// would overlap, keeping VAH above POC above VAL.
  void _labels(
    Canvas canvas,
    Size size,
    MarketProfile p,
    double Function(double) y,
  ) {
    final levels = _levels(p);
    final painters = [
      for (final (price, color, name) in levels)
        TextPainter(
          text: TextSpan(
            text: '$name ${price.toStringAsFixed(decimals)}',
            style: label.copyWith(color: color, fontWeight: FontWeight.w600),
          ),
          textDirection: TextDirection.ltr,
        )..layout(),
    ];
    // Bottom edge of each label, starting just above its line.
    final bottoms = [for (final (price, _, _) in levels) y(price)];
    for (var i = 1; i < bottoms.length; i++) {
      final lowest = bottoms[i - 1] + painters[i].height + 2;
      if (bottoms[i] < lowest) bottoms[i] = lowest;
    }
    for (final (i, tp) in painters.indexed) {
      final box = Rect.fromLTWH(
        size.width - tp.width - 8,
        bottoms[i] - tp.height - 2,
        tp.width + 6,
        tp.height + 2,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(box, const Radius.circular(3)),
        Paint()..color = CandleInk.paper.withValues(alpha: 0.9),
      );
      tp.paint(canvas, box.topLeft + const Offset(3, 1));
    }
  }

  void _letters(
    Canvas canvas,
    MarketProfile p,
    double left,
    double right,
    double Function(double) y,
  ) {
    final widest = p.rows.fold<int>(1, (m, r) => math.max(m, r.count));
    final rowSize = p.rowSize.toDouble();
    final rowH = (y(0) - y(rowSize)).abs();
    // Square-ish cells, narrowed when the widest row wouldn't fit its
    // month.
    final cellW = math.min(
      math.max(rowH, 10.0),
      (right - left) * reach / widest,
    );
    final fontSize = math.min(cellW, rowH) * 0.72;
    final fill = Paint();
    final edge = Paint()
      ..color = CandleInk.paper.withValues(alpha: opacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = cellW < 4 ? 0.3 : 0.6;
    for (final (r, row) in p.rows.indexed) {
      final top = y(row.low.toDouble() + rowSize);
      fill.color =
          (r == p.pocIndex
                  ? CandleInk.tpoPoc
                  : r >= p.valueAreaLow && r <= p.valueAreaHigh
                  ? CandleInk.tpoValue
                  : CandleInk.tpoOutside)
              .withValues(alpha: opacity);
      for (final (j, letter) in row.letters.indexed) {
        final cell = Rect.fromLTWH(left + j * cellW, top, cellW, rowH);
        canvas
          ..drawRect(cell, fill)
          ..drawRect(cell, edge);
        if (fontSize < 6) continue;
        final tp = TextPainter(
          text: TextSpan(
            text: letter,
            style: label.copyWith(
              color: CandleInk.paper.withValues(alpha: opacity),
              fontSize: fontSize,
              height: 1,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, cell.center - Offset(tp.width / 2, tp.height / 2));
      }
    }
  }

  @override
  bool shouldRepaint(_ProfileOverlayPainter old) =>
      !_sameSegments(old.segments, segments) ||
      old.maxX != maxX ||
      old.minY != minY ||
      old.maxY != maxY ||
      old.letters != letters;

  static bool _sameSegments(List<_ProfileSegment> a, List<_ProfileSegment> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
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
          // Not animated: that would lay out every letter for each frame.
          duration: Duration.zero,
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
