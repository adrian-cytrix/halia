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
  final f = sma(values, fast);
  final s = sma(values, slow);
  return [
    for (var i = 0; i < values.length; i++)
      f[i] != null && s[i] != null && s[i] != 0
          ? 100 * (f[i]! - s[i]!).abs() / s[i]!
          : null,
  ];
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
