import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/models/price_bar.dart';
import 'package:halia/domain/money/money.dart';
import 'package:halia/domain/stocks/chart_market.dart';
import 'package:halia/domain/stocks/weekly_bars.dart';

import '../../support/sample_bars.dart';

PriceBar bar(DateTime day, String o, String h, String l, String c, int v) =>
    PriceBar(
      day: day,
      open: Decimal.parse(o),
      high: Decimal.parse(h),
      low: Decimal.parse(l),
      close: Decimal.parse(c),
      volume: v,
    );

void main() {
  test('a week runs Monday to Friday and skips holidays and weekends', () {
    final weeks = weeklyBars([
      // Mon 22 Dec 2025 to Fri 26 Dec: 24 and 25 Dec are holidays.
      bar(DateTime(2025, 12, 22), '4.50', '4.60', '4.40', '4.55', 1000),
      bar(DateTime(2025, 12, 23), '4.55', '4.70', '4.50', '4.65', 2000),
      bar(DateTime(2025, 12, 24), '4.65', '4.65', '4.65', '4.65', 0),
      bar(DateTime(2025, 12, 25), '1.00', '9.00', '1.00', '4.65', 0),
      bar(DateTime(2025, 12, 26), '4.66', '4.80', '4.60', '4.75', 3000),
      // A Saturday row never counts.
      bar(DateTime(2025, 12, 27), '9.00', '9.00', '9.00', '9.00', 10),
      // Next week starts on Tuesday (Monday 29 Dec is a holiday).
      bar(DateTime(2025, 12, 30), '4.70', '4.72', '4.61', '4.62', 500),
    ]);
    expect(weeks, hasLength(2));
    final first = weeks.first;
    expect(first.day, DateTime(2025, 12, 22));
    expect(first.open, Decimal.parse('4.50'));
    expect(first.high, Decimal.parse('4.80'));
    expect(first.low, Decimal.parse('4.40'));
    expect(first.close, Decimal.parse('4.75'));
    expect(first.volume, 6000);
    expect(weeks.last.day, DateTime(2025, 12, 30));
  });

  test('three years of days make about 157 weeks', () {
    final weeks = weeklyBars(sampleBars(days: 783));
    expect(weeks.length, inInclusiveRange(156, 158));
    expect(weeks.every((w) => w.day.weekday <= DateTime.friday), isTrue);
  });

  test('monthly and 3-month bars', () {
    final days = sampleBars(days: 783);
    final months = barsOf(days, BarSize.month);
    final quarters = barsOf(days, BarSize.quarter);
    expect(months.length, inInclusiveRange(36, 37));
    expect(quarters.length, inInclusiveRange(12, 13));
    // Each opens on its first trading day, with the period's high and low.
    final m = months[1];
    final inMonth = [
      for (final d in days)
        if (d.day.year == m.day.year &&
            d.day.month == m.day.month &&
            d.day.weekday <= DateTime.friday &&
            d.volume > 0)
          d,
    ];
    expect(m.day, inMonth.first.day);
    expect(m.open, inMonth.first.open);
    expect(m.close, inMonth.last.close);
    expect(m.high, inMonth.map((d) => d.high).reduce((a, b) => a > b ? a : b));
    expect(m.volume, inMonth.fold<num>(0, (s, d) => s + d.volume));
    expect(
      {for (final q in quarters) (q.day.month - 1) ~/ 3}.length,
      lessThanOrEqualTo(4),
    );
    expect(BarSize.quarter.startOf(DateTime(2026, 8, 19)), DateTime(2026, 7));
    expect(BarSize.quarter.next(DateTime(2026, 10)), DateTime(2027));
    expect(BarSize.day.fold(days), same(days));
  });

  group('intervals under a day', () {
    PriceBar at(DateTime t, int price) =>
        bar(t, '$price', '${price + 1}', '${price - 1}', '$price', 1);

    test('put shorter bars together on the clock, in UTC', () {
      final start = DateTime.utc(2026, 12, 24, 3);
      final bars = BarSize.twoHours.fold([
        for (var i = 0; i < 6; i++) at(start.add(Duration(hours: i)), 10 + i),
      ]);
      // 3:00 is the second half of a bar whose first half isn't here.
      expect([for (final b in bars) b.day.hour], [4, 6, 8]);
      expect(bars.first.open, Decimal.fromInt(11));
      expect(bars.first.close, Decimal.fromInt(12));
      expect(bars.first.high, Decimal.fromInt(13));
      expect(bars.first.low, Decimal.fromInt(10));
      expect(bars.first.volume, 2);
      expect(bars.last.volume, 1);
      // The only bar stays, however short.
      expect(BarSize.eightHours.fold([at(start, 5)]).single.day.hour, 0);
    });

    test('the ones the market sends are used as they are', () {
      final bars = [at(DateTime.utc(2026, 12, 24, 3), 10)];
      expect(BarSize.line.fold(bars), same(bars));
      expect(BarSize.hour.fold(bars), same(bars));
    });

    test('every size is made from one Bitget has, or from itself', () {
      for (final s in BarSize.values) {
        expect(s.source.source, s.source);
        if (s.seconds case final length?) {
          expect(length % s.source.seconds!, 0);
        }
      }
    });
  });

  test('3-day bars are cut where Bitget cuts them, on coins only', () {
    // Checked against Bitget's own 3-day candles.
    expect(BarSize.threeDays.startOf(DateTime(1970)), DateTime(1970));
    final start = BarSize.threeDays.startOf(DateTime(2026, 12, 24));
    for (var i = 0; i < 3; i++) {
      final day = DateTime(start.year, start.month, start.day + i);
      expect(BarSize.threeDays.startOf(day), start);
    }
    expect(
      BarSize.threeDays.startOf(BarSize.threeDays.next(start)),
      BarSize.threeDays.next(start),
    );
    expect(BarSize.of(ChartMarket.pse), [
      BarSize.day,
      BarSize.week,
      BarSize.month,
      BarSize.quarter,
    ]);
    expect(BarSize.of(ChartMarket.crypto), BarSize.values);
  });
}
