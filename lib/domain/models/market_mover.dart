import '../money/money.dart';

class MarketMover {
  MarketMover({
    required this.symbol,
    required this.name,
    required this.currentPrice,
    required this.changePrice,
    required this.changePercent,
  });

  /// Parses the DragonFi API payload.
  ///
  /// JSON numbers arrive as `num`, so `Decimal.parse(raw.toString())` is used
  /// here at the API boundary only. [changePercent] stays a `double` because
  /// it is a display-only ratio.
  factory MarketMover.fromJson(Map<String, dynamic> json) {
    return MarketMover(
      symbol: json['symbol'] as String? ?? '',
      name: json['nameOfStock'] as String? ?? '',
      currentPrice: parseApiPrice(json['dayCurrentPrice']),
      changePrice: parseApiPrice(json['dayChangePrice']),
      changePercent: (json['dayChangePricePercent'] as num? ?? 0).toDouble(),
    );
  }

  final String symbol;
  final String name;
  final Decimal currentPrice;
  final Decimal changePrice;
  final double changePercent;
}

/// API number → [Decimal] rounded to [kPriceScale].
Decimal parseApiPrice(Object? raw) {
  if (raw == null) return Decimal.zero;
  final parsed = Decimal.tryParse(raw.toString()) ?? Decimal.zero;
  return MoneyCodec.round(
    parsed,
    scale: kPriceScale,
    mode: MoneyRounding.halfEven,
  );
}

class MarketMoversData {
  MarketMoversData({
    required this.isMarketOpen,
    required this.lastTradeTime,
    required this.topGainers,
    required this.topLosers,
  });

  factory MarketMoversData.fromJson(Map<String, dynamic> json) {
    return MarketMoversData(
      isMarketOpen: json['isMarketOpen'] as bool? ?? false,
      lastTradeTime: json['lastTradeTime'] != null
          ? DateTime.parse(json['lastTradeTime'] as String)
          : DateTime.now(),
      topGainers:
          (json['topGainers'] as List<dynamic>?)
              ?.map((e) => MarketMover.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      topLosers:
          (json['topLosers'] as List<dynamic>?)
              ?.map((e) => MarketMover.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }

  final bool isMarketOpen;
  final DateTime lastTradeTime;
  final List<MarketMover> topGainers;
  final List<MarketMover> topLosers;
}
