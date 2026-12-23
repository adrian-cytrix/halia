import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/models/price_bar.dart';
import 'package:halia/domain/money/money.dart';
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
    expect(m.volume, inMonth.fold<int>(0, (s, d) => s + d.volume));
    expect(
      {for (final q in quarters) (q.day.month - 1) ~/ 3}.length,
      lessThanOrEqualTo(4),
    );
    expect(BarSize.quarter.startOf(DateTime(2026, 8, 19)), DateTime(2026, 7));
    expect(BarSize.quarter.next(DateTime(2026, 10)), DateTime(2027));
    expect(BarSize.day.fold(days), same(days));
  });
}
