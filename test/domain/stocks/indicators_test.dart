import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/stocks/indicators.dart';

void main() {
  final v = <double>[1, 2, 3, 4, 5, 6];

  test('SMA averages the last n values', () {
    expect(sma(v, 3), [null, null, 2, 3, 4, 5]);
  });

  test('EMA starts from the SMA, then weights new values by 2/(n+1)', () {
    final e = ema(v, 3);
    expect(e.take(2), [null, null]);
    expect(e[2], 2);
    expect(e[3], 3); // 4 * 0.5 + 2 * 0.5
    expect(e[5], 5);
  });

  test('Bollinger bands sit two standard deviations from the SMA', () {
    final b = bollinger([2, 4, 4, 4, 5, 5, 7, 9], n: 8);
    expect(b.middle.last, 5);
    expect(b.upper.last, 9); // sd 2
    expect(b.lower.last, 1);
    expect(b.upper.first, isNull);
  });

  test('Ichimoku spans are shifted 26 bars ahead, chikou 26 back', () {
    final n = 80;
    final highs = [for (var i = 0; i < n; i++) i + 1.0];
    final lows = [for (var i = 0; i < n; i++) i.toDouble()];
    final closes = [for (var i = 0; i < n; i++) i + 0.5];
    final k = ichimoku(highs, lows, closes);
    expect(k.spanA.length, n + 26);
    // Tenkan at i: (high of last 9 + low of last 9) / 2.
    expect(k.conversion[8], (9 + 0) / 2);
    expect(k.base[25], (26 + 0) / 2);
    expect(k.spanA[25 + 26], (k.conversion[25]! + k.base[25]!) / 2);
    expect(k.spanB[51 + 26], (52 + 0) / 2);
    expect(k.spanB[50 + 26], isNull);
    expect(k.lagging[0], closes[26]);
    expect(k.lagging[n - 1], isNull);
  });

  group('ichimokuImpulse', () {
    // Short periods so each row can be worked out by hand: Tenkan 2,
    // Kijun 3, Span B 4, displacement 3 (so "back" is 2 bars).
    List<({int? tenkan, int? kijun, int? chikou, int? kumo, int? tk})> run(
      List<double> v,
    ) => ichimokuImpulse(
      v,
      v,
      v,
      conversionPeriod: 2,
      basePeriod: 3,
      spanBPeriod: 4,
      displacement: 3,
    );

    test('a steady rise is up wherever there is history', () {
      final r = run([for (var i = 0; i < 10; i++) i.toDouble()]);
      // Kijun from bar 2, so its slope from bar 3.
      expect(
        [for (final x in r) x.kijun],
        [null, null, null, 1, 1, 1, 1, 1, 1, 1],
      );
      // Tenkan from bar 1, so its slope from bar 2.
      expect(
        [for (final x in r) x.tenkan],
        [null, null, 1, 1, 1, 1, 1, 1, 1, 1],
      );
      // The close against the high 2 bars back.
      expect(
        [for (final x in r) x.chikou],
        [null, null, 1, 1, 1, 1, 1, 1, 1, 1],
      );
      // Tenkan - Kijun is a constant 0.5 from bar 2: no acceleration.
      expect(
        [for (final x in r) x.tk],
        [null, null, null, 0, 0, 0, 0, 0, 0, 0],
      );
      // Span B from bar 3, so the cloud over the bar (2 back) from bar 5.
      expect(
        [for (final x in r) x.kumo],
        [null, null, null, null, null, 1, 1, 1, 1, 1],
      );
    });

    test('a steady fall is down', () {
      final r = run([for (var i = 10; i > 0; i--) i.toDouble()]);
      expect(r.last, (tenkan: -1, kijun: -1, chikou: -1, kumo: -1, tk: 0));
    });

    test('a flat price is neither', () {
      final r = run(List.filled(10, 5));
      expect(r.last, (tenkan: 0, kijun: 0, chikou: 0, kumo: 0, tk: 0));
    });

    test('price in the cloud is neither, however the spans lie', () {
      // Up for 8 bars, then back down into the old cloud.
      final v = [for (var i = 0; i < 8; i++) i.toDouble(), 4.5];
      expect(run(v).last.kumo, 0);
    });

    test('TK Mom follows the size of the gap, not its sign', () {
      // Tenkan 1 (the close), Kijun 2: the gap is close - midpoint of two.
      List<int?> tk(List<double> v) => [
        for (final x in ichimokuImpulse(
          v,
          v,
          v,
          conversionPeriod: 1,
          basePeriod: 2,
          spanBPeriod: 2,
          displacement: 2,
        ))
          x.tk,
      ];
      // Falling faster: the gap (below zero) widens, so up.
      expect(tk([10, 9, 7]).last, 1);
      // Falling slower: the gap narrows, so down.
      expect(tk([10, 7, 6]).last, -1);
      // Rising faster: up.
      expect(tk([1, 2, 4]).last, 1);
    });
  });

  group('oscillators', () {
    final rising = [for (var i = 0; i < 200; i++) i.toDouble()];

    test('MACD on a steady rise settles at the gap between the EMA lags', () {
      // An n-bar EMA of a line rising 1 a bar lags it by (n - 1) / 2.
      final m = macd(rising);
      expect(m.macd[24], isNull);
      expect(m.macd[25], isNotNull);
      expect(m.signal[25 + 7], isNull);
      expect(m.signal[25 + 8], isNotNull);
      expect(m.macd.last, closeTo(12.5 - 5.5, 1e-6));
      expect(m.signal.last, closeTo(7, 1e-6));
      expect(m.histogram.last, closeTo(0, 1e-6));
    });

    test("RSI uses Wilder's smoothing: 100 on gains only, 50 when even", () {
      final r = rsi(rising, 14);
      expect(r[13], isNull);
      expect(r[14], 100);
      final zigzag = [for (var i = 0; i < 60; i++) i.isEven ? 10.0 : 11.0];
      expect(rsi(zigzag, 14)[14], closeTo(50, 1e-9));
      // A known case: 7 gains of 1 and 7 losses of 1, then a gain of 2.
      final seq = [for (var i = 0; i < 15; i++) i.isEven ? 10.0 : 11.0, 12.0];
      // avg gain (7/14 * 13 + 2) / 14, avg loss (7/14 * 13) / 14.
      final g = (0.5 * 13 + 2) / 14;
      final l = (0.5 * 13) / 14;
      expect(rsi(seq, 14).last, closeTo(100 - 100 / (1 + g / l), 1e-9));
    });

    test('Stochastic is 100 at the top of the range, %D trails %K', () {
      final s = stochastic(rising, rising, rising, n: 14, smooth: 3, signal: 3);
      expect(s.k[14], isNull);
      expect(s.k[15], 100);
      expect(s.d[17], 100);
      expect(s.d[16], isNull);
      final lows = [for (var i = 0; i < 30; i++) 1.0];
      final highs = [for (var i = 0; i < 30; i++) 3.0];
      final closes = [for (var i = 0; i < 30; i++) 2.0];
      expect(stochastic(highs, lows, closes, smooth: 1).k.last, 50);
    });

    test('RAVI is the fast-slow MA gap in percent of the slow MA', () {
      expect(ravi([for (var i = 0; i < 70; i++) 5.0]).last, 0);
      final r = ravi(rising, fast: 7, slow: 65);
      expect(r[63], isNull);
      // At bar 199: SMA 7 = 196, SMA 65 = 167.
      expect(r.last, closeTo(100 * (196 - 167) / 167, 1e-9));
    });

    test('BB %B is 0 at the lower band and 1 at the upper', () {
      final values = <double>[2, 4, 4, 4, 5, 5, 7, 9];
      // Bands 1 and 9 (see the Bollinger test): 9 sits on the upper band.
      expect(bollingerPercentB(values, n: 8).last, 1);
      // Same bands the other way round: 2 is an eighth of the way up.
      expect(bollingerPercentB(values.reversed.toList(), n: 8).last, 0.125);
      expect(bollingerPercentB([1, 1, 1], n: 3).last, 0.5);
    });

    test('squeeze momentum and state', () {
      // On a steady rise the close sits (n - 1) / 2 above the mean of the
      // mid range and the SMA, so the regression ends there too.
      final s = squeeze(rising, rising, rising, n: 20);
      expect(s.momentum[37], isNull);
      expect(s.momentum[38], closeTo(9.5, 1e-9));
      expect(s.momentum.last, closeTo(9.5, 1e-9));
      // The trend's bands are wider than the channel: fired.
      expect(s.state.last, SqueezeState.off);
      // Wide bars but closes that barely move: bands inside the channel.
      final closes = [for (var i = 0; i < 40; i++) i.isEven ? 10.0 : 10.1];
      final tight = squeeze(
        [for (final c in closes) c + 1],
        [for (final c in closes) c - 1],
        closes,
      );
      expect(tight.state[18], isNull);
      expect(tight.state.last, SqueezeState.on);
    });
  });
}
