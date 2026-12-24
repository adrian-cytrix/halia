import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/clock.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/models/crypto_live.dart';
import 'package:halia/domain/models/price_bar.dart';
import 'package:halia/domain/money/money.dart';
import 'package:halia/domain/repositories/crypto_repository.dart';
import 'package:halia/domain/repositories/stock_repository.dart';
import 'package:halia/domain/stocks/chart_market.dart';
import 'package:halia/domain/stocks/weekly_bars.dart';
import 'package:halia/presentation/bloc/stocks/stock_chart_cubit.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/sample_bars.dart';

class _MockStockRepository extends Mock implements StockRepository {}

class _MockCryptoRepository extends Mock implements CryptoRepository {}

class _TestClock extends Clock {
  DateTime time = DateTime(2026, 12, 17, 20);

  @override
  DateTime now() => time;
}

void main() {
  late _TestClock clock;
  late _MockStockRepository repo;
  late _MockCryptoRepository crypto;
  final bars = sampleBars(days: 60);

  setUp(() {
    repo = _MockStockRepository();
    crypto = _MockCryptoRepository();
    clock = _TestClock();
    when(() => crypto.watch(any(), intraday: any(named: 'intraday')))
        .thenAnswer((_) => const Stream.empty());
  });

  StockChartCubit build() => StockChartCubit(repo, crypto, clock);

  test('starts loading', () {
    expect(build().state, const StockChartLoading());
  });

  blocTest<StockChartCubit, StockChartState>(
    'loads the bars and profiles the latest month',
    setUp: () =>
        when(() => repo.getDailyBars('NIKL')).thenAnswer((_) async => bars),
    build: build,
    act: (c) => c.load('NIKL'),
    expect: () => [
      const StockChartLoading(),
      isA<StockChartLoaded>()
          .having((s) => s.month, 'month', DateTime(2026, 12))
          .having((s) => s.profile?.days.length, 'days', 13)
          .having((s) => s.months.length, 'months', 4),
    ],
  );

  blocTest<StockChartCubit, StockChartState>(
    'a coin loads from the crypto market, and stays there by month',
    setUp: () =>
        when(() => crypto.getDailyBars('BTCUSDT'))
            .thenAnswer((_) async => bars),
    build: build,
    act: (c) async {
      await c.load('BTCUSDT', market: ChartMarket.crypto);
      c.selectMonth(DateTime(2026, 11));
    },
    skip: 1,
    expect: () => [
      for (final month in [12, 11])
        isA<StockChartLoaded>()
            .having((s) => s.market, 'market', ChartMarket.crypto)
            .having((s) => s.month, 'month', DateTime(2026, month)),
    ],
    verify: (_) => verifyNever(() => repo.getDailyBars(any())),
  );

  group('hourly candles', () {
    final hours = sampleBars(days: 5);
    setUp(() {
      when(() => crypto.getDailyBars(any())).thenAnswer((_) async => bars);
      when(() => crypto.getIntradayBars('BTCUSDT', BarSize.hour))
          .thenAnswer((_) async => hours);
    });
    Matcher has(IntradayBars? hour) => isA<StockChartLoaded>().having(
      (s) => s.intraday[BarSize.hour],
      'hourly bars',
      hour,
    );

    blocTest<StockChartCubit, StockChartState>(
      'are fetched once, and again when the prices reload',
      build: build,
      act: (c) async {
        await c.load('BTCUSDT', market: ChartMarket.crypto);
        await c.selectSize(BarSize.hour);
        await c.selectSize(BarSize.hour);
        await c.load('BTCUSDT', market: ChartMarket.crypto);
      },
      expect: () => [
        for (var i = 0; i < 2; i++) ...[
          const StockChartLoading(),
          has(null),
          has(const IntradayLoading()),
          has(IntradayLoaded(hours)),
        ],
      ],
    );

    blocTest<StockChartCubit, StockChartState>(
      'a failure keeps the daily bars and can be retried',
      setUp: () {
        var calls = 0;
        when(() => crypto.getIntradayBars(any(), BarSize.hour)).thenAnswer(
          (_) async => calls++ == 0 ? throw const NetworkFailure() : hours,
        );
      },
      build: build,
      act: (c) async {
        await c.load('BTCUSDT', market: ChartMarket.crypto);
        await c.selectSize(BarSize.hour);
        await c.selectSize(BarSize.hour);
      },
      skip: 2,
      expect: () => [
        has(const IntradayLoading()),
        has(const IntradayFailed(NetworkFailure())),
        has(const IntradayLoading()),
        has(IntradayLoaded(hours)),
      ],
    );

    blocTest<StockChartCubit, StockChartState>(
      'are never asked for on a stock or a daily timeframe',
      setUp: () =>
          when(() => repo.getDailyBars(any())).thenAnswer((_) async => bars),
      build: build,
      act: (c) async {
        await c.load('BTCUSDT', market: ChartMarket.crypto);
        await c.selectSize(BarSize.week);
        await c.load('NIKL');
        await c.selectSize(BarSize.hour);
      },
      verify: (_) =>
          verifyNever(() => crypto.getIntradayBars(any(), BarSize.hour)),
    );
  });

  group('live prices', () {
    late StreamController<CryptoLive> feed;
    late StockChartCubit cubit;
    PriceBar at(DateTime day, int close) => PriceBar(
      day: day,
      open: Decimal.fromInt(4),
      high: Decimal.fromInt(9),
      low: Decimal.fromInt(3),
      close: Decimal.fromInt(close),
      volume: 7,
    );
    final today = bars.last.day;
    Future<void> send(BarSize size, List<PriceBar> news) async {
      feed.add(CryptoLiveBars(size, news));
      await pumpEventQueue();
    }

    StockChartLoaded loaded() => cubit.state as StockChartLoaded;

    setUp(() async {
      feed = StreamController.broadcast();
      when(() => crypto.watch(any(), intraday: any(named: 'intraday')))
          .thenAnswer((_) => feed.stream);
      when(() => crypto.getDailyBars(any())).thenAnswer((_) async => bars);
      cubit = build();
      await cubit.load('BTCUSDT', market: ChartMarket.crypto);
    });
    tearDown(() => cubit.close());

    test('move the last candle, and settle into the bars in a while', () async {
      feed.add(const CryptoLiveStatus(connected: true));
      await send(BarSize.day, [at(today, 5)]);
      expect(loaded().live, LivePrices.on);
      final settled = loaded().bars;
      expect(settled, hasLength(bars.length));
      expect(settled.last.close, Decimal.fromInt(5));

      // Moves the candle only: the same list, so no study is redone.
      clock.time = clock.time.add(const Duration(seconds: 3));
      await send(BarSize.day, [at(today, 6)]);
      expect(loaded().bars, same(settled));
      expect(loaded().lastDay.close, Decimal.fromInt(6));
      // The week's candle closes there too, from its own Monday.
      final week = loaded().tailOf(BarSize.week).single;
      expect(week.close, Decimal.fromInt(6));
      expect(week.day, BarSize.week.fold(bars).last.day);

      clock.time = clock.time.add(StockChartCubit.settleEvery);
      await send(BarSize.day, [at(today, 7)]);
      expect(loaded().bars.last.close, Decimal.fromInt(7));
      expect(loaded().tailOf(BarSize.day), isEmpty);
    });

    test('a new day is added at once, and keeps the last close', () async {
      final next = DateTime(today.year, today.month, today.day + 1);
      await send(BarSize.day, [at(today, 5)]);
      await send(BarSize.day, [at(today, 6)]);
      await send(BarSize.day, [at(next, 8)]);
      final all = loaded().bars;
      expect(all, hasLength(bars.length + 1));
      expect(
        [for (final b in all.skip(all.length - 2)) b.close],
        [Decimal.fromInt(6), Decimal.fromInt(8)],
      );
      // An answer about the day before comes too late.
      await send(BarSize.day, [at(today, 1)]);
      expect(loaded().bars, same(all));
    });

    test('a new month is followed, unless an earlier one is shown', () async {
      await send(BarSize.day, [at(DateTime(2027), 8)]);
      expect(loaded().month, DateTime(2027));
      cubit.selectMonth(DateTime(2026, 11));
      await send(BarSize.day, [at(DateTime(2027, 2), 8)]);
      expect(loaded().month, DateTime(2026, 11));
      expect(loaded().months.first, DateTime(2027, 2));
    });

    test('follow the hourly candle on the chart, once it is here', () async {
      final hour = DateTime.utc(2026, 12, 17, 12);
      final history = Completer<List<PriceBar>>();
      when(() => crypto.getIntradayBars(any(), BarSize.hour))
          .thenAnswer((_) => history.future);
      final picked = cubit.selectSize(BarSize.hour);
      await send(BarSize.hour, [at(hour, 5)]);
      expect(loaded().intraday[BarSize.hour], const IntradayLoading());
      history.complete([at(hour, 4)]);
      await picked;
      // Three hours missed while the connection was down.
      await send(BarSize.hour, [
        for (var i = 0; i < 4; i++) at(hour.add(Duration(hours: i)), 5 + i),
      ]);
      expect(loaded().barsOf(BarSize.hour), hasLength(4));
      verify(() => crypto.watch('BTCUSDT', intraday: {BarSize.hour})).called(1);

      feed.add(const CryptoLiveStatus(connected: false));
      await pumpEventQueue();
      expect(loaded().live, LivePrices.reconnecting);
    });

    test('the day and the hour settle together', () async {
      final hour = DateTime.utc(2026, 12, 17, 12);
      when(() => crypto.getIntradayBars(any(), BarSize.hour))
          .thenAnswer((_) async => [at(hour, 4)]);
      await cubit.selectSize(BarSize.hour);
      Future<void> both(int close) async {
        await send(BarSize.day, [at(today, close)]);
        await send(BarSize.hour, [at(hour, close)]);
      }

      await both(5);
      clock.time = clock.time.add(const Duration(seconds: 3));
      await both(6);
      clock.time = clock.time.add(StockChartCubit.settleEvery);
      await send(BarSize.day, [at(today, 7)]);
      expect(loaded().bars.last.close, Decimal.fromInt(7));
      final hours = loaded().barsOf(BarSize.hour)!;
      expect(hours.last.close, Decimal.fromInt(6));
      // So the hour's own price only moves its candle.
      await send(BarSize.hour, [at(hour, 7)]);
      expect(loaded().barsOf(BarSize.hour), same(hours));
      expect(loaded().tailOf(BarSize.hour).single.close, Decimal.fromInt(7));
    });

    test('move the bar made from shorter candles', () async {
      final noon = DateTime.utc(2026, 12, 17, 12);
      DateTime hours(int n) => noon.add(Duration(hours: n));
      when(() => crypto.getIntradayBars(any(), BarSize.hour)).thenAnswer(
        (_) async => [for (var i = -4; i <= 1; i++) at(hours(i), 4)],
      );
      await cubit.selectSize(BarSize.twoHours);
      verify(() => crypto.watch('BTCUSDT', intraday: {BarSize.hour})).called(1);
      expect(loaded().barsOf(BarSize.hour), hasLength(6));
      await send(BarSize.hour, [at(hours(1), 5)]);
      await send(BarSize.hour, [at(hours(1), 6)]);
      final now = loaded().tailOf(BarSize.twoHours).single;
      expect(now.day, noon);
      expect(now.open, at(noon, 4).open);
      expect(now.close, Decimal.fromInt(6));
      // The 1-hour chart uses the same candles, without asking again.
      await cubit.selectSize(BarSize.hour);
      verify(() => crypto.getIntradayBars(any(), BarSize.hour)).called(1);
    });

    test("follow a study's shorter candles too, redrawing seldom", () async {
      final noon = DateTime.utc(2026, 12, 17, 12);
      DateTime s(int n) => noon.add(Duration(seconds: n));
      when(() => crypto.getIntradayBars(any(), BarSize.minute))
          .thenAnswer((_) async => [at(noon, 4)]);
      when(() => crypto.getIntradayBars(any(), BarSize.second))
          .thenAnswer((_) async => [at(noon, 4)]);
      await cubit.selectSize(BarSize.minute, lower: {BarSize.second});
      // The same ones again change nothing.
      await cubit.selectLower({BarSize.second});
      verify(
        () =>
            crypto.watch('BTCUSDT', intraday: {BarSize.minute, BarSize.second}),
      ).called(1);
      await send(BarSize.second, [at(s(1), 5)]);
      final settled = loaded().barsOf(BarSize.second)!;
      expect(settled, hasLength(2));
      clock.time = clock.time.add(StockChartCubit.settleSecondsEvery);
      await send(BarSize.second, [at(s(6), 6)]);
      expect(loaded().barsOf(BarSize.second), same(settled));
      // The minute's own candle isn't moved by them.
      expect(loaded().tailOf(BarSize.minute), isEmpty);
      clock.time = clock.time.add(StockChartCubit.settleEvery);
      await send(BarSize.second, [at(s(36), 7)]);
      expect(loaded().barsOf(BarSize.second), hasLength(4));

      await cubit.selectLower({});
      verify(() => crypto.watch('BTCUSDT', intraday: {BarSize.minute}))
          .called(1);
    });

    test('add 1-second candles without a redraw, then settle them', () async {
      final start = DateTime.utc(2026, 12, 17, 12);
      DateTime s(int n) => start.add(Duration(seconds: n));
      when(
        () => crypto.getIntradayBars(any(), BarSize.second),
      ).thenAnswer((_) async => [for (var i = -1799; i <= 0; i++) at(s(i), 4)]);
      await cubit.selectSize(BarSize.second);
      await send(BarSize.second, [at(s(0), 5)]);
      final settled = loaded().barsOf(BarSize.second)!;
      await send(BarSize.second, [at(s(0), 5), at(s(1), 6)]);
      await send(BarSize.second, [at(s(1), 7), at(s(2), 8)]);
      expect(loaded().barsOf(BarSize.second), same(settled));
      expect(
        [for (final b in loaded().tailOf(BarSize.second)) b.close.toString()],
        ['5', '7', '8'],
      );

      clock.time = clock.time.add(StockChartCubit.settleSecondsEvery);
      await send(BarSize.second, [at(s(4), 9)]);
      var bars = loaded().barsOf(BarSize.second)!;
      // Half an hour is kept.
      expect(bars, hasLength(1800));
      expect(bars.last.day, s(4));
      expect(loaded().tailOf(BarSize.second), isEmpty);

      // An answer slower than the live candles only fills in what's missing.
      await send(BarSize.second, [at(s(2), 1), at(s(3), 2)]);
      bars = loaded().barsOf(BarSize.second)!;
      expect(
        [for (final b in bars.sublist(bars.length - 3)) b.close.toString()],
        ['8', '2', '9'],
      );
    });

    test('stop with the page, and are never asked for on a stock', () async {
      expect(feed.hasListener, isTrue);
      when(() => repo.getDailyBars(any())).thenAnswer((_) async => bars);
      await cubit.load('NIKL');
      expect(feed.hasListener, isFalse);
      await cubit.load('BTCUSDT', market: ChartMarket.crypto);
      expect(feed.hasListener, isTrue);
      await cubit.close();
      expect(feed.hasListener, isFalse);
    });
  });

  blocTest<StockChartCubit, StockChartState>(
    'no bars is empty',
    setUp: () =>
        when(() => repo.getDailyBars(any())).thenAnswer((_) async => const []),
    build: build,
    act: (c) => c.load('XYZ'),
    expect: () => [const StockChartLoading(), const StockChartEmpty()],
  );

  blocTest<StockChartCubit, StockChartState>(
    'a network error is a failure',
    setUp: () =>
        when(() => repo.getDailyBars(any())).thenThrow(const NetworkFailure()),
    build: build,
    act: (c) => c.load('NIKL'),
    expect: () => [
      const StockChartLoading(),
      const StockChartFailed(NetworkFailure()),
    ],
  );

  blocTest<StockChartCubit, StockChartState>(
    'picking a month rebuilds the profile',
    setUp: () =>
        when(() => repo.getDailyBars('NIKL')).thenAnswer((_) async => bars),
    build: build,
    act: (c) async {
      await c.load('NIKL');
      c.selectMonth(DateTime(2026, 11, 20));
    },
    skip: 2,
    expect: () => [
      isA<StockChartLoaded>()
          .having((s) => s.month, 'month', DateTime(2026, 11))
          .having((s) => s.profile?.days.length, 'days', 21),
    ],
  );

  blocTest<StockChartCubit, StockChartState>(
    'picking a month before loading does nothing',
    build: build,
    act: (c) => c.selectMonth(DateTime(2026, 11)),
    expect: () => const <StockChartState>[],
  );
}
