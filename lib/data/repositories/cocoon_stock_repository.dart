import 'package:cocoon/cocoon.dart';
import 'package:injectable/injectable.dart';

import '../../domain/clock.dart';
import '../../domain/failures.dart';
import '../../domain/models/market_board.dart';
import '../../domain/models/market_mover.dart';
import '../../domain/models/price_bar.dart';
import '../../domain/models/stock_data.dart';
import '../../domain/models/stock_transaction.dart';
import '../../domain/repositories/stock_repository.dart';
import '../cocoon/docs/stock_transaction_doc.dart';
import '../core/dragonfi_client.dart';
import '../core/philstocks_client.dart';
import '../core/storage_guard.dart';
import '../mappers/stock_transaction_mapper.dart';
import 'balance_adjust.dart';

@Scope('session')
@LazySingleton(as: StockRepository)
final class CocoonStockRepository implements StockRepository {
  CocoonStockRepository(this._db, this._clock, this._market, this._board);

  final Cocoon _db;
  final Clock _clock;
  final DragonFiClient _market;
  final PhilstocksClient _board;

  CollectionRef<StockTransactionDoc> get _trades =>
      _db.collection(stock_transactions);

  @override
  Future<StockData> getLatestPrice(String symbol) =>
      _market.latestPrice(symbol);

  @override
  Future<List<PriceBar>> getDailyBars(String symbol) =>
      _market.dailyBars(symbol);

  @override
  Future<MarketMoversData> getMarketMovers() => _market.marketMovers();

  @override
  Future<MarketBoard> getMarketBoard() => _board.board(now: _clock.now());

  @override
  Stream<List<StockTransaction>> watchTransactions() => _trades
      .orderBy(StockTransactionDoc$.occurredAt, descending: true)
      .watch()
      .map((page) => [for (final s in page.docs) s.toDomain()])
      .guarded('watchTransactions');

  @override
  Future<void> recordTrade(StockTransaction trade) async {
    _validate(trade);
    return guardStorage(
      'recordTrade',
      () => _db.runTransaction((tx) async {
        final now = _clock.now();
        await _move(tx, trade, now: now);
        await tx.set(_trades.doc(trade.id), trade.toDoc(now: now));
      }),
    );
  }

  @override
  Future<void> updateTrade(StockTransaction trade) async {
    _validate(trade);
    return guardStorage(
      'updateTrade',
      () => _db.runTransaction((tx) async {
        final now = _clock.now();
        final ref = _trades.doc(trade.id);
        final old = await tx.get(ref);
        if (old == null) throw const NotFoundFailure('trade');
        await _move(tx, old.toDomain(), now: now, undo: true);
        await _move(tx, trade, now: now);
        await tx.set(ref, trade.toDoc(now: now, createdAt: old.data.createdAt));
      }),
    );
  }

  @override
  Future<void> deleteTrade(String id) => guardStorage(
    'deleteTrade',
    () => _db.runTransaction((tx) async {
      final ref = _trades.doc(id);
      final old = await tx.get(ref);
      if (old == null) throw const NotFoundFailure('trade');
      await _move(tx, old.toDomain(), now: _clock.now(), undo: true);
      await tx.delete(ref);
    }),
  );

  static void _validate(StockTransaction trade) {
    if (trade.shares <= 0) {
      throw const ValidationFailure('Enter a positive number of shares.');
    }
  }

  /// Debits a buy's total from (or credits a sell's proceeds to) its account;
  /// [undo] reverses that. Trades for shares already owned move nothing.
  Future<void> _move(
    CocoonTransaction tx,
    StockTransaction trade, {
    required DateTime now,
    bool undo = false,
  }) async {
    if (trade.accountId.isEmpty) return;
    final total = trade.totalWithFees;
    final delta = trade.isBuy ? -total.minor : total.minor;
    await adjustBalance(
      _db,
      tx,
      accountId: trade.accountId,
      deltaMinor: undo ? -delta : delta,
      currency: total.currency.code,
      now: now,
      required: !undo,
    );
  }
}
