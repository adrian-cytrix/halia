import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/repositories/crypto_repository.dart';
import 'package:halia/domain/repositories/stock_repository.dart';
import 'package:halia/domain/stocks/chart_market.dart';
import 'package:halia/domain/stocks/weekly_bars.dart';
import 'package:halia/presentation/bloc/stocks/stock_chart_cubit.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/sample_bars.dart';

class _MockStockRepository extends Mock implements StockRepository {}

class _MockCryptoRepository extends Mock implements CryptoRepository {}

void main() {
  late _MockStockRepository repo;
  late _MockCryptoRepository crypto;
  final bars = sampleBars(days: 60);

  setUp(() {
    repo = _MockStockRepository();
    crypto = _MockCryptoRepository();
  });

  StockChartCubit build() => StockChartCubit(repo, crypto);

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
