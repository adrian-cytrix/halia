import 'package:cocoon/cocoon.dart';
import 'package:injectable/injectable.dart';
import 'package:uuid/uuid.dart';

import '../../domain/clock.dart';
import '../../domain/failures.dart';
import '../../domain/ledger/account_ledger.dart';
import '../../domain/models/reconciliation.dart';
import '../../domain/money/money.dart';
import '../../domain/repositories/reconciliation_repository.dart';
import '../cocoon/docs/account_doc.dart';
import '../cocoon/docs/cleared_entry_doc.dart';
import '../cocoon/docs/reconciliation_doc.dart';
import '../core/storage_guard.dart';
import '../mappers/date_mapping.dart';
import '../mappers/reconciliation_mapper.dart';
import 'balance_adjust.dart';

@Scope('session')
@LazySingleton(as: ReconciliationRepository)
final class CocoonReconciliationRepository implements ReconciliationRepository {
  CocoonReconciliationRepository(this._db, this._clock);

  final Cocoon _db;
  final Clock _clock;

  CollectionRef<ReconciliationDoc> get _all => _db.collection(reconciliations);
  CollectionRef<ClearedEntryDoc> get _cleared =>
      _db.collection(cleared_entries);

  CocoonQuery<ReconciliationDoc> _of(String accountId) => _all
      .where(ReconciliationDoc$.accountId.isEqualTo(accountId))
      .orderBy(ReconciliationDoc$.statementOn, descending: true);

  /// One tick per record and account: a transfer has one on each side.
  static String _clearedId(String accountId, LedgerEntry e) =>
      '$accountId-${e.kind.name}-${e.id}';

  @override
  Stream<List<Reconciliation>> watchReconciliations(String accountId) =>
      _of(accountId)
          .watch()
          .map((page) => [for (final s in page.docs) s.toDomain()])
          .guarded('watchReconciliations');

  @override
  Stream<List<ClearedEntry>> watchCleared(String accountId) => _cleared
      .where(ClearedEntryDoc$.accountId.isEqualTo(accountId))
      .watch()
      .map((page) => [for (final s in page.docs) s.toDomain()])
      .guarded('watchCleared');

  /// The reconciliation, if it is still open.
  Future<ReconciliationDoc> _openIn(CocoonTransaction tx, String id) async {
    final snap = await tx.get(_all.doc(id));
    if (snap == null) throw const NotFoundFailure('reconciliation');
    if (snap.data.finishedAt != null) {
      throw const ValidationFailure('This reconciliation is already finished.');
    }
    return snap.data;
  }

  /// A statement has to come after every finished one.
  Future<void> _checkDate(String accountId, int on, {String? except}) async {
    for (final s in (await _of(accountId).get()).docs) {
      if (s.id == except || s.data.finishedAt == null) continue;
      if (s.data.statementOn >= on) {
        throw const ValidationFailure(
          'This account is already reconciled past that date. Pick a later '
          'statement date.',
        );
      }
    }
  }

  @override
  Future<void> start({
    required String accountId,
    required DateTime statementDate,
    required Money endingBalance,
  }) => guardStorage('startReconciliation', () async {
    final on = localYyyymmdd(statementDate);
    await _checkDate(accountId, on);
    final before = await _of(accountId).get();
    if (before.docs.any((s) => s.data.finishedAt == null)) {
      throw const ValidationFailure(
        'This account already has a reconciliation in progress.',
      );
    }
    await _db.runTransaction((tx) async {
      final account = await tx.get(_db.collection(accounts).doc(accountId));
      if (account == null) throw const NotFoundFailure('account');
      _checkCurrency(account.data.currency, endingBalance);
      final now = _clock.now().toUtc();
      await tx.set(
        _all.doc(const Uuid().v4()),
        ReconciliationDoc(
          accountId: accountId,
          statementOn: on,
          endingMinor: endingBalance.minor,
          currency: endingBalance.currency.code,
          createdAt: now,
          updatedAt: now,
        ),
      );
    });
  });

  static void _checkCurrency(String code, Money amount) {
    if (amount.currency.code != code) {
      throw ValidationFailure('This account uses $code.');
    }
  }

  @override
  Future<void> updateStatement(
    String id, {
    required DateTime statementDate,
    required Money endingBalance,
  }) => guardStorage('updateStatement', () async {
    final on = localYyyymmdd(statementDate);
    final current = await _all.doc(id).get();
    if (current == null) throw const NotFoundFailure('reconciliation');
    await _checkDate(current.data.accountId, on, except: id);
    await _db.runTransaction((tx) async {
      final r = await _openIn(tx, id);
      _checkCurrency(r.currency, endingBalance);
      await tx.set(
        _all.doc(id),
        r.copyWith(
          statementOn: on,
          endingMinor: endingBalance.minor,
          updatedAt: _clock.now().toUtc(),
        ),
      );
    });
  });

  @override
  Future<void> setCleared(
    String id,
    List<LedgerEntry> entries, {
    required bool cleared,
  }) => guardStorage(
    'setCleared',
    () => _db.runTransaction((tx) async {
      final r = await _openIn(tx, id);
      final now = _clock.now();
      for (final e in entries) {
        final ref = _cleared.doc(_clearedId(r.accountId, e));
        final was = await tx.get(ref);
        // Never touch what a finished reconciliation holds.
        if (was != null && was.data.reconciliationId != id) continue;
        if (cleared) {
          await tx.set(
            ref,
            e.toClearedDoc(
              accountId: r.accountId,
              reconciliationId: id,
              now: now,
            ),
          );
        } else if (was != null) {
          await tx.delete(ref);
        }
      }
    }),
  );

  Future<List<DocSnapshot<ClearedEntryDoc>>> _ticksOf(String id) async =>
      (await _cleared
              .where(ClearedEntryDoc$.reconciliationId.isEqualTo(id))
              .get())
          .docs;

  @override
  Future<void> finish(
    String id, {
    required List<LedgerEntry> ticked,
    required Money adjustment,
  }) => guardStorage('finishReconciliation', () async {
    final ticks = await _ticksOf(id);
    await _db.runTransaction((tx) async {
      final r = await _openIn(tx, id);
      _checkCurrency(r.currency, adjustment);
      final now = _clock.now();
      final keep = {for (final e in ticked) _clearedId(r.accountId, e): e};
      // Ticks on records deleted or moved to another account since.
      for (final s in ticks) {
        if (!keep.containsKey(s.id)) await tx.delete(_cleared.doc(s.id));
      }
      for (final MapEntry(key: docId, value: e) in keep.entries) {
        await tx.set(
          _cleared.doc(docId),
          e.toClearedDoc(
            accountId: r.accountId,
            reconciliationId: id,
            now: now,
          ),
        );
      }
      if (!adjustment.isZero) {
        await adjustBalance(
          _db,
          tx,
          accountId: r.accountId,
          deltaMinor: adjustment.minor,
          currency: r.currency,
          now: now,
        );
      }
      await tx.set(
        _all.doc(id),
        r.copyWith(
          adjustmentMinor: adjustment.minor,
          finishedAt: () => now.toUtc(),
          updatedAt: now.toUtc(),
        ),
      );
    });
  });

  @override
  Future<void> discard(String id) =>
      guardStorage('discardReconciliation', () async {
        final ticks = await _ticksOf(id);
        await _db.runTransaction((tx) async {
          await _openIn(tx, id);
          for (final s in ticks) {
            await tx.delete(_cleared.doc(s.id));
          }
          await tx.delete(_all.doc(id));
        });
      });

  @override
  Future<void> reopen(String id) =>
      guardStorage('reopenReconciliation', () async {
        final current = await _all.doc(id).get();
        if (current == null) throw const NotFoundFailure('reconciliation');
        final all = await _of(current.data.accountId).get();
        if (all.docs.any((s) => s.data.finishedAt == null)) {
          throw const ValidationFailure(
            'Finish or discard the reconciliation in progress first.',
          );
        }
        if (all.docs.first.id != id) {
          throw const ValidationFailure(
            'Only the latest reconciliation can be reopened.',
          );
        }
        await _db.runTransaction((tx) async {
          final snap = await tx.get(_all.doc(id));
          if (snap == null) throw const NotFoundFailure('reconciliation');
          final r = snap.data;
          if (r.finishedAt == null) return;
          final now = _clock.now();
          if (r.adjustmentMinor != 0) {
            await adjustBalance(
              _db,
              tx,
              accountId: r.accountId,
              deltaMinor: -r.adjustmentMinor,
              currency: r.currency,
              now: now,
            );
          }
          await tx.set(
            _all.doc(id),
            r.copyWith(
              adjustmentMinor: 0,
              finishedAt: () => null,
              updatedAt: now.toUtc(),
            ),
          );
        });
      });
}
