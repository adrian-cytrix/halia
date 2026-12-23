import '../models/crypto_board.dart';
import '../models/price_bar.dart';

/// Crypto market data. Nothing is stored.
abstract class CryptoRepository {
  /// Every coin's price in USDT and its last 24 hours.
  Future<CryptoBoard> getBoard();

  /// Daily open/high/low/close in USDT for the pair [symbol], oldest
  /// first. Days run midnight to midnight UTC.
  Future<List<PriceBar>> getDailyBars(String symbol);
}
