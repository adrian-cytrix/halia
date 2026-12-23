import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/models/market_board.dart';
import 'package:halia/domain/repositories/stock_repository.dart';
import 'package:halia/presentation/bloc/stocks/market_heatmap_cubit.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/sample_board.dart';

class _MockStockRepository extends Mock implements StockRepository {}

void main() {
  late _MockStockRepository repo;

  setUp(() => repo = _MockStockRepository());

  MarketHeatmapCubit build() => MarketHeatmapCubit(repo);

  blocTest<MarketHeatmapCubit, MarketHeatmapState>(
    'loads the board',
    setUp: () => when(repo.getMarketBoard).thenAnswer((_) async => sampleBoard),
    build: build,
    act: (c) => c.load(),
    expect: () => [
      const MarketHeatmapState(loading: true),
      MarketHeatmapState(board: sampleBoard),
    ],
  );

  blocTest<MarketHeatmapCubit, MarketHeatmapState>(
    'an empty board loads with no quotes',
    setUp: () => when(repo.getMarketBoard).thenAnswer(
      (_) async => MarketBoard(
        status: 'Close',
        quotes: const [],
        fetchedAt: DateTime(2026),
      ),
    ),
    build: build,
    act: (c) => c.load(),
    verify: (c) {
      expect(c.state.board, isNotNull);
      expect(c.state.quotes, isEmpty);
    },
  );

  blocTest<MarketHeatmapCubit, MarketHeatmapState>(
    'a failed refresh keeps the last prices',
    setUp: () => when(repo.getMarketBoard).thenThrow(const NetworkFailure()),
    build: build,
    seed: () => MarketHeatmapState(board: sampleBoard),
    act: (c) => c.load(),
    expect: () => [
      MarketHeatmapState(board: sampleBoard, loading: true),
      MarketHeatmapState(board: sampleBoard, failure: const NetworkFailure()),
    ],
  );

  blocTest<MarketHeatmapCubit, MarketHeatmapState>(
    'a second load while one is running is ignored',
    setUp: () => when(repo.getMarketBoard).thenAnswer((_) async => sampleBoard),
    build: build,
    act: (c) => Future.wait([c.load(), c.load()]),
    verify: (_) => verify(repo.getMarketBoard).called(1),
  );

  blocTest<MarketHeatmapCubit, MarketHeatmapState>(
    'filters by sector and by index',
    build: build,
    seed: () => MarketHeatmapState(board: sampleBoard),
    act: (c) {
      c.filter(const MarketFilter.sector(MarketSector.financials));
      expect([for (final q in c.state.quotes) q.symbol], ['BDO', 'COL']);
      c.filter(const MarketFilter.index());
      expect([for (final q in c.state.quotes) q.symbol], ['ICT', 'GLO', 'BDO']);
      c.filter(const MarketFilter.all());
      expect(c.state.quotes, hasLength(5));
    },
  );
}
