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
      // Signed: below zero while the fast SMA is under the slow one.
      final falling = [for (var i = 0; i < 70; i++) 100.0 - i];
      // At bar 69: SMA 7 = 34, SMA 65 = 63.
      expect(ravi(falling).last, closeTo(100 * (34 - 63) / 63, 1e-9));
      // Divided by |slow|, so a negative slow MA keeps the sign.
      final below = ravi([for (var i = 0; i < 70; i++) -100.0 + i]);
      expect(below.last, greaterThan(0));
    });

    test('RAVI TK/KL is Tenkan minus Kijun in percent of Kijun, signed', () {
      final highs = [for (var i = 0; i < 40; i++) 10.0 + i];
      final lows = [for (var i = 0; i < 40; i++) 8.0 + i];
      final r = raviTenkanKijun(highs, lows);
      expect(r[24], isNull);
      // Bar 39: Tenkan = (49 + 39) / 2 = 44, Kijun
      // (49 + 22) / 2 = 35.5.
      expect(r.last, closeTo(100 * (44 - 35.5) / 35.5, 1e-9));
      expect(
        raviTenkanKijun([5, 5, 5], [5, 5, 5], tenkan: 1, kijun: 2).last,
        0,
      );
      // Signed: below zero while Tenkan is under Kijun.
      final down = raviTenkanKijun(
        highs.reversed.toList(),
        lows.reversed.toList(),
      );
      // Bar 39: Tenkan = (18 + 8) / 2 = 13, Kijun = (35 + 8) / 2 = 21.5.
      expect(down.last, closeTo(100 * (13 - 21.5) / 21.5, 1e-9));
    });

    test('Squeeze Pro levels: narrow, fired, and the 1/1.5/2 channels', () {
      // Flat closes: the bands collapse onto the mean, inside every channel.
      final flat = [for (var i = 0; i < 25; i++) 5.0];
      final hi = [for (var i = 0; i < 25; i++) 5.5];
      final lo = [for (var i = 0; i < 25; i++) 4.5];
      final p = squeezePro(hi, lo, flat);
      expect(p[18], isNull);
      expect(p.last, SqueezeLevel.narrow);
      // A steady climb with no range: the bands spread far outside.
      final climb = [for (var i = 0; i < 25; i++) 10.0 + i];
      expect(squeezePro(climb, climb, climb).last, SqueezeLevel.fired);
      // Closes 46/54 (SD 4, mean 50) inside bars 45-55 (true range 10):
      // the bands' half width is 4 x bbWidth against 10, 15 and 20.
      final c = [for (var i = 0; i < 20; i++) i.isEven ? 54.0 : 46.0];
      final h = [for (var i = 0; i < 20; i++) 55.0];
      final l = [for (var i = 0; i < 20; i++) 45.0];
      SqueezeLevel? level(double w) => squeezePro(h, l, c, bbWidth: w).last;
      expect(level(2.5), SqueezeLevel.narrow); // 10, on the line: inside
      expect(level(3), SqueezeLevel.normal); // 12
      expect(level(4.5), SqueezeLevel.wide); // 18
      expect(level(6), SqueezeLevel.fired); // 24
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

  group('more studies', () {
    final rising = [for (var i = 0; i < 120; i++) 10 + i.toDouble()];
    final highs = [for (final c in rising) c + 1];
    final lows = [for (final c in rising) c - 1];
    final flat = [for (var i = 0; i < 60; i++) 5.0];

    test('WMA weighs the latest most; HMA tracks a line exactly', () {
      expect(wma([1, 2, 3], 3).last, (1 + 4 + 9) / 6);
      expect(wma([1, 2, 3], 3).first, isNull);
      // A straight line: the Hull average has no lag.
      expect(hma(rising, 9).last, closeTo(rising.last, 1e-9));
    });

    test('Keltner and Donchian channels', () {
      final k = keltner(highs, lows, rising, n: 10, width: 2);
      // True range is 2 every bar (1 above and 1 below a close 1 higher).
      expect(k.upper.last! - k.middle.last!, closeTo(4, 1e-9));
      expect(k.middle.last! - k.lower.last!, closeTo(4, 1e-9));
      final d = donchian(highs, lows, n: 5);
      expect(d.upper.last, highs.last);
      expect(d.lower.last, lows[lows.length - 5]);
      expect(d.middle.last, (highs.last + lows[lows.length - 5]) / 2);
      expect(d.upper[3], isNull);
    });

    test('Parabolic SAR sits under a rise and flips on a fall', () {
      final h = [...highs, for (var i = 0; i < 10; i++) highs.last - 5 - 3 * i];
      final l = [...lows, for (var i = 0; i < 10; i++) lows.last - 5 - 3 * i];
      final s = parabolicSar(h, l);
      expect(s.up[100], isTrue);
      expect(s.value[100]!, lessThan(l[100]));
      expect(s.up.last, isFalse);
      expect(s.value.last!, greaterThan(h.last));
    });

    test('SuperTrend follows the trend side', () {
      final c = [...rising, for (var i = 1; i <= 30; i++) rising.last - 4 * i];
      final h = [for (final x in c) x + 1];
      final l = [for (final x in c) x - 1];
      final st = superTrend(h, l, c);
      expect(st.up[100], isTrue);
      expect(st.value[100]!, lessThan(c[100]));
      expect(st.up.last, isFalse);
      expect(st.value.last!, greaterThan(c.last));
    });

    test('rate of change, momentum and Williams %R', () {
      expect(rateOfChange([10, 11, 12], 2).last, closeTo(20, 1e-9));
      expect(momentum([10, 11, 12], 2).last, 2);
      expect(momentum([10, 11, 12], 2)[1], isNull);
      // The close 1 under the top of the range.
      final w = williamsR(highs, lows, rising, 14);
      expect(
        w.last,
        closeTo(-100 * 1 / (highs.last - lows[lows.length - 14]), 1e-9),
      );
    });

    test('ADX is strong and +DI leads on a steady rise', () {
      final a = adx(highs, lows, rising);
      expect(a.plus.last!, greaterThan(a.minus.last!));
      expect(a.minus.last, 0);
      expect(a.adx.last, closeTo(100, 1e-6));
      expect(a.adx[20], isNull);
    });

    test('CCI is 0 on a flat series and AO is the SMA gap', () {
      expect(cci(flat, flat, flat, 20).last, 0);
      // Middles rise 1 a bar: SMA 5 leads SMA 34 by (34 - 5) / 2.
      expect(awesome(highs, lows).last, closeTo(14.5, 1e-9));
    });

    test('Stochastic RSI pins at 50 when RSI is flat', () {
      final s = stochRsi(rising);
      // RSI is 100 throughout, so the range is empty.
      expect(s.k.last, 50);
      expect(s.d.last, 50);
    });

    test('OBV, MFI and CMF', () {
      final c = <double>[10, 11, 10, 10, 12];
      final v = <double>[100, 200, 50, 70, 30];
      expect(onBalanceVolume(c, v), [0, 200, 150, 150, 180]);
      final volume = [for (var i = 0; i < rising.length; i++) 1000.0];
      expect(moneyFlowIndex(highs, lows, rising, volume, 14).last, 100);
      // Every close at the top of its bar: full buying pressure.
      expect(
        chaikinMoneyFlow(
          highs,
          highs.map((h) => h - 2).toList(),
          highs,
          volume,
          20,
        ).last,
        1,
      );
    });

    test('candlestick patterns', () {
      // Twelve falling bars, then a hammer, then a bullish engulfing bar.
      final o = <double>[for (var i = 0; i < 12; i++) 23 - i.toDouble()];
      final c = <double>[for (var i = 0; i < 12; i++) 22.5 - i.toDouble()];
      final h = <double>[for (var i = 0; i < 12; i++) 23.2 - i.toDouble()];
      final l = <double>[for (var i = 0; i < 12; i++) 22.3 - i.toDouble()];
      // Hammer: small body at the top, long lower wick.
      o.add(11.8);
      c.add(12);
      h.add(12.05);
      l.add(11);
      // A bear bar, then a bull bar that swallows it.
      o.add(11.9);
      c.add(11.6);
      h.add(11.95);
      l.add(11.55);
      o.add(11.5);
      c.add(12.1);
      h.add(12.15);
      l.add(11.45);
      final found = candlePatterns(o, h, l, c);
      expect(found[12], contains(CandlePattern.hammer));
      expect(found[14], contains(CandlePattern.bullishEngulfing));
      // A doji: open and close equal.
      expect(
        candlePatterns([5], [6], [4], [5.02])[0],
        contains(CandlePattern.doji),
      );
    });
  });
}
