import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/models/price_bar.dart';
import 'package:halia/domain/money/money.dart';
import 'package:halia/domain/stocks/chart_indicator.dart';
import 'package:halia/domain/stocks/chart_market.dart';
import 'package:halia/domain/stocks/order_flow.dart';
import 'package:halia/domain/stocks/weekly_bars.dart';

PriceBar _bar(
  DateTime day,
  num open,
  num close, {
  num? high,
  num? low,
  num volume = 10,
}) {
  Decimal d(num v) => Decimal.parse('$v');
  return PriceBar(
    day: day,
    open: d(open),
    high: d(high ?? (open > close ? open : close)),
    low: d(low ?? (open < close ? open : close)),
    close: d(close),
    volume: volume,
  );
}

void main() {
  final noon = DateTime.utc(2026, 12, 23, 12);
  DateTime at(int minutes) => noon.add(Duration(minutes: minutes));

  group('the shorter candles', () {
    test('every timeframe of a coin has some, but a second', () {
      for (final size in BarSize.of(ChartMarket.crypto)) {
        final lower = lowerSizeFor(size, ChartMarket.crypto);
        if (size == BarSize.second) {
          expect(lower, isNull);
          continue;
        }
        expect(lower!.index < size.index || size == BarSize.line, isTrue);
        if (size.seconds case final s?) expect(s % lower.seconds!, 0);
      }
    });

    test('a stock has daily ones, from a week up', () {
      BarSize? of(BarSize s) => lowerSizeFor(s, ChartMarket.pse, BarSize.hour);
      expect(of(BarSize.day), isNull);
      expect(of(BarSize.week), BarSize.day);
      expect(of(BarSize.quarter), BarSize.day);
    });

    test('the choice is used only where it fits', () {
      BarSize? of(BarSize s, BarSize choice) =>
          lowerSizeFor(s, ChartMarket.crypto, choice);
      expect(of(BarSize.hour, BarSize.minute), BarSize.minute);
      expect(of(BarSize.fiveMinutes, BarSize.hour), BarSize.minute);
      // Three minutes don't go into five, nor four hours into six.
      expect(of(BarSize.fiveMinutes, BarSize.threeMinutes), BarSize.minute);
      expect(of(BarSize.sixHours, BarSize.fourHours), BarSize.fifteenMinutes);
    });
  });

  group('sides', () {
    test('up is buying, down is selling, flat goes by the one before', () {
      final parts = partsOf(
        [_bar(noon, 1, 1)],
        BarSize.fiveMinutes,
        [
          _bar(at(0), 5, 4),
          _bar(at(1), 4, 4), // the same as the one before: selling
          _bar(at(2), 5, 5), // above it: buying
          _bar(at(3), 5, 5), // the same: buying
          _bar(at(4), 5, 6),
        ],
        BarSize.minute,
      ).single!;
      expect([for (final p in parts) p.buy], [false, false, true, true, true]);
      expect(deltaOf(parts), 10);
    });

    test('a bar not covered from its start has none', () {
      final parts = partsOf(
        [
          for (final m in [-5, 0, 5]) _bar(at(m), 1, 1),
        ],
        BarSize.fiveMinutes,
        [for (var m = -3; m < 5; m++) _bar(at(m), 1, 2)],
        BarSize.minute,
      );
      expect([for (final p in parts) p?.length], [null, 5, null]);
    });

    test("days are cut at midnight UTC, weeks keep a stock's holiday", () {
      final day = partsOf(
        [_bar(DateTime(2026, 12, 23), 1, 1)],
        BarSize.day,
        [
          for (var h = 0; h < 25; h++)
            _bar(DateTime.utc(2026, 12, 23, h), 1, 2),
        ],
        BarSize.hour,
      );
      expect(day.single, hasLength(24));
      // The week is dated on its first trading day, a Tuesday.
      final week = partsOf(
        [_bar(DateTime(2026, 12, 22), 1, 1)],
        BarSize.week,
        [
          for (final d in [22, 23, 24]) _bar(DateTime(2026, 12, d), 1, 2),
        ],
        BarSize.day,
      );
      expect(week.single, hasLength(3));
    });
  });

  test('cumulative delta starts where the candles do, and over', () {
    final history = [
      for (final d in [18, 19, 20, 21, 22]) _bar(DateTime(2026, 12, d), 1, 1),
    ];
    final parts = [
      null,
      for (final up in [true, true, false, true])
        [(bar: _bar(noon, 1, 1, volume: 3), buy: up)],
    ];
    expect(cumulativeDelta(history, parts, DeltaReset.never), [
      null,
      3,
      6,
      3,
      6,
    ]);
    // The 21st is a Monday.
    expect(cumulativeDelta(history, parts, DeltaReset.week), [
      null,
      3,
      6,
      -3,
      0,
    ]);
    expect(cumulativeDelta(history, parts, DeltaReset.day), [
      null,
      3,
      3,
      -3,
      3,
    ]);
  });

  group('footprint', () {
    Footprint build(
      List<SidedBar> parts, {
      int ticks = 1,
      ChartMarket market = ChartMarket.crypto,
    }) => Footprint.build(
      [_bar(noon, 5000, 5000)],
      [parts],
      market,
      ticksPerRow: ticks,
    );

    test('spreads each candle over the prices it traded at', () {
      // A coin at 5,000 has ticks of 1.
      final f = build([
        (bar: _bar(noon, 5000, 5004, volume: 8), buy: true),
        (bar: _bar(noon, 5003, 5001, volume: 6), buy: false),
        (bar: _bar(noon, 5002, 5002, volume: 1), buy: false),
      ]);
      expect(f.rowSize, 1);
      final b = f.bars.single!;
      expect(b.first, 5000);
      expect(b.buys, [2, 2, 2, 2]);
      expect(b.sells, [0, 3, 4, 0]);
      expect(b.poc, 2);
      expect((b.delta, b.volume), (1, 15));
    });

    test('marks a side three times the other, diagonally', () {
      final b = FootprintBar(0, [1, 9, 2], [1, 3, 27], imbalance: 3);
      // 3 against 1 below it, 27 against 9.
      expect(b.buyImbalances, [1, 2]);
      expect(b.sellImbalances, isEmpty);
      expect(FootprintBar(0, [1, 9], [1, 3]).buyImbalances, isEmpty);
    });

    test('rows are a round size, and never thousands of them', () {
      Footprint of(num range, {int ticks = 0}) => build([
        (bar: _bar(noon, 5000, 5000 + range), buy: true),
      ], ticks: ticks);
      expect(of(37).rowSize, 5);
      expect(of(100).rowSize, 10);
      expect(
        of(5000, ticks: 1).bars.single!.buys.length,
        lessThanOrEqualTo(200),
      );
    });

    test('a stock has rows of at least a tick', () {
      final f = Footprint.build(
        [_bar(noon, 4.35, 4.36)],
        [
          [(bar: _bar(noon, 4.35, 4.36), buy: true)],
        ],
        ChartMarket.pse,
      );
      expect(f.rowSize, 0.01);
      expect(f.bars.single!.buys, [10]);
    });

    test('a candle that never moved is one row', () {
      final f = build([(bar: _bar(noon, 5000, 5000), buy: false)], ticks: 0);
      expect(f.bars.single!.sells, [10]);
    });

    test('nothing to read is no bars', () {
      final f = Footprint.build([_bar(noon, 1, 1)], [null], ChartMarket.crypto);
      expect(f.bars, [null]);
    });
  });

  test('settings are saved, checked and read back', () {
    final c = IndicatorConfig.defaults(IndicatorKind.cvd, 1, 0).copyWith(
      lower: () => BarSize.minute,
      deltaReset: DeltaReset.week,
      imbalance: 250,
    );
    expect(IndicatorConfig.fromJson(c.toJson()), c);
    expect(c.label, 'CVD week');
    expect(c.copyWith(lower: () => null).lower, isNull);
    expect(c.copyWith(length: 3).lower, BarSize.minute);
    final f = IndicatorConfig.defaults(IndicatorKind.footprint, 1, 0);
    expect(f.problem, isNull);
    expect(f.copyWith(imbalance: 0).problem, isNull);
    expect(f.copyWith(imbalance: 50).problem, isNotNull);
  });
}
