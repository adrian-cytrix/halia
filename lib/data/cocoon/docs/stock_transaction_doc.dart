import 'dart:typed_data';

import 'package:cocoon/cocoon.dart';

import '../../../domain/models/stock_transaction.dart';

part 'stock_transaction_doc.cocoon.dart';

@Collection('stock_transactions')
@Index(['-occurredAt'])
@Index(['symbol', '-occurredAt'])
class StockTransactionDoc {
  const StockTransactionDoc({
    required this.symbol,
    required this.shares,
    required this.priceMinor,
    required this.averageCostMinor,
    required this.totalWithFeesMinor,
    this.currency = 'PHP',
    this.type = StockTransactionType.buy,
    this.accountId = '',
    required this.occurredAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String symbol;
  @Mirrored()
  final int shares;

  /// Per-share price at the fixed price scale 12 (`kPriceScale`; 4 before `WidenPriceScale`).
  final int priceMinor;

  /// Per-share average cost at the fixed price scale 12 (`kPriceScale`; 4 before `WidenPriceScale`).
  final int averageCostMinor;

  /// Fee-inclusive total at the currency scale.
  @Mirrored()
  final int totalWithFeesMinor;

  /// ISO 4217; always PHP for PSE trades.
  final String currency;
  final StockTransactionType type;
  final String accountId;

  /// UTC instant.
  final DateTime occurredAt;
  final DateTime createdAt;
  final DateTime updatedAt;
}
