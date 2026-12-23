import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/models/crypto_board.dart';
import 'package:halia/domain/repositories/crypto_repository.dart';
import 'package:halia/presentation/bloc/stocks/crypto_market_cubit.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/sample_coins.dart';

class _MockCryptoRepository extends Mock implements CryptoRepository {}

void main() {
  late _MockCryptoRepository repo;

  setUp(() => repo = _MockCryptoRepository());

  CryptoMarketCubit build() => CryptoMarketCubit(repo);

  blocTest<CryptoMarketCubit, CryptoMarketState>(
    'loads the coins',
    setUp: () => when(repo.getBoard).thenAnswer((_) async => sampleCoins),
    build: build,
    act: (c) => c.load(),
    expect: () => [
      const CryptoMarketState(loading: true),
      CryptoMarketState(board: sampleCoins),
    ],
  );

  blocTest<CryptoMarketCubit, CryptoMarketState>(
    'an empty board loads with no coins',
    setUp: () => when(repo.getBoard).thenAnswer(
      (_) async => CryptoBoard(quotes: const [], fetchedAt: DateTime(2026)),
    ),
    build: build,
    act: (c) => c.load(),
    verify: (c) {
      expect(c.state.board, isNotNull);
      expect(c.state.quotes, isEmpty);
    },
  );

  blocTest<CryptoMarketCubit, CryptoMarketState>(
    'a failed refresh keeps the last prices',
    setUp: () => when(repo.getBoard).thenThrow(const NetworkFailure()),
    build: build,
    seed: () => CryptoMarketState(board: sampleCoins),
    act: (c) => c.load(),
    expect: () => [
      CryptoMarketState(board: sampleCoins, loading: true),
      CryptoMarketState(board: sampleCoins, failure: const NetworkFailure()),
    ],
  );

  blocTest<CryptoMarketCubit, CryptoMarketState>(
    'sorts, leaving coins that hardly trade out of gainers, and searches',
    build: build,
    seed: () => CryptoMarketState(board: sampleCoins),
    act: (c) {
      List<String> shown() => [for (final q in c.state.quotes) q.coin];
      expect(shown(), ['BTC', 'ETH', 'SOL', 'PEPE', 'TINY']);
      c.sort(CryptoSort.gainers);
      expect(shown(), ['PEPE', 'BTC']);
      c.sort(CryptoSort.losers);
      expect(shown(), ['SOL', 'ETH']);
      // A search covers every coin, whatever its move or trading.
      c.search(' tin');
      expect(shown(), ['TINY']);
      c.search('bitcoin');
      expect(shown(), ['BTC']);
    },
  );

  blocTest<CryptoMarketCubit, CryptoMarketState>(
    'the heatmap leaves out stablecoins, and BTC and ETH when asked',
    build: build,
    seed: () => CryptoMarketState(
      board: CryptoBoard(
        fetchedAt: DateTime(2026),
        quotes: [
          ...sampleCoins.quotes,
          coin('USDC', turnover: '99000000'),
        ],
      ),
      // The list's search and order don't reach the map.
      query: 'btc',
      sort: CryptoSort.losers,
    ),
    act: (c) {
      List<String> mapped() => [for (final q in c.state.mapped) q.coin];
      c.show(CryptoView.heatmap);
      expect(c.state.view, CryptoView.heatmap);
      expect(mapped(), ['BTC', 'ETH', 'SOL', 'PEPE', 'TINY']);
      c.hideMajors(true);
      expect(mapped(), ['SOL', 'PEPE', 'TINY']);
      expect(c.state.view, CryptoView.heatmap);
    },
  );

  test('counts coins up, down, flat and untraded', () {
    final b = cryptoBreadth([
      ...sampleCoins.quotes,
      coin('FLAT'),
      coin('IDLE', change: 5, turnover: '0'),
    ]);
    expect([b.advances, b.declines, b.unchanged, b.untraded], [3, 2, 1, 1]);
  });
}
