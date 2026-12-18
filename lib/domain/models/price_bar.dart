import 'package:equatable/equatable.dart';

import '../money/money.dart';

/// One trading day of a stock: open, high, low and close in PHP at
/// [kPriceScale], and the shares traded. Market data, never stored.
class PriceBar extends Equatable {
  const PriceBar({
    required this.day,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
    this.volume = 0,
  });

  /// The trading day (local date, time dropped).
  final DateTime day;
  final Decimal open;
  final Decimal high;
  final Decimal low;
  final Decimal close;
  final int volume;

  /// Closed at or above the open (drawn as a white body).
  bool get isUp => close >= open;

  @override
  List<Object?> get props => [day, open, high, low, close, volume];
}
