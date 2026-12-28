import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/models/stock_data.dart';
import 'package:halia/domain/models/stock_transaction.dart';
import 'package:halia/domain/money/money.dart';
import 'package:halia/domain/repositories/stock_repository.dart';
import 'package:halia/presentation/bloc/stocks/stocks_bloc.dart';
import 'package:halia/presentation/bloc/stocks/stocks_event.dart';
import 'package:halia/presentation/bloc/stocks/stocks_state.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/sample_board.dart';

class _MockStockRepository extends Mock implements StockRepository {}

void main() {
  late _MockStockRepository repo;
  final date = DateTime(2026, 11, 20);

  setUpAll(() {
    registerFallbackValue(
      StockTransaction(
        id: 'x',
        symbol: 'X',
        shares: 1,
        price: Decimal.one,
        averageCost: Decimal.one,
        type: StockTransactionType.buy,
        date: date,
        accountId: '',
        totalWithFees: Money.zero(Currency.php),
      ),
    );
  });

  setUp(() => repo = _MockStockRepository());

  ExecuteStockTrade buy() => ExecuteStockTrade(
    id: 't1',
    symbol: 'ALI',
    shares: 100,
    price: Decimal.parse('31.05'),
    isBuy: true,
    accountId: 'a1',
    date: date,
  );

  blocTest<StocksBloc, StocksState>(
    'a trade is recorded once with fees computed exactly',
    setUp: () => when(() => repo.recordTrade(any())).thenAnswer((_) async {}),
    build: () => StocksBloc(repo),
    act: (b) => b.add(buy()),
    verify: (b) {
      final trade =
          verify(() => repo.recordTrade(captureAny())).captured.single
              as StockTransaction;
      expect(trade.price, Decimal.parse('31.05'));
      expect(trade.totalWithFees, Money.parse('3114.16', Currency.php));
      expect(trade.isBuy, isTrue);
      expect(b.state.tradeSeq, 1);
      expect(b.state.failure, isNull);
    },
  );

  blocTest<StocksBloc, StocksState>(
    'shares already owned cost exactly their average cost and move no cash',
    setUp: () => when(() => repo.recordTrade(any())).thenAnswer((_) async {}),
    build: () => StocksBloc(repo),
    act: (b) => b.add(
      ExecuteStockTrade(
        id: 't2',
        symbol: 'CNVRG',
        shares: 400,
        price: Decimal.parse('10.3304'),
        isBuy: true,
        accountId: '',
        date: date,
        existingHolding: true,
      ),
    ),
    verify: (_) {
      final trade =
          verify(() => repo.recordTrade(captureAny())).captured.single
              as StockTransaction;
      expect(trade.accountId, '');
      expect(trade.averageCost, Decimal.parse('10.3304'));
      expect(trade.totalWithFees, Money.parse('4132.16', Currency.php));
    },
  );

  blocTest<StocksBloc, StocksState>(
    'an edit replaces the saved trade instead of recording a new one',
    setUp: () => when(() => repo.updateTrade(any())).thenAnswer((_) async {}),
    build: () => StocksBloc(repo),
    act: (b) => b.add(
      ExecuteStockTrade(
        id: 't1',
        symbol: 'COL',
        shares: 3200,
        price: Decimal.parse('0.8776'),
        isBuy: true,
        accountId: '',
        date: date,
        existingHolding: true,
        replacesExisting: true,
      ),
    ),
    verify: (b) {
      final trade =
          verify(() => repo.updateTrade(captureAny())).captured.single
              as StockTransaction;
      expect(trade.id, 't1');
      expect(trade.totalWithFees, Money.parse('2808.32', Currency.php));
      verifyNever(() => repo.recordTrade(any()));
      expect(b.state.tradeSeq, 1);
    },
  );

  blocTest<StocksBloc, StocksState>(
    'a total typed from the broker is used instead of the computed one',
    setUp: () => when(() => repo.recordTrade(any())).thenAnswer((_) async {}),
    build: () => StocksBloc(repo),
    act: (b) => b.add(
      ExecuteStockTrade(
        id: 't3',
        symbol: 'NIKL',
        shares: 3300,
        price: Decimal.parse('4.6564'),
        isBuy: true,
        accountId: 'a1',
        date: date,
        total: Money.parse('15366.20', Currency.php),
      ),
    ),
    verify: (_) {
      final trade =
          verify(() => repo.recordTrade(captureAny())).captured.single
              as StockTransaction;
      expect(trade.totalWithFees, Money.parse('15366.20', Currency.php));
      expect(trade.accountId, 'a1');
    },
  );

  blocTest<StocksBloc, StocksState>(
    'a stock dividend adds free shares at no cost and moves no cash',
    setUp: () => when(() => repo.recordTrade(any())).thenAnswer((_) async {}),
    build: () => StocksBloc(repo),
    act: (b) => b.add(
      ExecuteStockTrade(
        id: 'd1',
        symbol: 'COL',
        shares: 1200,
        price: Decimal.zero,
        isBuy: true,
        accountId: '',
        date: date,
        stockDividend: true,
      ),
    ),
    verify: (_) {
      final trade =
          verify(() => repo.recordTrade(captureAny())).captured.single
              as StockTransaction;
      expect(trade.shares, 1200);
      expect(trade.accountId, '');
      expect(trade.totalWithFees.isZero, isTrue);
    },
  );

  test('free shares lower the average cost', () {
    StockTransaction t(String id, int n, String total) => StockTransaction(
      id: id,
      symbol: 'COL',
      shares: n,
      price: Decimal.parse('1.4'),
      averageCost: Decimal.parse('1.4'),
      type: StockTransactionType.buy,
      date: DateTime(2026, 9, n == 2000 ? 11 : 12),
      accountId: '',
      totalWithFees: Money.parse(total, Currency.php),
    );
    final state = StocksState(
      portfolioTransactions: [t('b', 2000, '2808.26'), t('d', 1200, '0')],
    );
    expect(state.portfolioHoldings['COL'], 3200);
    expect(state.averageCostBasis['COL'], Decimal.parse('0.87758125'));
  });

  blocTest<StocksBloc, StocksState>(
    'deleting a trade asks the repository',
    setUp: () => when(() => repo.deleteTrade('t1')).thenAnswer((_) async {}),
    build: () => StocksBloc(repo),
    act: (b) => b.add(const DeleteStockTrade('t1')),
    verify: (b) {
      verify(() => repo.deleteTrade('t1')).called(1);
      expect(b.state.failure, isNull);
    },
  );

  blocTest<StocksBloc, StocksState>(
    'a failed trade sets a failure',
    setUp: () => when(() => repo.recordTrade(any()))
        .thenThrow(const ValidationFailure('This account uses USD, not PHP.')),
    build: () => StocksBloc(repo),
    act: (b) => b.add(buy()),
    verify: (b) {
      expect(b.state.failure, isA<ValidationFailure>());
      expect(b.state.tradeSeq, 0);
      expect(b.state.isLoading, isFalse);
    },
  );

  blocTest<StocksBloc, StocksState>(
    'portfolio comes from the transactions stream',
    setUp: () {
      when(() => repo.watchTransactions()).thenAnswer(
        (_) => Stream.value([
          StockTransaction(
            id: 't1',
            symbol: 'ALI',
            shares: 100,
            price: Decimal.parse('31.05'),
            averageCost: Decimal.parse('31.05'),
            type: StockTransactionType.buy,
            date: date,
            accountId: 'a1',
            totalWithFees: Money.parse('3114.16', Currency.php),
          ),
        ]),
      );
      when(repo.getMarketBoard).thenThrow(const NetworkFailure());
      when(() => repo.getLastClose(any())).thenThrow(const NetworkFailure());
    },
    build: () => StocksBloc(repo),
    act: (b) => b.add(const LoadPortfolio()),
    wait: const Duration(milliseconds: 10),
    verify: (b) {
      expect(b.state.portfolioHoldings, {'ALI': 100});
      expect(b.state.totalInvested, Money.parse('3114.16', Currency.php));
      // Price refresh failed: reported, not swallowed.
      expect(b.state.failure, isA<NetworkFailure>());
    },
  );

  group('prices', () {
    StockTransaction held(String symbol) => StockTransaction(
      id: symbol,
      symbol: symbol,
      shares: 100,
      price: Decimal.one,
      averageCost: Decimal.one,
      type: StockTransactionType.buy,
      date: date,
      accountId: '',
      totalWithFees: Money.parse('100', Currency.php),
    );
    StockData close(String symbol, String price) => StockData(
      symbol: symbol,
      latestPrice: Decimal.parse(price),
      timestamp: date,
      isLastClose: true,
    );
    final ten = Decimal.fromInt(10);

    blocTest<StocksBloc, StocksState>(
      "holdings take today's prices from one request",
      setUp: () =>
          when(repo.getMarketBoard).thenAnswer((_) async => sampleBoard),
      build: () => StocksBloc(repo),
      seed: () => StocksState(
        portfolioTransactions: [held('ICT'), held('COL')],
        latestPrices: {'ICT': Decimal.fromInt(8)},
      ),
      act: (b) => b.add(const RefreshPortfolioPrices()),
      verify: (b) {
        expect(b.state.latestPrices, {'ICT': ten, 'COL': ten});
        expect(b.state.failure, isNull);
        verify(repo.getMarketBoard).called(1);
        verifyNever(() => repo.getLastClose(any()));
      },
    );

    blocTest<StocksBloc, StocksState>(
      'a stock missing from the board takes its last close',
      setUp: () {
        when(repo.getMarketBoard).thenAnswer((_) async => sampleBoard);
        when(() => repo.getLastClose('OLD'))
            .thenAnswer((_) async => close('OLD', '2.5'));
      },
      build: () => StocksBloc(repo),
      seed: () =>
          StocksState(portfolioTransactions: [held('ICT'), held('OLD')]),
      act: (b) => b.add(const RefreshPortfolioPrices()),
      verify: (b) {
        expect(b.state.latestPrices, {'ICT': ten, 'OLD': Decimal.parse('2.5')});
        expect(b.state.failure, isNull);
      },
    );

    blocTest<StocksBloc, StocksState>(
      'without the board, shown prices stay, others take the last close, '
      'and the user is told',
      setUp: () {
        when(repo.getMarketBoard).thenThrow(const NetworkFailure());
        when(() => repo.getLastClose('COL'))
            .thenAnswer((_) async => close('COL', '1.2'));
      },
      build: () => StocksBloc(repo),
      seed: () => StocksState(
        portfolioTransactions: [held('ICT'), held('COL')],
        latestPrices: {'ICT': ten},
      ),
      act: (b) => b.add(const RefreshPortfolioPrices()),
      verify: (b) {
        expect(b.state.latestPrices, {'ICT': ten, 'COL': Decimal.parse('1.2')});
        expect(b.state.failure, isA<ServiceFailure>());
        verifyNever(() => repo.getLastClose('ICT'));
      },
    );

    blocTest<StocksBloc, StocksState>(
      "a looked-up symbol shows today's price",
      setUp: () =>
          when(repo.getMarketBoard).thenAnswer((_) async => sampleBoard),
      build: () => StocksBloc(repo),
      act: (b) => b.add(const GetStockPrice('ICT')),
      verify: (b) {
        expect(b.state.currentStock?.latestPrice, ten);
        expect(b.state.currentStock?.isLastClose, isFalse);
      },
    );

    blocTest<StocksBloc, StocksState>(
      'a look-up without the board is marked as the last close',
      setUp: () {
        when(repo.getMarketBoard).thenThrow(const NetworkFailure());
        when(() => repo.getLastClose('ICT'))
            .thenAnswer((_) async => close('ICT', '9'));
      },
      build: () => StocksBloc(repo),
      act: (b) => b.add(const GetStockPrice('ICT')),
      verify: (b) {
        expect(b.state.currentStock?.isLastClose, isTrue);
        expect(b.state.failure, isNull);
      },
    );
  });
}
