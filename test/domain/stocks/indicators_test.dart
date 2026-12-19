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
}
