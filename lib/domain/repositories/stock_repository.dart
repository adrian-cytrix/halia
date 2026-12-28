import '../models/market_board.dart';
import '../models/market_mover.dart';
import '../models/price_bar.dart';
import '../models/stock_data.dart';
import '../models/stock_transaction.dart';

abstract class StockRepository {
  /// [symbol]'s most recent daily close. The daily prices can be days
  /// behind while the market is open, so use [getMarketBoard] for today's.
  Future<StockData> getLastClose(String symbol);

  /// Daily open/high/low/close for [symbol], oldest first, from the
  /// market data service. Not stored.
  Future<List<PriceBar>> getDailyBars(String symbol);

  /// Every trade, newest first.
  Stream<List<StockTransaction>> watchTransactions();

  /// Saves [trade] and, when it names an account, debits (buy) or credits
  /// (sell) its fee-inclusive total in the same transaction.
  Future<void> recordTrade(StockTransaction trade);

  /// Replaces the trade with [trade]'s id: undoes the old trade's account
  /// movement and applies the new one, in one transaction.
  Future<void> updateTrade(StockTransaction trade);

  /// Deletes a trade and undoes its account movement.
  Future<void> deleteTrade(String id);

  Future<MarketMoversData> getMarketMovers();

  /// Today's price and trading for every listed stock. Not stored.
  Future<MarketBoard> getMarketBoard();
}
