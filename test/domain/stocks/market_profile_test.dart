import 'package:halia/domain/stocks/chart_market.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/models/price_bar.dart';
import 'package:halia/domain/money/money.dart';
import 'package:halia/domain/stocks/market_profile.dart';

import '../../support/sample_bars.dart';

Decimal d(String v) => Decimal.parse(v);

PriceBar bar(int day, String low, String high) => PriceBar(
  day: DateTime(2026, 12, day),
  open: d(low),
  high: d(high),
  low: d(low),
  close: d(high),
);

void main() {
  test('PSE tick sizes follow the price bands', () {
    expect(pseTickSize(d('0.0090')), d('0.0001'));
    expect(pseTickSize(d('0.87')), d('0.01'));
    expect(pseTickSize(d('4.65')), d('0.01'));
    expect(pseTickSize(d('10.30')), d('0.02'));
    expect(pseTickSize(d('35')), d('0.05'));
    expect(pseTickSize(d('150')), d('0.1'));
    expect(pseTickSize(d('5500')), d('5'));
  });

  test('each day gets a letter in every row its range covers', () {
    final p = MarketProfile.build([
      bar(1, '1.00', '1.02'),
      bar(2, '1.01', '1.03'),
      bar(3, '1.01', '1.01'),
    ], DateTime(2026, 12))!;
    expect(p.rowSize, d('0.01'));
    expect(
      [for (final r in p.rows) r.low],
      [d('1.00'), d('1.01'), d('1.02'), d('1.03')],
    );
    expect([for (final r in p.rows) r.letters.join()], ['A', 'ABC', 'AB', 'B']);
    expect(p.pocIndex, 1);
    expect(p.pocPrice, d('1.015'));
    // 70% of 7 letters is 5: POC (3) plus the 1.02 row (2).
    expect((p.valueAreaLow, p.valueAreaHigh), (1, 2));
    expect(p.valueAreaLowPrice, d('1.01'));
    expect(p.valueAreaHighPrice, d('1.03'));
  });

  test('rows merge ticks to stay within maxRows', () {
    final p = MarketProfile.build(
      [bar(1, '1.00', '1.99')],
      DateTime(2026, 12),
      maxRows: 30,
    )!;
    expect(p.rows.length, lessThanOrEqualTo(30));
    expect(p.rowSize, d('0.04'));
    expect(p.rows.first.low, d('1.00'));
  });

  test('a month with no bars has no profile', () {
    expect(MarketProfile.build(sampleBars(days: 20), DateTime(2020)), isNull);
  });

  test('months come newest first and letters run A to Z then a to z', () {
    final bars = sampleBars(days: 60);
    final months = MarketProfile.monthsIn(bars);
    expect(months.first, DateTime(2026, 12));
    expect(months, [...months]..sort((a, b) => b.compareTo(a)));
    expect(MarketProfile.letterFor(0), 'A');
    expect(MarketProfile.letterFor(25), 'Z');
    expect(MarketProfile.letterFor(26), 'a');
    final p = MarketProfile.build(bars, DateTime(2026, 11))!;
    final total = p.rows.fold<int>(0, (s, r) => s + r.count);
    var inside = 0;
    for (var r = p.valueAreaLow; r <= p.valueAreaHigh; r++) {
      inside += p.rows[r].count;
    }
    expect(inside / total, greaterThanOrEqualTo(0.7));
    expect(p.days.length, 21);
  });

  test('weekly profiles, a chosen value area and fixed rows', () {
    // 14 Dec 2026 is a Monday; 18 Dec a Friday.
    expect(
      TpoPeriod.week.startOf(DateTime(2026, 12, 18)),
      DateTime(2026, 12, 14),
    );
    expect(TpoPeriod.month.startOf(DateTime(2026, 12, 18)), DateTime(2026, 12));
    final bars = [
      bar(11, '3.40', '3.42'),
      bar(14, '3.40', '3.44'),
      bar(15, '3.41', '3.43'),
      bar(18, '3.42', '3.50'),
    ];
    expect(MarketProfile.periodsIn(bars, TpoPeriod.week), [
      DateTime(2026, 12, 7),
      DateTime(2026, 12, 14),
    ]);
    final week = MarketProfile.forPeriod(
      bars,
      DateTime(2026, 12, 14),
      TpoPeriod.week,
    )!;
    expect(week.days.length, 3);
    expect(week.month, DateTime(2026, 12, 14));
    expect(week.low, d('3.40'));

    // Two ticks a row: 3.40-3.42, 3.42-3.44, ... up to 3.50.
    final wide = MarketProfile.forPeriod(
      bars,
      DateTime(2026, 12, 14),
      TpoPeriod.week,
      ticksPerRow: 2,
    )!;
    expect(wide.rowSize, d('0.02'));
    expect(wide.rows.first.low, d('3.40'));

    // A bigger value area never holds fewer rows.
    final narrow = MarketProfile.forPeriod(
      bars,
      DateTime(2026, 12, 14),
      TpoPeriod.week,
      valueArea: 0.5,
    )!;
    final broad = MarketProfile.forPeriod(
      bars,
      DateTime(2026, 12, 14),
      TpoPeriod.week,
      valueArea: 0.95,
    )!;
    expect(
      broad.valueAreaHigh - broad.valueAreaLow,
      greaterThanOrEqualTo(narrow.valueAreaHigh - narrow.valueAreaLow),
    );
    expect(
      MarketProfile.forPeriod(bars, DateTime(2026, 11, 30), TpoPeriod.week),
      isNull,
    );
  });

  test('quarterly and yearly profiles: a letter per week or month', () {
    expect(
      TpoPeriod.quarter.startOf(DateTime(2026, 12, 18)),
      DateTime(2026, 10),
    );
    expect(TpoPeriod.quarter.startOf(DateTime(2026, 3, 31)), DateTime(2026));
    expect(TpoPeriod.year.startOf(DateTime(2026, 12, 18)), DateTime(2026));
    PriceBar on(DateTime day, String low, String high) => PriceBar(
      day: day,
      open: d(low),
      high: d(high),
      low: d(low),
      close: d(high),
    );
    final bars = [
      // Week of 5 Oct: two days, both at 3.40-3.41.
      on(DateTime(2026, 10, 5), '3.40', '3.41'),
      on(DateTime(2026, 10, 6), '3.40', '3.41'),
      // Week of 12 Oct: one day higher up.
      on(DateTime(2026, 10, 12), '3.41', '3.42'),
      // November.
      on(DateTime(2026, 11, 2), '3.40', '3.40'),
    ];
    expect(MarketProfile.periodsIn(bars, TpoPeriod.quarter), [
      DateTime(2026, 10),
    ]);
    final q = MarketProfile.forPeriod(
      bars,
      DateTime(2026, 10),
      TpoPeriod.quarter,
      ticksPerRow: 1,
    )!;
    expect(q.days, hasLength(4));
    // Weeks A (5 Oct), B (12 Oct), C (2 Nov); a week counts once a row.
    expect([for (final r in q.rows) r.letters.join()], ['AC', 'AB', 'B']);
    final y = MarketProfile.forPeriod(
      bars,
      DateTime(2026),
      TpoPeriod.year,
      ticksPerRow: 1,
    )!;
    // Months A (October) and B (November).
    expect([for (final r in y.rows) r.letters.join()], ['AB', 'A', 'A']);
  });

  group('on candles shorter than a day', () {
    Decimal d(num v) => Decimal.parse('$v');
    PriceBar bar(DateTime day, num low, num high) => PriceBar(
      day: day,
      open: d(low),
      high: d(high),
      low: d(low),
      close: d(high),
      volume: 1,
    );
    // Two weeks from Monday 7 December. Each day reaches 1000 to 1100, but
    // trades at 1050 for all but its first two 4-hour candles.
    final daily = [
      for (var i = 0; i < 14; i++) bar(DateTime(2026, 12, 7 + i), 1000, 1100),
    ];
    List<PriceBar> candles(DateTime from) => [
      for (
        var t = from;
        t.isBefore(DateTime.utc(2026, 12, 21));
        t = t.add(const Duration(hours: 4))
      )
        switch (t.hour) {
          0 => bar(t, 1000, 1050),
          4 => bar(t, 1050, 1100),
          _ => bar(t, 1050, 1050),
        },
    ];
    List<MarketProfile> weeks(
      List<PriceBar> candles, {
      TpoPeriod period = TpoPeriod.week,
      List<PriceBar>? days,
    }) => MarketProfile.latest(
      days ?? daily,
      period,
      count: 2,
      candles: candles,
      market: ChartMarket.crypto,
    );

    test('a week has a letter per candle, and its POC where time went', () {
      final all = weeks(candles(DateTime.utc(2026, 12, 7)));
      expect([for (final p in all) p.days.length], [42, 42]);
      for (final p in all) {
        expect(p.poc.count, 42);
        expect(p.poc.low <= d(1050) && d(1050) < p.poc.low + p.rowSize, isTrue);
        expect(p.rows.first.count, 7);
      }
      // The daily bars alone can't tell: every row has every day.
      expect(weeks(const []).last.rows.map((r) => r.count).toSet(), {7});
    });

    test('a week the candles start inside is built from daily bars', () {
      final all = weeks(candles(DateTime.utc(2026, 12, 9)));
      expect([for (final p in all) p.days.length], [7, 42]);
      // Unless that is when the coin was listed.
      final listed = weeks(
        candles(DateTime.utc(2026, 12, 9, 8)),
        days: daily.sublist(2),
      );
      expect([for (final p in listed) p.days.length], [28, 42]);
    });

    test('a quarter keeps a letter per week', () {
      final q = weeks(
        candles(DateTime.utc(2026, 12, 7)),
        period: TpoPeriod.quarter,
      ).single;
      expect(q.poc.letters, ['A', 'B']);
    });

    test('letters go round after z', () {
      expect(
        [
          for (final i in [0, 25, 26, 51, 52, 78]) MarketProfile.letterFor(i),
        ],
        ['A', 'Z', 'a', 'z', 'A', 'a'],
      );
    });
  });
}
