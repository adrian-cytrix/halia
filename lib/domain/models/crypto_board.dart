import 'package:equatable/equatable.dart';

import '../money/money.dart';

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
