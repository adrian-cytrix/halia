import 'package:cocoon/cocoon.dart';

import '../../domain/models/stock_transaction.dart';
import '../../domain/money/money.dart';
import '../cocoon/docs/stock_transaction_doc.dart';

extension StockTransactionDocToDomain on DocSnapshot<StockTransactionDoc> {
  StockTransaction toDomain() => StockTransaction(
    id: id,
    symbol: data.symbol,
    shares: data.shares,
    price: MoneyCodec.decode(data.priceMinor, scale: kPriceScale),
    averageCost: MoneyCodec.decode(data.averageCostMinor, scale: kPriceScale),
    type: data.type,
    date: data.occurredAt.toLocal(),
    accountId: data.accountId,
    totalWithFees: Money.fromMinor(
      data.totalWithFeesMinor,
      Currency.of(data.currency),
    ),
  );
}

extension StockTransactionToDoc on StockTransaction {
  StockTransactionDoc toDoc({required DateTime now, DateTime? createdAt}) =>
      StockTransactionDoc(
        symbol: symbol,
        shares: shares,
        priceMinor: MoneyCodec.encode(price, scale: kPriceScale),
        averageCostMinor: MoneyCodec.encode(averageCost, scale: kPriceScale),
        totalWithFeesMinor: totalWithFees.minor,
        currency: totalWithFees.currency.code,
        type: type,
        accountId: accountId,
        occurredAt: date.toUtc(),
        createdAt: (createdAt ?? now).toUtc(),
        updatedAt: now.toUtc(),
      );
}
