import 'package:equatable/equatable.dart';

import '../money/money.dart';

class StockData extends Equatable {
  const StockData({
    required this.symbol,
    required this.latestPrice,
    required this.timestamp,
    this.isLastClose = false,
  });

  final String symbol;

  /// Latest per-share price in PHP at [kPriceScale].
  final Decimal latestPrice;
  final DateTime timestamp;

  /// The last daily close, because today's price wasn't available.
  final bool isLastClose;

  @override
  List<Object?> get props => [symbol, latestPrice, timestamp, isLastClose];
}
