import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../domain/failures.dart';
import '../../../domain/models/stock_data.dart';
import '../../../domain/models/stock_transaction.dart';
import '../../../domain/money/money.dart';
import '../../../domain/repositories/stock_repository.dart';
import '../../../domain/stocks/pse_fees.dart';
import 'stocks_event.dart';
import 'stocks_state.dart';

@Scope('session')
@injectable
class StocksBloc extends Bloc<StocksEvent, StocksState> {
  StocksBloc(this._repository) : super(StocksState()) {
    on<LoadPortfolio>(_onLoadPortfolio, transformer: restartable());
    on<GetStockPrice>(_onGetStockPrice, transformer: restartable());
    on<RefreshPortfolioPrices>(_onRefreshPrices, transformer: restartable());
    on<ExecuteStockTrade>(_onExecuteTrade, transformer: droppable());
    on<DeleteStockTrade>(_onDeleteTrade, transformer: droppable());
    on<LoadMarketMovers>(_onLoadMarketMovers, transformer: restartable());
  }

  final StockRepository _repository;

  Future<void> _onLoadPortfolio(
    LoadPortfolio event,
    Emitter<StocksState> emit,
  ) async {
    emit(state.copyWith(isLoading: true));
    await emit.forEach<List<StockTransaction>>(
      _repository.watchTransactions(),
      onData: (transactions) {
        add(const RefreshPortfolioPrices());
        return state.copyWith(
          isLoading: false,
          portfolioTransactions: transactions,
        );
      },
      onError: (e, _) =>
          state.copyWith(isLoading: false, failure: toFailure(e)),
    );
  }

  Future<void> _onGetStockPrice(
    GetStockPrice event,
    Emitter<StocksState> emit,
  ) async {
    emit(state.copyWith(isLoading: true));
    try {
      final data = await _lookUp(event.symbol);
      emit(
        state.copyWith(
          isLoading: false,
          currentStock: data,
          latestPrices: {...state.latestPrices, data.symbol: data.latestPrice},
        ),
      );
    } catch (e) {
      emit(state.copyWith(isLoading: false, failure: toFailure(e)));
    }
  }

  Future<void> _onRefreshPrices(
    RefreshPortfolioPrices event,
    Emitter<StocksState> emit,
  ) async {
    final symbols = state.portfolioHoldings.keys.toList();
    if (symbols.isEmpty) return;
    final updated = <String, Decimal>{};
    Failure? lastFailure;
    Map<String, Decimal>? today;
    try {
      today = (await _repository.getMarketBoard()).prices;
    } catch (_) {
      lastFailure = const ServiceFailure(
        "Couldn't load today's stock prices, so these may be older.",
      );
    }
    for (final symbol in symbols) {
      if (today?[symbol] case final price?) {
        updated[symbol] = price;
        continue;
      }
      // Without the board, a price already shown is at least as recent as
      // the last close.
      if (today == null && state.latestPrices.containsKey(symbol)) continue;
      try {
        updated[symbol] = (await _repository.getLastClose(symbol)).latestPrice;
      } catch (e) {
        // Keep the previous price for this symbol; report the failure once.
        lastFailure = toFailure(e);
      }
    }
    emit(
      state.copyWith(
        latestPrices: {...state.latestPrices, ...updated},
        failure: lastFailure,
      ),
    );
  }

  /// Today's price, or the last close (marked as such) when the board can't
  /// be reached or doesn't list [symbol].
  Future<StockData> _lookUp(String symbol) async {
    try {
      final board = await _repository.getMarketBoard();
      if (board.prices[symbol] case final price?) {
        return StockData(
          symbol: symbol,
          latestPrice: price,
          timestamp: board.fetchedAt,
        );
      }
    } on Failure {
      // The result says it is the last close; if that fails too, its
      // failure is shown.
    }
    return _repository.getLastClose(symbol);
  }

  Future<void> _onExecuteTrade(
    ExecuteStockTrade event,
    Emitter<StocksState> emit,
  ) async {
    emit(state.copyWith(isLoading: true));
    try {
      final fees = TradeFees.compute(
        shares: event.shares,
        price: event.price,
        isBuy: event.isBuy,
      );
      final opening = event.isBuy && event.existingHolding;
      final averageCost = event.isBuy
          ? event.price
          : state.averageCostBasis[event.symbol] ?? event.price;
      if (event.stockDividend) {
        final free = StockTransaction(
          id: event.id,
          symbol: event.symbol,
          shares: event.shares,
          price: Decimal.zero,
          averageCost: Decimal.zero,
          type: StockTransactionType.buy,
          date: event.date,
          accountId: '',
          totalWithFees: Money.zero(Currency.php),
        );
        await (event.replacesExisting
            ? _repository.updateTrade(free)
            : _repository.recordTrade(free));
        emit(state.copyWith(isLoading: false, tradeSeq: state.tradeSeq + 1));
        return;
      }
      final trade = StockTransaction(
        id: event.id,
        symbol: event.symbol,
        shares: event.shares,
        price: event.price,
        averageCost: averageCost,
        type: event.isBuy
            ? StockTransactionType.buy
            : StockTransactionType.sell,
        date: event.date,
        accountId: opening ? '' : event.accountId,
        totalWithFees: event.total != null
            ? event.total!
            : opening
            ? Money.rounded(
                event.price * Decimal.fromInt(event.shares),
                Currency.php,
              )
            : fees.total,
      );
      await (event.replacesExisting
          ? _repository.updateTrade(trade)
          : _repository.recordTrade(trade));
      emit(state.copyWith(isLoading: false, tradeSeq: state.tradeSeq + 1));
    } catch (e) {
      emit(state.copyWith(isLoading: false, failure: toFailure(e)));
    }
  }

  Future<void> _onDeleteTrade(
    DeleteStockTrade event,
    Emitter<StocksState> emit,
  ) async {
    try {
      await _repository.deleteTrade(event.id);
      emit(state.copyWith(tradeSeq: state.tradeSeq + 1));
    } catch (e) {
      emit(state.copyWith(failure: toFailure(e)));
    }
  }

  Future<void> _onLoadMarketMovers(
    LoadMarketMovers event,
    Emitter<StocksState> emit,
  ) async {
    emit(state.copyWith(marketMoversLoading: true));
    try {
      final data = await _repository.getMarketMovers();
      emit(state.copyWith(marketMovers: data, marketMoversLoading: false));
    } catch (e) {
      emit(
        state.copyWith(
          marketMoversLoading: false,
          marketMoversFailure: toFailure(e),
        ),
      );
    }
  }
}
