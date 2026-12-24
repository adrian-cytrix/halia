import '../../domain/models/price_bar.dart';
import '../../domain/stocks/chart_indicator.dart';
import '../../domain/stocks/chart_market.dart';
import '../../domain/stocks/indicators.dart';
import '../../domain/stocks/order_flow.dart';
import '../../domain/stocks/weekly_bars.dart';
import 'chart_payload.dart';

/// The values shown beside the chart's legend, as on TradingView: the
/// open, high, low and close of the bar under the crosshair (the latest
/// bar when the pointer is off the chart) and each overlay indicator's
/// values at that bar. Oscillators show theirs in their own pane.
///
/// Display only: doubles from the same maths as the chart, never money.
class ChartReadout {
  ChartReadout._(this.history, this._indexOf, this._values);

  /// Computes every overlay indicator in [indicators] over [history] (the
  /// chart's bars of [size], oldest first; see [ChartPayload.time]).
  factory ChartReadout.build(
    List<PriceBar> history,
    List<IndicatorConfig> indicators, {
    BarSize size = BarSize.day,
    Duration utcOffset = Duration.zero,
    ChartMarket market = ChartMarket.pse,
    Map<BarSize, List<PriceBar>> lower = const {},
  }) {
    final indexOf = {
      for (final (i, b) in history.indexed)
        ChartPayload.time(b.day, size, utcOffset): i,
    };
    final highs = [for (final b in history) b.high.toDouble()];
    final lows = [for (final b in history) b.low.toDouble()];
    final closes = [for (final b in history) b.close.toDouble()];
    final values = <int, List<List<double?>>>{};
    for (final c in indicators) {
      values[c.id] = switch (c.kind) {
        IndicatorKind.sma => [
          sma(ChartPayload.source(history, c.source), c.length),
        ],
        IndicatorKind.ema => [
          ema(ChartPayload.source(history, c.source), c.length),
        ],
        IndicatorKind.bb => () {
          final b = bollinger(
            ChartPayload.source(history, c.source),
            n: c.length,
            width: c.stdDev,
          );
          return [b.middle, b.upper, b.lower];
        }(),
        IndicatorKind.ichimoku => () {
          final k = ichimoku(
            highs,
            lows,
            closes,
            conversionPeriod: c.conversion,
            basePeriod: c.base,
            spanBPeriod: c.spanB,
            displacement: c.displacement,
          );
          return [k.conversion, k.base, k.spanA, k.spanB, k.lagging];
        }(),
        IndicatorKind.volume => [
          [for (final b in history) b.volume.toDouble()],
          sma([for (final b in history) b.volume.toDouble()], c.length),
        ],
        IndicatorKind.wma => [
          wma(ChartPayload.source(history, c.source), c.length),
        ],
        IndicatorKind.hma => [
          hma(ChartPayload.source(history, c.source), c.length),
        ],
        IndicatorKind.keltner => () {
          final k = keltner(highs, lows, closes, n: c.length, width: c.kcWidth);
          return [k.middle, k.upper, k.lower];
        }(),
        IndicatorKind.donchian => () {
          final d = donchian(highs, lows, n: c.length);
          return [d.middle, d.upper, d.lower];
        }(),
        IndicatorKind.psar => [
          parabolicSar(highs, lows, step: c.step, maxStep: c.maxStep).value,
        ],
        IndicatorKind.supertrend => [
          superTrend(highs, lows, closes, n: c.length, factor: c.kcWidth).value,
        ],
        // Each candle's delta, then its volume.
        IndicatorKind.footprint when size != BarSize.line => () {
          final parts = ChartPayload.flowOf(c, history, size, lower, market);
          return [
            [
              for (final p in parts ?? const <List<SidedBar>?>[])
                p == null ? null : deltaOf(p),
            ],
            [
              for (final p in parts ?? const <List<SidedBar>?>[])
                p?.fold<double>(0, (sum, s) => sum + s.bar.volume),
            ],
          ];
        }(),
        _ => const <List<double?>>[],
      };
    }
    return ChartReadout._(history, indexOf, values);
  }

  /// The same values with the last bar's prices as they are now, and any
  /// bars after it.
  ChartReadout withTail(List<PriceBar> tail) => history.isEmpty || tail.isEmpty
      ? this
      : ChartReadout._(mergeBars(history, tail), _indexOf, _values);

  final List<PriceBar> history;
  final Map<String, int> _indexOf;
  final Map<int, List<List<double?>>> _values;

  /// The bar at [time] (a [ChartPayload.time] from the chart), or the latest bar
  /// when [time] is null or not a bar; null with no bars.
  int? indexAt(String? time) {
    if (history.isEmpty) return null;
    return _indexOf[time] ?? history.length - 1;
  }

  /// The indicator's values at bar [index], in its legend's order (e.g.
  /// BB middle, upper, lower); empty for indicators with none here.
  List<double?> valuesOf(int id, int index) => [
    for (final series in _values[id] ?? const <List<double?>>[])
      // A bar newer than the studies shows their latest values.
      index < series.length ? series[index] : series.lastOrNull,
  ];
}
