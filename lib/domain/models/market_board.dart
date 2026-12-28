import 'package:equatable/equatable.dart';

import '../money/money.dart';

/// PSE sectors, in the exchange's own order.
enum MarketSector {
  financials('Financials'),
  holding('Holding firms'),
  industrial('Industrial'),
  mining('Mining & oil'),
  property('Property'),
  services('Services'),

  /// Small and medium enterprises, ETFs and anything the service files
  /// under no main sector.
  other('SME & others');

  const MarketSector(this.label);

  final String label;
}

/// One stock's last price and today's trading.
class MarketQuote extends Equatable {
  const MarketQuote({
    required this.symbol,
    required this.sector,
    required this.price,
    required this.change,
    required this.volume,
    required this.turnover,
    this.inIndex = false,
  });

  final String symbol;
  final MarketSector sector;
  final Decimal price;

  /// Price change from the previous close.
  final Decimal change;

  /// Shares traded today.
  final int volume;

  /// Pesos traded today.
  final Decimal turnover;

  /// One of the PSEi's 30 stocks.
  final bool inIndex;

  bool get traded => volume > 0;

  /// [change] over the previous close, in percent. Display only.
  double get changePercent {
    final previous = price - change;
    if (previous <= Decimal.zero) return 0;
    return change.toDouble() / previous.toDouble() * 100;
  }

  @override
  List<Object?> get props => [
    symbol,
    sector,
    price,
    change,
    volume,
    turnover,
    inIndex,
  ];
}

/// How many stocks rose, fell or held today. Stocks that didn't trade are
/// counted apart, as the exchange does.
class MarketBreadth extends Equatable {
  const MarketBreadth({
    required this.advances,
    required this.declines,
    required this.unchanged,
    required this.untraded,
  });

  factory MarketBreadth.of(Iterable<MarketQuote> quotes) {
    var up = 0, down = 0, flat = 0, idle = 0;
    for (final q in quotes) {
      if (!q.traded) {
        idle++;
      } else if (q.change > Decimal.zero) {
        up++;
      } else if (q.change < Decimal.zero) {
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

  final int advances;
  final int declines;
  final int unchanged;
  final int untraded;

  int get traded => advances + declines + unchanged;

  /// Advances per decline; null when nothing fell.
  double? get ratio => declines == 0 ? null : advances / declines;

  @override
  List<Object?> get props => [advances, declines, unchanged, untraded];
}

/// Every listed stock at one moment.
class MarketBoard extends Equatable {
  const MarketBoard({
    required this.status,
    required this.quotes,
    required this.fetchedAt,
  });

  /// The market's phase as the service words it: "Open", "Pre-Close",
  /// "Close", "Halted".
  final String status;
  final List<MarketQuote> quotes;
  final DateTime fetchedAt;

  /// Today's last price per symbol. Stocks that haven't traded yet carry
  /// their previous close.
  Map<String, Decimal> get prices => {
    for (final q in quotes) q.symbol: q.price,
  };

  bool get isOpen => status.toLowerCase() == 'open';

  String get statusLabel => switch (status.toLowerCase()) {
    'open' => 'Market open',
    'close' || 'closed' || '' => 'Market closed',
    _ => 'Market: $status',
  };

  @override
  List<Object?> get props => [status, quotes, fetchedAt];
}
