import '../models/market_mover.dart';
import '../models/stock_data.dart';
import '../models/stock_transaction.dart';

abstract class StockRepository {
  Future<StockData> getLatestPrice(String symbol);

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
}
