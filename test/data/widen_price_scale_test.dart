import 'package:flutter_test/flutter_test.dart';
import 'package:halia/data/cocoon/docs/docs.dart';
import 'package:halia/data/cocoon/fixups/widen_price_scale.dart';
import 'package:halia/data/core/dragonfi_client.dart';
import 'package:halia/data/core/philstocks_client.dart';
import 'package:halia/data/repositories/cocoon_stock_repository.dart';
import 'package:halia/domain/clock.dart';
import 'package:halia/domain/models/stock_transaction.dart';
import 'package:halia/domain/money/money.dart';
import 'package:http/http.dart' as http;

import 'cocoon_test_db.dart';

void main() {
  test('prices saved with 4 decimals keep their value, once', () async {
    final t = await TestDb.open();
    addTearDown(t.close);
    final at = DateTime.utc(2026, 11, 1);
    // As an older build stored it: ₱10.3304 at scale 4.
    await t.db
        .collection(stock_transactions)
        .doc('t1')
        .set(
          StockTransactionDoc(
            symbol: 'CNVRG',
            shares: 400,
            priceMinor: 103304,
            averageCostMinor: 103304,
            totalWithFeesMinor: 413215,
            occurredAt: at,
            createdAt: at,
            updatedAt: at,
          ),
        );
    await WidenPriceScale.runOnce(t.db);
    await WidenPriceScale.runOnce(t.db);
    final repo = CocoonStockRepository(
      t.db,
      const Clock(),
      DragonFiClient(http.Client()),
      PhilstocksClient(http.Client()),
    );
    final trade = (await repo.watchTransactions().first).single;
    expect(trade.price, Decimal.parse('10.3304'));
    expect(trade.averageCost, Decimal.parse('10.3304'));
    expect(trade.totalWithFees, Money.parse('4132.15', Currency.php));
    expect(trade.type, StockTransactionType.buy);
  });
}
