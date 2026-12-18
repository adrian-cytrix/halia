import 'package:flutter_test/flutter_test.dart';
import 'package:halia/data/core/dragonfi_client.dart';
import 'package:halia/domain/money/money.dart';

void main() {
  test('reads long and short field names and Unix seconds', () {
    // 2026-12-16 09:30 and 2026-12-17 09:30 Manila time.
    final bars = DragonFiClient.parseBars([
      {
        'time': 1797384600,
        'open': 4.6,
        'high': 4.7,
        'low': 4.55,
        'close': 4.65,
      },
      {
        't': 1797471000,
        'o': '4.65',
        'h': '4.80',
        'l': '4.60',
        'c': '4.62',
        'v': 120000,
      },
    ]);
    expect(bars, hasLength(2));
    expect(bars.first.day, DateTime(2026, 12, 16));
    expect(bars.last.close, Decimal.parse('4.62'));
    expect(bars.last.volume, 120000);
    expect(bars.last.isUp, isFalse);
  });

  test('takes milliseconds and ISO dates, sorts, and keeps one bar a day', () {
    final bars = DragonFiClient.parseBars([
      {'date': '2026-12-17T00:00:00', 'close': 1},
      // 18:00 UTC on the 15th is the 16th in Manila.
      {'time': 1797357600000, 'close': 2, 'open': 2, 'high': 2, 'low': 2},
      {'date': '2026-12-17T00:00:00', 'close': 3},
      {'close': 4},
      {'date': '2026-12-15', 'close': 0},
    ]);
    expect([for (final b in bars) b.day.day], [16, 17]);
    expect(
      [for (final b in bars) b.close],
      [Decimal.fromInt(2), Decimal.fromInt(3)],
    );
    // A close-only day is flat.
    expect(bars.last.high, Decimal.fromInt(3));
    expect(bars.last.low, Decimal.fromInt(3));
  });
}
