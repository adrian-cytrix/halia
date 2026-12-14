import 'package:equatable/equatable.dart';

import '../../../domain/money/money.dart';

sealed class StocksEvent extends Equatable {
  const StocksEvent();

  @override
  List<Object?> get props => [];
}

/// Watches the trade history (and refreshes prices on each change).
final class LoadPortfolio extends StocksEvent {
  const LoadPortfolio();
}

final class GetStockPrice extends StocksEvent {
  const GetStockPrice(this.symbol);

  final String symbol;

  @override
  List<Object?> get props => [symbol];
}

final class RefreshPortfolioPrices extends StocksEvent {
  const RefreshPortfolioPrices();
}

final class LoadMarketMovers extends StocksEvent {
  const LoadMarketMovers();
}

/// Records a trade. The bloc computes fees and the fee-inclusive total; the
/// repository records the trade and moves the account balance in one
/// transaction.
final class ExecuteStockTrade extends StocksEvent {
  const ExecuteStockTrade({
    required this.id,
    required this.symbol,
    required this.shares,
    required this.price,
    required this.isBuy,
    required this.accountId,
    required this.date,
    this.existingHolding = false,
    this.replacesExisting = false,
    this.stockDividend = false,
    this.total,
  });

  final String id;
  final String symbol;
  final int shares;

  /// Per-share price at most [kPriceScale] decimals.
  final Decimal price;
  final bool isBuy;
  final String accountId;
  final DateTime date;

  /// Shares the user already owned before using the app: [price] is their
  /// fee-inclusive average cost, no fees are added and no account moves.
  final bool existingHolding;

  /// Edits the saved trade with [id] instead of recording a new one.
  final bool replacesExisting;

  /// Free shares from a stock dividend: no cost and no cash, so the average
  /// cost per share goes down.
  final bool stockDividend;

  /// The exact fee-inclusive total from the broker, used instead of the
  /// computed one when set.
  final Money? total;

  @override
  List<Object?> get props => [
    id,
    symbol,
    shares,
    price,
    isBuy,
    accountId,
    date,
    existingHolding,
    replacesExisting,
    stockDividend,
    total,
  ];
}

/// Deletes a trade and undoes its account movement.
final class DeleteStockTrade extends StocksEvent {
  const DeleteStockTrade(this.id);

  final String id;

  @override
  List<Object?> get props => [id];
}
