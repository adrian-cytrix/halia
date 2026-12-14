import 'package:cocoon/cocoon.dart';

import '../docs/docs.dart';

/// One-time fix-up: stock prices and average costs were stored with 4
/// decimals; they are stored with 12 now (`kPriceScale`). Each saved trade's
/// price and average cost are rescaled (×10⁸), so their values don't change.
abstract final class WidenPriceScale {
  static const doneFlag = 'price_scale_12';
  static const _factor = 100000000; // 10^(12 - 4)

  static Future<void> runOnce(Cocoon db) async {
    if (await db.prefs.getBool(doneFlag) ?? false) return;
    final batch = db.batch();
    for (final s in (await db.collection(stock_transactions).get()).docs) {
      final d = s.data;
      batch.set(
        s.ref,
        StockTransactionDoc(
          symbol: d.symbol,
          shares: d.shares,
          priceMinor: d.priceMinor * _factor,
          averageCostMinor: d.averageCostMinor * _factor,
          totalWithFeesMinor: d.totalWithFeesMinor,
          currency: d.currency,
          type: d.type,
          accountId: d.accountId,
          occurredAt: d.occurredAt,
          createdAt: d.createdAt,
          updatedAt: d.updatedAt,
        ),
      );
    }
    await batch.commit();
    await db.prefs.setBool(doneFlag, true);
  }
}
