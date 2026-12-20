/// Chart indicators over a price series. Display only: the values are
/// `double` chart geometry, never money, and are never summed into
/// amounts or stored. Each result lines up with its input, index for index,
/// and is null where there isn't enough history yet.
library;

import 'dart:math' as math;

/// Simple moving average of the last [n] values.
List<double?> sma(List<double> values, int n) {
  final out = List<double?>.filled(values.length, null);
  var sum = 0.0;
  for (var i = 0; i < values.length; i++) {
    sum += values[i];
    if (i >= n) sum -= values[i - n];
    if (i >= n - 1) out[i] = sum / n;
  }
  return out;
}

/// Exponential moving average over [n] values, seeded with the first
/// [n]-value simple average.
List<double?> ema(List<double> values, int n) {
  final out = List<double?>.filled(values.length, null);
  if (values.length < n) return out;
  final k = 2 / (n + 1);
  var prev = values.take(n).fold<double>(0, (s, v) => s + v) / n;
  out[n - 1] = prev;
  for (var i = n; i < values.length; i++) {
    prev = values[i] * k + prev * (1 - k);
    out[i] = prev;
  }
  return out;
}

/// Bollinger bands: the [n]-value SMA and [width] population standard
/// deviations either side of it.
({List<double?> middle, List<double?> upper, List<double?> lower}) bollinger(
  List<double> values, {
  int n = 20,
  double width = 2,
}) {
  final middle = sma(values, n);
  final upper = List<double?>.filled(values.length, null);
  final lower = List<double?>.filled(values.length, null);
  for (var i = n - 1; i < values.length; i++) {
    final m = middle[i]!;
    var sq = 0.0;
    for (var j = i - n + 1; j <= i; j++) {
      sq += (values[j] - m) * (values[j] - m);
    }
    final sd = math.sqrt(sq / n);
    upper[i] = m + width * sd;
    lower[i] = m - width * sd;
  }
  return (middle: middle, upper: upper, lower: lower);
}

/// Ichimoku Kinko Hyo with the usual 9/26/52 periods.
///
/// The lists are [displacement] longer than the input: the two cloud spans
/// are plotted [displacement] bars ahead, so their last values sit past the
/// latest bar. The lagging span is the close plotted [displacement] bars
/// back.
({
  List<double?> conversion,
  List<double?> base,
  List<double?> spanA,
  List<double?> spanB,
  List<double?> lagging,
})
ichimoku(
  List<double> highs,
  List<double> lows,
  List<double> closes, {
  int conversionPeriod = 9,
  int basePeriod = 26,
  int spanBPeriod = 52,
  int displacement = 26,
}) {
  final len = closes.length;
  double? mid(int i, int n) {
    if (i < n - 1) return null;
    var hi = highs[i];
    var lo = lows[i];
    for (var j = i - n + 1; j <= i; j++) {
      hi = math.max(hi, highs[j]);
      lo = math.min(lo, lows[j]);
    }
    return (hi + lo) / 2;
  }

  final total = len + displacement;
  final conversion = List<double?>.filled(total, null);
  final base = List<double?>.filled(total, null);
  final spanA = List<double?>.filled(total, null);
  final spanB = List<double?>.filled(total, null);
  final lagging = List<double?>.filled(total, null);
  for (var i = 0; i < len; i++) {
    final c = mid(i, conversionPeriod);
    final b = mid(i, basePeriod);
    conversion[i] = c;
    base[i] = b;
    if (c != null && b != null) spanA[i + displacement] = (c + b) / 2;
    spanB[i + displacement] = mid(i, spanBPeriod);
    if (i - displacement >= 0) lagging[i - displacement] = closes[i];
  }
  return (
    conversion: conversion,
    base: base,
    spanA: spanA,
    spanB: spanB,
    lagging: lagging,
  );
}

/// The five rows of the "Ichimoku Impulse" block matrix, for each bar: 1 is
/// up (lime), 0 neutral (blue), -1 down (red), null where there isn't
/// enough history yet. From the Pine Script indicator, with the faster
/// Tenkan slope on top in place of the TK spread:
///
/// 1. Tenkan: the Tenkan-sen against the bar before.
/// 2. Kijun: the Kijun-sen against the bar before.
/// 3. Chikou: the close above the high, or below the low, of
///    [displacement] - 1 bars back.
/// 4. Kumo: the close above the cloud now over the bar (the spans from
///    [displacement] - 1 bars back) with Span A over Span B ahead, or
///    below it with Span A under Span B.
/// 5. TK Mom: the size of the gap between Tenkan and Kijun against the bar
///    before: up when it widens, down when it narrows, whichever side the
///    Tenkan is on (acceleration).
List<({int? tenkan, int? kijun, int? chikou, int? kumo, int? tk})>
ichimokuImpulse(
  List<double> highs,
  List<double> lows,
  List<double> closes, {
  int conversionPeriod = 9,
  int basePeriod = 26,
  int spanBPeriod = 52,
  int displacement = 26,
}) {
  final len = closes.length;
  double? mid(int i, int n) {
    if (i < n - 1) return null;
    var hi = highs[i];
    var lo = lows[i];
    for (var j = i - n + 1; j <= i; j++) {
      hi = math.max(hi, highs[j]);
      lo = math.min(lo, lows[j]);
    }
    return (hi + lo) / 2;
  }

  int sign(double a, double b) => a > b ? 1 : (a < b ? -1 : 0);
  final tenkan = [for (var i = 0; i < len; i++) mid(i, conversionPeriod)];
  final kijun = [for (var i = 0; i < len; i++) mid(i, basePeriod)];
  final spanA = [
    for (var i = 0; i < len; i++)
      tenkan[i] != null && kijun[i] != null
          ? (tenkan[i]! + kijun[i]!) / 2
          : null,
  ];
  final spanB = [for (var i = 0; i < len; i++) mid(i, spanBPeriod)];
  int? slope(List<double?> v, int i) =>
      i > 0 && v[i] != null && v[i - 1] != null ? sign(v[i]!, v[i - 1]!) : null;
  double? spread(int i) => i >= 0 && tenkan[i] != null && kijun[i] != null
      ? tenkan[i]! - kijun[i]!
      : null;
  final back = displacement - 1;
  return [
    for (var i = 0; i < len; i++)
      (
        tenkan: slope(tenkan, i),
        kijun: slope(kijun, i),
        chikou: i - back >= 0
            ? (closes[i] > highs[i - back]
                  ? 1
                  : closes[i] < lows[i - back]
                  ? -1
                  : 0)
            : null,
        kumo: switch ((
          i - back >= 0 ? spanA[i - back] : null,
          i - back >= 0 ? spanB[i - back] : null,
          spanA[i],
          spanB[i],
        )) {
          (final a?, final b?, final na?, final nb?) =>
            closes[i] > math.max(a, b) && na > nb
                ? 1
                : closes[i] < math.min(a, b) && na < nb
                ? -1
                : 0,
          _ => null,
        },
        tk: spread(i) != null && spread(i - 1) != null
            ? sign(spread(i)!.abs(), spread(i - 1)!.abs())
            : null,
      ),
  ];
}

/// [f] over the part of [v] after its leading nulls, lined up with [v].
/// [sma] of a series that starts with gaps (an RSI's first bars), from
/// its first value on.
List<double?> smaOfDefined(List<double?> v, int n) =>
    _overDefined(v, (x) => sma(x, n));

List<double?> _overDefined(
  List<double?> v,
  List<double?> Function(List<double>) f,
) {
  final first = v.indexWhere((x) => x != null);
  final out = List<double?>.filled(v.length, null);
  if (first < 0) return out;
  final tail = f([for (final x in v.skip(first)) x ?? 0]);
  for (var i = 0; i < tail.length; i++) {
    out[first + i] = tail[i];
  }
  return out;
}

/// MACD: the [fast] EMA less the [slow] EMA, its [signal]-bar EMA, and the
/// histogram (MACD less signal).
({List<double?> macd, List<double?> signal, List<double?> histogram}) macd(
  List<double> values, {
  int fast = 12,
  int slow = 26,
  int signal = 9,
}) {
  final f = ema(values, fast);
  final s = ema(values, slow);
  final line = [
    for (var i = 0; i < values.length; i++)
      f[i] != null && s[i] != null ? f[i]! - s[i]! : null,
  ];
  final sig = _overDefined(line, (v) => ema(v, signal));
  return (
    macd: line,
    signal: sig,
    histogram: [
      for (var i = 0; i < values.length; i++)
        line[i] != null && sig[i] != null ? line[i]! - sig[i]! : null,
    ],
  );
}

/// RSI over [n] bars with Wilder's smoothing, 0 to 100.
List<double?> rsi(List<double> values, int n) {
  final out = List<double?>.filled(values.length, null);
  if (values.length <= n) return out;
  var gain = 0.0;
  var loss = 0.0;
  for (var i = 1; i <= n; i++) {
    final d = values[i] - values[i - 1];
    if (d > 0) {
      gain += d;
    } else {
      loss -= d;
    }
  }
  gain /= n;
  loss /= n;
  double value() =>
      loss == 0 ? (gain == 0 ? 50 : 100) : 100 - 100 / (1 + gain / loss);
  out[n] = value();
  for (var i = n + 1; i < values.length; i++) {
    final d = values[i] - values[i - 1];
    gain = (gain * (n - 1) + math.max(d, 0)) / n;
    loss = (loss * (n - 1) + math.max(-d, 0)) / n;
    out[i] = value();
  }
  return out;
}

/// Slow stochastic: %K is where the close sits in the [n]-bar high-low
/// range (0 to 100), smoothed by a [smooth]-bar SMA; %D is a [signal]-bar
/// SMA of %K.
({List<double?> k, List<double?> d}) stochastic(
  List<double> highs,
  List<double> lows,
  List<double> closes, {
  int n = 14,
  int smooth = 3,
  int signal = 3,
}) {
  final raw = List<double?>.filled(closes.length, null);
  for (var i = n - 1; i < closes.length; i++) {
    var hi = highs[i];
    var lo = lows[i];
    for (var j = i - n + 1; j <= i; j++) {
      hi = math.max(hi, highs[j]);
      lo = math.min(lo, lows[j]);
    }
    raw[i] = hi == lo ? 50 : 100 * (closes[i] - lo) / (hi - lo);
  }
  final k = _overDefined(raw, (v) => sma(v, smooth));
  return (k: k, d: _overDefined(k, (v) => sma(v, signal)));
}

/// RAVI (Range Action Verification Index): how far apart a [fast] and a
/// [slow] SMA are, in percent of the slow one. Above about 3 the stock is
/// trending; below it, ranging.
List<double?> ravi(List<double> values, {int fast = 7, int slow = 65}) {
  assert(fast > 0 && slow > 0 && fast < slow);
  final f = sma(values, fast);
  final s = sma(values, slow);
  return [
    for (var i = 0; i < values.length; i++)
      f[i] != null && s[i] != null && s[i] != 0
          ? 100 * (f[i]! - s[i]!).abs() / s[i]!.abs()
          : null,
  ];
}

/// Whether RAVI's fast SMA is at or above its slow one (null before both
/// are known): the side its columns are coloured for.
List<bool?> raviUp(List<double> values, {int fast = 7, int slow = 65}) {
  final f = sma(values, fast);
  final s = sma(values, slow);
  return [
    for (var i = 0; i < values.length; i++)
      f[i] != null && s[i] != null ? f[i]! >= s[i]! : null,
  ];
}

/// RAVI on the Ichimoku lines: how far Tenkan-sen (the midpoint of the
/// [tenkan]-bar range) is above Kijun-sen (of the [kijun]-bar range), in
/// percent of Kijun: `100 * (Tenkan - Kijun) / |Kijun|`. Signed (no abs on
/// top), so it is below zero while Tenkan is under Kijun. Faster than the
/// moving-average RAVI.
List<double?> raviTenkanKijun(
  List<double> highs,
  List<double> lows, {
  int tenkan = 9,
  int kijun = 26,
}) {
  assert(tenkan > 0 && kijun > 0 && tenkan < kijun);
  assert(highs.length == lows.length);
  double? mid(int i, int n) {
    if (i < n - 1) return null;
    var hi = highs[i];
    var lo = lows[i];
    for (var j = i - n + 1; j <= i; j++) {
      hi = math.max(hi, highs[j]);
      lo = math.min(lo, lows[j]);
    }
    return (hi + lo) / 2;
  }

  double? at(int i) {
    final t = mid(i, tenkan);
    final k = mid(i, kijun);
    if (t == null || k == null || k == 0) return null;
    return 100 * (t - k) / k.abs();
  }

  return [for (var i = 0; i < highs.length; i++) at(i)];
}

/// Bollinger %B: where the value sits between the bands, 0 at the lower
/// band and 1 at the upper one.
List<double?> bollingerPercentB(
  List<double> values, {
  int n = 20,
  double width = 2,
}) {
  final b = bollinger(values, n: n, width: width);
  return [
    for (var i = 0; i < values.length; i++)
      if (b.upper[i] case final u?)
        u == b.lower[i]! ? 0.5 : (values[i] - b.lower[i]!) / (u - b.lower[i]!)
      else
        null,
  ];
}

/// Whether the Bollinger bands sit inside the Keltner channel.
enum SqueezeState {
  /// Bands inside the channel: volatility is compressed.
  on,

  /// Bands outside the channel: the squeeze has fired.
  off,

  /// Neither.
  none,
}

/// The squeeze momentum indicator (LazyBear's, after John Carter's TTM
/// Squeeze): Bollinger bands ([n], [bbWidth]) against a Keltner channel
/// ([n] SMA ± [kcWidth] × the [n]-bar average true range by SMA), and the
/// momentum: the end point of an [n]-bar linear regression of the close
/// less the average of the [n]-bar mid range and the [n]-bar SMA.
({List<double?> momentum, List<SqueezeState?> state}) squeeze(
  List<double> highs,
  List<double> lows,
  List<double> closes, {
  int n = 20,
  double bbWidth = 2,
  double kcWidth = 1.5,
}) {
  final len = closes.length;
  final bb = bollinger(closes, n: n, width: bbWidth);
  final mean = sma(closes, n);
  final tr = [
    for (var i = 0; i < len; i++)
      i == 0
          ? highs[i] - lows[i]
          : math.max(
              highs[i] - lows[i],
              math.max(
                (highs[i] - closes[i - 1]).abs(),
                (lows[i] - closes[i - 1]).abs(),
              ),
            ),
  ];
  final atr = sma(tr, n);
  final state = <SqueezeState?>[
    for (var i = 0; i < len; i++)
      if (bb.upper[i] case final bu?)
        switch ((
          bb.lower[i]! > mean[i]! - atr[i]! * kcWidth,
          bu < mean[i]! + atr[i]! * kcWidth,
        )) {
          (true, true) => SqueezeState.on,
          (false, false) => SqueezeState.off,
          _ => SqueezeState.none,
        }
      else
        null,
  ];
  final delta = List<double?>.filled(len, null);
  for (var i = n - 1; i < len; i++) {
    var hi = highs[i];
    var lo = lows[i];
    for (var j = i - n + 1; j <= i; j++) {
      hi = math.max(hi, highs[j]);
      lo = math.min(lo, lows[j]);
    }
    delta[i] = closes[i] - ((hi + lo) / 2 + mean[i]!) / 2;
  }
  final momentum = List<double?>.filled(len, null);
  final sx = n * (n - 1) / 2;
  final sxx = (n - 1) * n * (2 * n - 1) / 6;
  for (var i = 2 * n - 2; i < len; i++) {
    var sy = 0.0;
    var sxy = 0.0;
    for (var x = 0; x < n; x++) {
      final y = delta[i - n + 1 + x]!;
      sy += y;
      sxy += x * y;
    }
    final den = n * sxx - sx * sx;
    final slope = den == 0 ? 0.0 : (n * sxy - sx * sy) / den;
    momentum[i] = (sy - slope * sx) / n + slope * (n - 1);
  }
  return (momentum: momentum, state: state);
}

/// Squeeze Pro's dot levels (John Carter's Squeeze Pro, after Makit0's
/// script): how tightly the Bollinger bands sit inside Keltner channels of
/// 1, 1.5 and 2 average ranges.
enum SqueezeLevel {
  /// Inside the 1× channel: the most compressed.
  narrow,

  /// Inside the 1.5× channel: the original squeeze.
  normal,

  /// Inside the 2× channel only: the least compressed.
  wide,

  /// Outside the 2× channel: the squeeze has fired.
  fired,

  /// Partly inside and partly outside the 2× channel.
  none,
}

/// Squeeze Pro levels for each bar (null until [n] bars are known): the
/// [bbWidth] Bollinger bands of the close against Keltner channels around
/// the same [n]-bar SMA, `SMA(true range, n)` times 1, 1.5 and 2. A band
/// on a channel line counts as inside, as in the script.
List<SqueezeLevel?> squeezePro(
  List<double> highs,
  List<double> lows,
  List<double> closes, {
  int n = 20,
  double bbWidth = 2,
}) {
  final len = closes.length;
  final bb = bollinger(closes, n: n, width: bbWidth);
  final mean = sma(closes, n);
  final tr = [
    for (var i = 0; i < len; i++)
      i == 0
          ? highs[i] - lows[i]
          : math.max(
              highs[i] - lows[i],
              math.max(
                (highs[i] - closes[i - 1]).abs(),
                (lows[i] - closes[i - 1]).abs(),
              ),
            ),
  ];
  final range = sma(tr, n);
  SqueezeLevel? at(int i) {
    final up = bb.upper[i];
    final lo = bb.lower[i];
    final m = mean[i];
    final r = range[i];
    if (up == null || lo == null || m == null || r == null) return null;
    bool inside(double k) => lo >= m - r * k && up <= m + r * k;
    if (inside(1)) return SqueezeLevel.narrow;
    if (inside(1.5)) return SqueezeLevel.normal;
    if (inside(2)) return SqueezeLevel.wide;
    if (lo < m - r * 2 && up > m + r * 2) return SqueezeLevel.fired;
    return SqueezeLevel.none;
  }

  return [for (var i = 0; i < len; i++) at(i)];
}

// ---- More studies ------------------------------------------------------

/// Highest of [v] over the [n] values ending at [i].
double _highest(List<double> v, int i, int n) {
  var m = v[i];
  for (var j = i - n + 1; j <= i; j++) {
    m = math.max(m, v[j]);
  }
  return m;
}

/// Lowest of [v] over the [n] values ending at [i].
double _lowest(List<double> v, int i, int n) {
  var m = v[i];
  for (var j = i - n + 1; j <= i; j++) {
    m = math.min(m, v[j]);
  }
  return m;
}

/// Wilder's smoothing (RMA) over [n] values, seeded with their average.
List<double?> rma(List<double> values, int n) {
  final out = List<double?>.filled(values.length, null);
  if (values.length < n) return out;
  var prev = values.take(n).fold<double>(0, (s, v) => s + v) / n;
  out[n - 1] = prev;
  for (var i = n; i < values.length; i++) {
    prev = (prev * (n - 1) + values[i]) / n;
    out[i] = prev;
  }
  return out;
}

/// Weighted moving average: the latest value weighs [n], the oldest 1.
List<double?> wma(List<double> values, int n) {
  final out = List<double?>.filled(values.length, null);
  final weights = n * (n + 1) / 2;
  for (var i = n - 1; i < values.length; i++) {
    var sum = 0.0;
    for (var k = 0; k < n; k++) {
      sum += values[i - k] * (n - k);
    }
    out[i] = sum / weights;
  }
  return out;
}

/// Hull moving average: a WMA over √[n] bars of 2 × WMA([n] / 2) less
/// WMA([n]), quicker to turn than an SMA of the same length.
List<double?> hma(List<double> values, int n) {
  final half = wma(values, math.max(1, n ~/ 2));
  final full = wma(values, n);
  final diff = [
    for (var i = 0; i < values.length; i++)
      half[i] != null && full[i] != null ? 2 * half[i]! - full[i]! : null,
  ];
  return _overDefined(diff, (v) => wma(v, math.max(1, math.sqrt(n).round())));
}

/// True range of each bar.
List<double> trueRange(List<double> h, List<double> l, List<double> c) => [
  for (var i = 0; i < c.length; i++)
    i == 0
        ? h[i] - l[i]
        : math.max(
            h[i] - l[i],
            math.max((h[i] - c[i - 1]).abs(), (l[i] - c[i - 1]).abs()),
          ),
];

/// Average true range over [n] bars (Wilder's smoothing).
List<double?> atr(List<double> h, List<double> l, List<double> c, int n) =>
    rma(trueRange(h, l, c), n);

/// Keltner channel: an [n]-bar EMA of the close, [width] × the [n]-bar ATR
/// either side.
({List<double?> middle, List<double?> upper, List<double?> lower}) keltner(
  List<double> h,
  List<double> l,
  List<double> c, {
  int n = 20,
  double width = 2,
}) {
  final mid = ema(c, n);
  final range = atr(h, l, c, n);
  return (
    middle: mid,
    upper: [
      for (var i = 0; i < c.length; i++)
        mid[i] != null && range[i] != null ? mid[i]! + width * range[i]! : null,
    ],
    lower: [
      for (var i = 0; i < c.length; i++)
        mid[i] != null && range[i] != null ? mid[i]! - width * range[i]! : null,
    ],
  );
}

/// Donchian channel: the [n]-bar highest high and lowest low, and their
/// middle.
({List<double?> middle, List<double?> upper, List<double?> lower}) donchian(
  List<double> h,
  List<double> l, {
  int n = 20,
}) {
  final upper = List<double?>.filled(h.length, null);
  final lower = List<double?>.filled(h.length, null);
  final middle = List<double?>.filled(h.length, null);
  for (var i = n - 1; i < h.length; i++) {
    upper[i] = _highest(h, i, n);
    lower[i] = _lowest(l, i, n);
    middle[i] = (upper[i]! + lower[i]!) / 2;
  }
  return (middle: middle, upper: upper, lower: lower);
}

/// Parabolic SAR (Wilder): the stop under a rise or over a fall, its
/// acceleration growing by [step] at each new extreme up to [maxStep].
/// `up` is true while the stop is under the price.
({List<double?> value, List<bool?> up}) parabolicSar(
  List<double> h,
  List<double> l, {
  double step = 0.02,
  double maxStep = 0.2,
}) {
  final len = h.length;
  final value = List<double?>.filled(len, null);
  final up = List<bool?>.filled(len, null);
  if (len < 2) return (value: value, up: up);
  var rising = h[1] + l[1] >= h[0] + l[0];
  var sar = rising ? l[0] : h[0];
  var extreme = rising ? h[0] : l[0];
  var af = step;
  for (var i = 1; i < len; i++) {
    sar = sar + af * (extreme - sar);
    if (rising) {
      sar = math.min(sar, math.min(l[i - 1], i > 1 ? l[i - 2] : l[i - 1]));
      if (l[i] < sar) {
        rising = false;
        sar = extreme;
        extreme = l[i];
        af = step;
      } else if (h[i] > extreme) {
        extreme = h[i];
        af = math.min(af + step, maxStep);
      }
    } else {
      sar = math.max(sar, math.max(h[i - 1], i > 1 ? h[i - 2] : h[i - 1]));
      if (h[i] > sar) {
        rising = true;
        sar = extreme;
        extreme = h[i];
        af = step;
      } else if (l[i] < extreme) {
        extreme = l[i];
        af = math.min(af + step, maxStep);
      }
    }
    value[i] = sar;
    up[i] = rising;
  }
  return (value: value, up: up);
}

/// SuperTrend: a stop [factor] × the [n]-bar ATR from the bar's middle,
/// under the price in an uptrend (`up` true) and over it in a downtrend.
({List<double?> value, List<bool?> up}) superTrend(
  List<double> h,
  List<double> l,
  List<double> c, {
  int n = 10,
  double factor = 3,
}) {
  final len = c.length;
  final range = atr(h, l, c, n);
  final value = List<double?>.filled(len, null);
  final up = List<bool?>.filled(len, null);
  double? upper;
  double? lower;
  var rising = true;
  for (var i = 0; i < len; i++) {
    final a = range[i];
    if (a == null) continue;
    final mid = (h[i] + l[i]) / 2;
    var u = mid + factor * a;
    var d = mid - factor * a;
    if (upper != null && lower != null) {
      if (!(u < upper || c[i - 1] > upper)) u = upper;
      if (!(d > lower || c[i - 1] < lower)) d = lower;
      if (rising && c[i] < d) {
        rising = false;
      } else if (!rising && c[i] > u) {
        rising = true;
      }
    } else {
      rising = c[i] >= mid;
    }
    upper = u;
    lower = d;
    value[i] = rising ? d : u;
    up[i] = rising;
  }
  return (value: value, up: up);
}

/// Rate of change: the percent change from [n] bars back.
List<double?> rateOfChange(List<double> values, int n) => [
  for (var i = 0; i < values.length; i++)
    i >= n && values[i - n] != 0
        ? 100 * (values[i] - values[i - n]) / values[i - n]
        : null,
];

/// Momentum: the change from [n] bars back.
List<double?> momentum(List<double> values, int n) => [
  for (var i = 0; i < values.length; i++)
    i >= n ? values[i] - values[i - n] : null,
];

/// ADX with the directional indicators +DI and −DI (Wilder, [n] bars).
({List<double?> adx, List<double?> plus, List<double?> minus}) adx(
  List<double> h,
  List<double> l,
  List<double> c, {
  int n = 14,
}) {
  final len = c.length;
  final up = <double>[0];
  final down = <double>[0];
  for (var i = 1; i < len; i++) {
    final u = h[i] - h[i - 1];
    final d = l[i - 1] - l[i];
    up.add(u > d && u > 0 ? u : 0);
    down.add(d > u && d > 0 ? d : 0);
  }
  final tr = rma(trueRange(h, l, c), n);
  final pu = rma(up, n);
  final pd = rma(down, n);
  final plus = List<double?>.filled(len, null);
  final minus = List<double?>.filled(len, null);
  final dx = List<double?>.filled(len, null);
  for (var i = 0; i < len; i++) {
    final t = tr[i];
    if (t == null || pu[i] == null || pd[i] == null || t == 0) continue;
    plus[i] = 100 * pu[i]! / t;
    minus[i] = 100 * pd[i]! / t;
    final sum = plus[i]! + minus[i]!;
    dx[i] = sum == 0 ? 0 : 100 * (plus[i]! - minus[i]!).abs() / sum;
  }
  return (adx: _overDefined(dx, (v) => rma(v, n)), plus: plus, minus: minus);
}

/// Williams %R: where the close sits in the [n]-bar range, 0 at the top
/// and −100 at the bottom.
List<double?> williamsR(
  List<double> h,
  List<double> l,
  List<double> c,
  int n,
) => [
  for (var i = 0; i < c.length; i++)
    if (i >= n - 1)
      () {
        final hi = _highest(h, i, n);
        final lo = _lowest(l, i, n);
        return hi == lo ? -50.0 : -100 * (hi - c[i]) / (hi - lo);
      }()
    else
      null,
];

/// Commodity Channel Index: how far the typical price is from its [n]-bar
/// average, in units of 0.015 × its mean deviation.
List<double?> cci(List<double> h, List<double> l, List<double> c, int n) {
  final tp = [for (var i = 0; i < c.length; i++) (h[i] + l[i] + c[i]) / 3];
  final mean = sma(tp, n);
  return [
    for (var i = 0; i < c.length; i++)
      if (mean[i] case final m?)
        () {
          var dev = 0.0;
          for (var j = i - n + 1; j <= i; j++) {
            dev += (tp[j] - m).abs();
          }
          dev /= n;
          return dev == 0 ? 0.0 : (tp[i] - m) / (0.015 * dev);
        }()
      else
        null,
  ];
}

/// Awesome Oscillator: the [fast]-bar less the [slow]-bar SMA of the
/// bars' middles.
List<double?> awesome(
  List<double> h,
  List<double> l, {
  int fast = 5,
  int slow = 34,
}) {
  final mid = [for (var i = 0; i < h.length; i++) (h[i] + l[i]) / 2];
  final f = sma(mid, fast);
  final s = sma(mid, slow);
  return [
    for (var i = 0; i < h.length; i++)
      f[i] != null && s[i] != null ? f[i]! - s[i]! : null,
  ];
}

/// Stochastic RSI: the stochastic of the [rsiLength] RSI over
/// [stochLength] bars, %K smoothed by [smooth], %D by [signal].
({List<double?> k, List<double?> d}) stochRsi(
  List<double> values, {
  int rsiLength = 14,
  int stochLength = 14,
  int smooth = 3,
  int signal = 3,
}) {
  final r = rsi(values, rsiLength);
  final first = r.indexWhere((v) => v != null);
  final raw = List<double?>.filled(values.length, null);
  if (first >= 0) {
    final defined = [for (final v in r.skip(first)) v!];
    for (var i = stochLength - 1; i < defined.length; i++) {
      final hi = _highest(defined, i, stochLength);
      final lo = _lowest(defined, i, stochLength);
      raw[first + i] = hi == lo ? 50 : 100 * (defined[i] - lo) / (hi - lo);
    }
  }
  final k = _overDefined(raw, (v) => sma(v, smooth));
  return (k: k, d: _overDefined(k, (v) => sma(v, signal)));
}

/// On-balance volume: volume added on up closes, taken away on down ones.
List<double?> onBalanceVolume(List<double> c, List<double> volume) {
  final out = List<double?>.filled(c.length, null);
  var total = 0.0;
  for (var i = 0; i < c.length; i++) {
    if (i > 0) {
      total += c[i] > c[i - 1]
          ? volume[i]
          : c[i] < c[i - 1]
          ? -volume[i]
          : 0;
    }
    out[i] = total;
  }
  return out;
}

/// Money Flow Index: RSI-like (0 to 100) over [n] bars of typical price
/// × volume.
List<double?> moneyFlowIndex(
  List<double> h,
  List<double> l,
  List<double> c,
  List<double> volume,
  int n,
) {
  final tp = [for (var i = 0; i < c.length; i++) (h[i] + l[i] + c[i]) / 3];
  final out = List<double?>.filled(c.length, null);
  for (var i = n; i < c.length; i++) {
    var pos = 0.0;
    var neg = 0.0;
    for (var j = i - n + 1; j <= i; j++) {
      final flow = tp[j] * volume[j];
      if (tp[j] > tp[j - 1]) {
        pos += flow;
      } else if (tp[j] < tp[j - 1]) {
        neg += flow;
      }
    }
    out[i] = neg == 0 ? (pos == 0 ? 50 : 100) : 100 - 100 / (1 + pos / neg);
  }
  return out;
}

/// Chaikin Money Flow: the [n]-bar sum of volume weighted by where each
/// close sits in its bar's range (−1 to 1), over the [n]-bar volume.
List<double?> chaikinMoneyFlow(
  List<double> h,
  List<double> l,
  List<double> c,
  List<double> volume,
  int n,
) {
  final mfv = [
    for (var i = 0; i < c.length; i++)
      h[i] == l[i]
          ? 0.0
          : ((c[i] - l[i]) - (h[i] - c[i])) / (h[i] - l[i]) * volume[i],
  ];
  final out = List<double?>.filled(c.length, null);
  for (var i = n - 1; i < c.length; i++) {
    var flow = 0.0;
    var vol = 0.0;
    for (var j = i - n + 1; j <= i; j++) {
      flow += mfv[j];
      vol += volume[j];
    }
    out[i] = vol == 0 ? 0 : flow / vol;
  }
  return out;
}

/// Candlestick patterns the chart can mark.
enum CandlePattern {
  doji('Doji', 'D', 0),
  hammer('Hammer', 'H', 1),
  invertedHammer('Inverted hammer', 'IH', 1),
  shootingStar('Shooting star', 'SS', -1),
  hangingMan('Hanging man', 'HM', -1),
  bullishEngulfing('Bullish engulfing', 'BE', 1),
  bearishEngulfing('Bearish engulfing', 'BE', -1),
  bullishHarami('Bullish harami', 'BH', 1),
  bearishHarami('Bearish harami', 'BH', -1),
  morningStar('Morning star', 'MS', 1),
  eveningStar('Evening star', 'ES', -1),
  threeWhiteSoldiers('Three white soldiers', '3W', 1),
  threeBlackCrows('Three black crows', '3B', -1);

  const CandlePattern(this.title, this.short, this.bias);

  final String title;

  /// Marker text on the chart.
  final String short;

  /// 1 bullish, −1 bearish, 0 neither.
  final int bias;
}

/// The [CandlePattern]s each bar completes, by bar index. A bar's trend
/// before it is read from the close against its 10-bar SMA (hammers and
/// stars need a fall first, hanging men and shooting stars a rise).
Map<int, List<CandlePattern>> candlePatterns(
  List<double> o,
  List<double> h,
  List<double> l,
  List<double> c,
) {
  final out = <int, List<CandlePattern>>{};
  final avg = sma(c, 10);
  double body(int i) => (c[i] - o[i]).abs();
  double range(int i) => h[i] - l[i];
  double upperWick(int i) => h[i] - math.max(o[i], c[i]);
  double lowerWick(int i) => math.min(o[i], c[i]) - l[i];
  bool bull(int i) => c[i] > o[i];
  bool bear(int i) => c[i] < o[i];
  // Average body over the last 10 bars, so "long" and "small" are relative.
  double avgBody(int i) {
    var s = 0.0;
    var n = 0;
    for (var j = math.max(0, i - 9); j <= i; j++) {
      s += body(j);
      n++;
    }
    return n == 0 ? 0 : s / n;
  }

  double avgRange(int i) {
    var s = 0.0;
    var n = 0;
    for (var j = math.max(0, i - 9); j <= i; j++) {
      s += range(j);
      n++;
    }
    return n == 0 ? 0 : s / n;
  }

  bool downBefore(int i) =>
      i > 0 && avg[i - 1] != null && c[i - 1] < avg[i - 1]!;
  bool upBefore(int i) => i > 0 && avg[i - 1] != null && c[i - 1] > avg[i - 1]!;

  for (var i = 0; i < c.length; i++) {
    final found = <CandlePattern>[];
    void add(CandlePattern p) => found.add(p);
    final r = range(i);
    if (r <= 0) continue;
    final b = body(i);
    final ab = avgBody(i);
    // A doji needs a real range too, or every quiet bar would be one.
    if (b <= 0.05 * r && r >= avgRange(i)) add(CandlePattern.doji);
    final smallBody = b <= 0.35 * r && b > 0.1 * r;
    final longLower = lowerWick(i) >= 2 * b && upperWick(i) <= 0.25 * r;
    final longUpper = upperWick(i) >= 2 * b && lowerWick(i) <= 0.25 * r;
    if (smallBody && longLower) {
      if (downBefore(i)) add(CandlePattern.hammer);
      if (upBefore(i)) add(CandlePattern.hangingMan);
    }
    if (smallBody && longUpper) {
      if (downBefore(i)) add(CandlePattern.invertedHammer);
      if (upBefore(i)) add(CandlePattern.shootingStar);
    }
    if (i >= 1) {
      final p = i - 1;
      if (bear(p) && bull(i) && o[i] <= c[p] && c[i] >= o[p] && b > body(p)) {
        if (downBefore(p) || downBefore(i)) add(CandlePattern.bullishEngulfing);
      }
      if (bull(p) && bear(i) && o[i] >= c[p] && c[i] <= o[p] && b > body(p)) {
        if (upBefore(p) || upBefore(i)) add(CandlePattern.bearishEngulfing);
      }
      final inside =
          math.max(o[i], c[i]) < math.max(o[p], c[p]) &&
          math.min(o[i], c[i]) > math.min(o[p], c[p]);
      if (inside && body(p) > 1.5 * ab && b < 0.5 * body(p)) {
        if (bear(p) && bull(i)) add(CandlePattern.bullishHarami);
        if (bull(p) && bear(i)) add(CandlePattern.bearishHarami);
      }
    }
    if (i >= 2) {
      final a = i - 2;
      final m = i - 1;
      final smallMiddle = body(m) <= 0.5 * ab;
      if (bear(a) && body(a) > ab && smallMiddle && bull(i)) {
        if (c[i] > (o[a] + c[a]) / 2) add(CandlePattern.morningStar);
      }
      if (bull(a) && body(a) > ab && smallMiddle && bear(i)) {
        if (c[i] < (o[a] + c[a]) / 2) add(CandlePattern.eveningStar);
      }
      bool strong(int j) => body(j) >= 0.6 * range(j) && body(j) > 0.5 * ab;
      if (bull(a) &&
          bull(m) &&
          bull(i) &&
          strong(a) &&
          strong(m) &&
          strong(i) &&
          c[m] > c[a] &&
          c[i] > c[m] &&
          o[m] > o[a] &&
          o[i] > o[m]) {
        add(CandlePattern.threeWhiteSoldiers);
      }
      if (bear(a) &&
          bear(m) &&
          bear(i) &&
          strong(a) &&
          strong(m) &&
          strong(i) &&
          c[m] < c[a] &&
          c[i] < c[m] &&
          o[m] < o[a] &&
          o[i] < o[m]) {
        add(CandlePattern.threeBlackCrows);
      }
    }
    if (found.isNotEmpty) out[i] = found;
  }
  return out;
}
