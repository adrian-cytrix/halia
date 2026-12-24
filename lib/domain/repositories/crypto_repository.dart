import '../models/crypto_board.dart';
import '../models/crypto_live.dart';
import '../models/price_bar.dart';
import '../stocks/weekly_bars.dart';

/// Crypto market data. Nothing is stored.
abstract class CryptoRepository {
  /// Every coin's price in USDT and its last 24 hours.
  Future<CryptoBoard> getBoard();

  /// Daily open/high/low/close in USDT for the pair [symbol], oldest
  /// first. Days run midnight to midnight UTC.
  Future<List<PriceBar>> getDailyBars(String symbol);

  /// The latest bars of [size], one the market sends that is shorter than a
  /// day ([BarSize.source]), for the pair [symbol], oldest first: about
  /// 3,000, or the last 15 minutes of 1-second ones.
  Future<List<PriceBar>> getIntradayBars(String symbol, BarSize size);

  /// Live candles of [symbol] while listened to: its daily one, and its
  /// [intraday] ones when given. Never ends or fails by itself: a dropped
  /// connection is reported as a [CryptoLiveStatus] and tried again.
  Stream<CryptoLive> watch(String symbol, {Set<BarSize> intraday = const {}});
}
