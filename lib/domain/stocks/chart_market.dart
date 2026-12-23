import 'dart:math' as math;

import '../money/money.dart';
import 'market_profile.dart' show pseTickSize;

/// The market a chart's prices come from, and what differs between them.
enum ChartMarket {
  /// Philippine Stock Exchange shares, in pesos; weekdays only.
  pse(source: 'PSE', tradesDaily: false, intraday: false, maxDecimals: 4),

  /// Bitget spot pairs, in USDT; trades every day of the week.
  crypto(source: 'Bitget', tradesDaily: true, intraday: true, maxDecimals: 10);

  const ChartMarket({
    required this.source,
    required this.tradesDaily,
    required this.intraday,
    required this.maxDecimals,
  });

  /// Who the prices come from, as shown to the user.
  final String source;

  /// Trades on weekends too.
  final bool tradesDaily;

  /// Has candles shorter than a day.
  final bool intraday;

  /// The most decimals a price on the chart shows.
  final int maxDecimals;

  /// The price step a TPO row is built from at [price].
  Decimal tickSize(Decimal price) => switch (this) {
    ChartMarket.pse => pseTickSize(price),
    ChartMarket.crypto => cryptoTickSize(price),
  };
}

/// A price step for a coin at [price]: its fourth significant digit, so 10
/// at 97,000 and 0.000000001 at 0.0000085. Each pair on an exchange has its
/// own, much finer, step; this one keeps TPO rows readable at any price.
Decimal cryptoTickSize(Decimal price) {
  if (price <= Decimal.zero) return Decimal.one.shift(-kPriceScale);
  final magnitude = (math.log(price.toDouble()) / math.ln10).floor();
  return Decimal.one.shift(math.max(magnitude - 3, -kPriceScale));
}
