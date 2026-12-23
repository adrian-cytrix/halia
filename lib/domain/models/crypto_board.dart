import 'package:equatable/equatable.dart';

import '../money/money.dart';
import 'market_board.dart';

/// One coin's last price against USDT and its last 24 hours. Market data,
/// never stored.
class CryptoQuote extends Equatable {
  const CryptoQuote({
    required this.symbol,
    required this.price,
    required this.changePercent,
    required this.turnover,
    this.name = '',
  });

  /// What every listed coin is priced in.
  static const quoteCoin = 'USDT';

  /// Coins made to stay at one dollar. Their price hardly moves, so a map
  /// of price moves leaves them out. Bitget doesn't mark them.
  static const _stablecoins = {
    'DAI',
    'FDUSD',
    'GHO',
    'PYUSD',
    'RLUSD',
    'TUSD',
    'U',
    'USAT',
    'USD1',
    'USDC',
    'USDE',
    'USDGO',
    'USDP',
    'USDS',
  };

  /// The trading pair, e.g. `BTCUSDT`.
  final String symbol;

  /// The coin's full name, e.g. `Bitcoin`; empty when unknown.
  final String name;

  /// Last price in USDT.
  final Decimal price;

  /// Change over the last 24 hours, in percent. Display only.
  final double changePercent;

  /// USDT traded in the last 24 hours.
  final Decimal turnover;

  /// The coin itself, e.g. `BTC`.
  String get coin => coinOf(symbol);

  bool get isStablecoin => _stablecoins.contains(coin);

  /// Bitcoin or Ether, which together are most of what trades.
  bool get isMajor => coin == 'BTC' || coin == 'ETH';

  /// The coin of a pair: `BTC` for `BTCUSDT`.
  static String coinOf(String symbol) =>
      symbol.length > quoteCoin.length && symbol.endsWith(quoteCoin)
      ? symbol.substring(0, symbol.length - quoteCoin.length)
      : symbol;

  @override
  List<Object?> get props => [symbol, name, price, changePercent, turnover];
}

/// Every coin with a USDT pair at one moment.
class CryptoBoard extends Equatable {
  const CryptoBoard({required this.quotes, required this.fetchedAt});

  final List<CryptoQuote> quotes;
  final DateTime fetchedAt;

  @override
  List<Object?> get props => [quotes, fetchedAt];
}

/// How many of [quotes] rose, fell or held over 24 hours.
MarketBreadth cryptoBreadth(Iterable<CryptoQuote> quotes) {
  var up = 0, down = 0, flat = 0, idle = 0;
  for (final q in quotes) {
    if (q.turnover <= Decimal.zero) {
      idle++;
    } else if (q.changePercent > 0) {
      up++;
    } else if (q.changePercent < 0) {
      down++;
    } else {
      flat++;
    }
  }
  return MarketBreadth(
    advances: up,
    declines: down,
    unchanged: flat,
    untraded: idle,
  );
}
