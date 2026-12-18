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
}
