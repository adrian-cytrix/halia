import 'package:equatable/equatable.dart';

import '../money/money.dart';

enum StockTransactionType { buy, sell }

class StockTransaction extends Equatable {
  const StockTransaction({
    required this.id,
    required this.symbol,
    required this.shares,
    required this.price,
    required this.averageCost,
    required this.type,
    required this.date,
    required this.accountId,
    required this.totalWithFees,
  });

  final String id;
  final String symbol;
  final int shares;

  /// Per-share price at [kPriceScale].
  final Decimal price;

  /// Per-share average cost at [kPriceScale].
  final Decimal averageCost;
  final StockTransactionType type;
  final DateTime date;

  /// Debited for a buy, credited for a sell.
  final String accountId;

  /// Fee-inclusive total: total cost for buys, net proceeds for sells.
  final Money totalWithFees;

  bool get isBuy => type == StockTransactionType.buy;

  StockTransaction copyWith({
    String? id,
    String? symbol,
    int? shares,
    Decimal? price,
    Decimal? averageCost,
    StockTransactionType? type,
    DateTime? date,
    String? accountId,
    Money? totalWithFees,
  }) {
    return StockTransaction(
      id: id ?? this.id,
      symbol: symbol ?? this.symbol,
      shares: shares ?? this.shares,
      price: price ?? this.price,
      averageCost: averageCost ?? this.averageCost,
      type: type ?? this.type,
      date: date ?? this.date,
      accountId: accountId ?? this.accountId,
      totalWithFees: totalWithFees ?? this.totalWithFees,
    );
  }

  @override
  List<Object?> get props => [
    id,
    symbol,
    shares,
    price,
    averageCost,
    type,
    date,
    accountId,
    totalWithFees,
  ];
}
