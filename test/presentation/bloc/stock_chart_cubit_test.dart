import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/repositories/stock_repository.dart';
import 'package:halia/presentation/bloc/stocks/stock_chart_cubit.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/sample_bars.dart';

class _MockStockRepository extends Mock implements StockRepository {}

void main() {
  late _MockStockRepository repo;
  final bars = sampleBars(days: 60);

  setUp(() => repo = _MockStockRepository());

  StockChartCubit build() => StockChartCubit(repo);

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
