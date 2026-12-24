import 'dart:math' as math;

import '../models/price_bar.dart';
import 'chart_indicator.dart';
import 'chart_market.dart';
import 'weekly_bars.dart';

/// Buying and selling inside each candle, estimated from shorter candles.
///
/// Neither market says who started a trade in its candles, so, as
/// TradingView does, a whole shorter candle counts as buying when it closed
/// up and as selling when it closed down. Display-only doubles: volumes and
/// chart geometry, never money.

/// The one timeframe in each market whose charts show order flow (the
/// owner's choice): its candles hold enough shorter ones to read, and those
/// go back far enough.
BarSize flowSizeOf(ChartMarket market) => switch (market) {
  ChartMarket.crypto => BarSize.hour,
  ChartMarket.pse => BarSize.week,
};

/// The shorter candles a coin's order flow can be read from. Stocks have
/// daily ones only.
const lowerTimeframes = [
  BarSize.minute,
  BarSize.threeMinutes,
  BarSize.fiveMinutes,
  BarSize.fifteenMinutes,
  BarSize.thirtyMinutes,
];

/// The shorter candles order flow is read from on a [chart] timeframe: for a
/// coin [choice], or 5-minute ones. Null where the [market] doesn't show it.
BarSize? lowerSizeFor(BarSize chart, ChartMarket market, [BarSize? choice]) {
  if (chart != flowSizeOf(market)) return null;
  return switch (market) {
    ChartMarket.crypto =>
      lowerTimeframes.contains(choice) ? choice : BarSize.fiveMinutes,
    ChartMarket.pse => BarSize.day,
  };
}

/// The shorter candles [indicators] need on a [chart] timeframe.
Set<BarSize> lowerSizesFor(
  Iterable<IndicatorConfig> indicators,
  BarSize chart,
  ChartMarket market,
) => {
  for (final c in indicators)
    if (c.kind.usesLower) ?lowerSizeFor(chart, market, c.lower),
};

/// One shorter candle and the side it counts for.
typedef SidedBar = ({PriceBar bar, bool buy});

/// The shorter candles inside each bar of [history] (bars of [size], oldest
/// first), from [lowerBars] of size [lower]. Null for a bar they don't
/// cover from its start.
///
/// A candle that closed where it opened goes by its close against the one
/// before it, and when that is the same too, counts as that one did.
List<List<SidedBar>?> partsOf(
  List<PriceBar> history,
  BarSize size,
  List<PriceBar> lowerBars,
  BarSize lower,
) {
  DateTime periodOf(DateTime d) => size.intraday
      ? size.openOf(d)
      : size.startOf(DateTime(d.year, d.month, d.day));
  final groups = <DateTime, List<SidedBar>>{};
  var buy = true;
  PriceBar? before;
  for (final b in lowerBars) {
    if (b.close != b.open) {
      buy = b.close > b.open;
    } else if (before != null && b.close != before.close) {
      buy = b.close > before.close;
    }
    before = b;
    (groups[periodOf(b.day)] ??= []).add((bar: b, buy: buy));
  }
  // The oldest group can start in the middle of its bar. Daily candles are
  // the whole history, so theirs can't.
  if (lower.intraday && lowerBars.isNotEmpty) {
    final first = lowerBars.first.day;
    final opens = periodOf(first);
    final whole = size.intraday
        ? first == opens
        : first == DateTime.utc(opens.year, opens.month, opens.day);
    if (!whole) groups.remove(opens);
  }
  return [for (final b in history) groups[periodOf(b.day)]];
}

/// Buying less selling in [parts].
double deltaOf(List<SidedBar> parts) =>
    parts.fold(0, (sum, p) => p.buy ? sum + p.bar.volume : sum - p.bar.volume);

/// Each bar's delta added to the ones before it, from the first bar with
/// [parts]; null before that. Starts from zero again on every [reset].
List<double?> cumulativeDelta(
  List<PriceBar> history,
  List<List<SidedBar>?> parts,
  DeltaReset reset,
) {
  final out = <double?>[];
  double? sum;
  DateTime? period;
  for (final (i, b) in history.indexed) {
    // Days as the market cuts them.
    final day = DateTime(b.day.year, b.day.month, b.day.day);
    final now = switch (reset) {
      DeltaReset.never => null,
      DeltaReset.day => day,
      DeltaReset.week => BarSize.week.startOf(day),
      DeltaReset.month => BarSize.month.startOf(day),
    };
    if (now != period) {
      period = now;
      if (sum != null) sum = 0;
    }
    // A bar with nothing traded inside keeps the sum.
    if (parts[i] case final p?) sum = (sum ?? 0) + deltaOf(p);
    out.add(sum);
  }
  return out;
}

/// One bar's volume by price: row `i` covers the prices from
/// `(first + i) * rowSize`, up to the next row.
class FootprintBar {
  FootprintBar(this.first, this.sells, this.buys, {double imbalance = 0})
    : poc = _widest(sells, buys),
      buyImbalances = [
        // Buyers lift the price a row above where sellers hit it, so the
        // two are compared diagonally.
        for (var i = 1; i < buys.length; i++)
          if (_beats(buys[i], sells[i - 1], imbalance)) i,
      ],
      sellImbalances = [
        for (var i = 0; i < sells.length - 1; i++)
          if (_beats(sells[i], buys[i + 1], imbalance)) i,
      ];

  final int first;

  /// Volume of each row, lowest price first.
  final List<double> sells;
  final List<double> buys;

  /// The row with the most volume.
  final int poc;

  /// Rows where one side was the given number of times the other.
  final List<int> buyImbalances;
  final List<int> sellImbalances;

  double get delta => _sum(buys) - _sum(sells);
  double get volume => _sum(buys) + _sum(sells);

  static double _sum(List<double> v) => v.fold(0, (a, b) => a + b);

  static bool _beats(double a, double b, double times) =>
      times > 0 && a > 0 && a >= b * times;

  static int _widest(List<double> sells, List<double> buys) {
    var at = 0;
    for (var i = 1; i < sells.length; i++) {
      if (sells[i] + buys[i] > sells[at] + buys[at]) at = i;
    }
    return at;
  }
}

/// Every bar's volume by price.
class Footprint {
  const Footprint._(this.rowSize, this.bars);

  /// Spreads each shorter candle's volume evenly over the prices it
  /// traded at. [ticksPerRow] of the [market]'s ticks make a row; 0 picks a
  /// round size that cuts a usual bar into 5 to 10. A side [imbalance]
  /// times the other is marked; 0 marks none. Only the latest [maxBars]
  /// bars get one.
  factory Footprint.build(
    List<PriceBar> history,
    List<List<SidedBar>?> parts,
    ChartMarket market, {
    int ticksPerRow = 0,
    double imbalance = 3,
    int maxBars = 400,
  }) {
    final from = math.max(0, history.length - maxBars);
    final covered = [
      for (var i = from; i < history.length; i++)
        if (parts[i] != null) i,
    ];
    if (covered.isEmpty) {
      return Footprint._(1, List.filled(history.length, null));
    }
    final ranges = [
      for (final i in covered)
        parts[i]!.map((p) => p.bar.high.toDouble()).reduce(math.max) -
            parts[i]!.map((p) => p.bar.low.toDouble()).reduce(math.min),
    ]..sort();
    final last = history.last.close;
    final finest = market == ChartMarket.pse
        ? market.tickSize(last).toDouble()
        : math.pow(10, -market.maxDecimals).toDouble();
    var row = ticksPerRow > 0
        ? market.tickSize(last).toDouble() * ticksPerRow
        : math.max(finest, _roundUp(ranges[ranges.length ~/ 2] / 10));
    // A bar of thousands of rows would only slow the chart down.
    while (ranges.last / row > _maxRows) {
      row *= 2;
    }
    final bars = List<FootprintBar?>.filled(history.length, null);
    for (final i in covered) {
      bars[i] = _bar(parts[i]!, row, imbalance);
    }
    return Footprint._(row, bars);
  }

  static const _maxRows = 200;

  final double rowSize;

  /// One for each bar of the history; null where there are no shorter
  /// candles.
  final List<FootprintBar?> bars;

  /// [v] rounded up to 1, 2 or 5 times a power of ten.
  static double _roundUp(double v) {
    if (v <= 0) return 0;
    final power = math.pow(10, (math.log(v) / math.ln10).floor()).toDouble();
    for (final step in const [1, 2, 5]) {
      if (v <= step * power * (1 + 1e-9)) return step * power;
    }
    return 10 * power;
  }

  static FootprintBar _bar(List<SidedBar> parts, double row, double imbalance) {
    // A price on the edge of two rows is in the upper one, whatever the
    // rounding of its double.
    int rowOf(double price) => (price / row + 1e-6).floor();
    var first = rowOf(parts.first.bar.low.toDouble());
    var last = first;
    for (final p in parts) {
      final low = rowOf(p.bar.low.toDouble());
      first = math.min(first, low);
      last = math.max(last, _top(p.bar.high.toDouble(), low, row));
    }
    final sells = List.filled(last - first + 1, 0.0);
    final buys = List.filled(last - first + 1, 0.0);
    for (final (:bar, :buy) in parts) {
      if (bar.volume <= 0) continue;
      final side = buy ? buys : sells;
      final low = bar.low.toDouble();
      final high = bar.high.toDouble();
      final from = rowOf(low);
      final to = _top(high, from, row);
      if (from == to) {
        side[from - first] += bar.volume;
        continue;
      }
      for (var r = from; r <= to; r++) {
        final inside = math.min(high, (r + 1) * row) - math.max(low, r * row);
        side[r - first] += bar.volume * math.max(0, inside) / (high - low);
      }
    }
    return FootprintBar(first, sells, buys, imbalance: imbalance);
  }

  /// The highest row a candle up to [high] reaches: one that only touches a
  /// row's bottom edge isn't in it. Never under [low], its lowest row.
  static int _top(double high, int low, double row) =>
      math.max(low, (high / row - 1e-6).floor());
}
