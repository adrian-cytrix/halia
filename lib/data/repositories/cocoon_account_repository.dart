import 'package:cocoon/cocoon.dart';
import 'package:injectable/injectable.dart';
import 'package:uuid/uuid.dart';

import '../../domain/clock.dart';
import '../../domain/failures.dart';
import '../../domain/models/account.dart';
import '../../domain/models/transfer.dart';
import '../../domain/money/money.dart';
import '../../domain/repositories/account_repository.dart';
import '../cocoon/docs/account_doc.dart';
import '../cocoon/docs/cleared_entry_doc.dart';
import '../cocoon/docs/reconciliation_doc.dart';
import '../cocoon/docs/savings_challenge_doc.dart';
import '../cocoon/docs/savings_tick_doc.dart';
import '../cocoon/docs/transfer_doc.dart';
import '../core/storage_guard.dart';
import '../mappers/account_mapper.dart';
import '../mappers/date_mapping.dart';
import '../mappers/savings_mapper.dart';
import '../mappers/transfer_mapper.dart';
import 'transfer_moves.dart';

@Scope('session')
@LazySingleton(as: AccountRepository)
final class CocoonAccountRepository implements AccountRepository {
  CocoonAccountRepository(this._db, this._clock);

  final Cocoon _db;
  final Clock _clock;

  CollectionRef<AccountDoc> get _accounts => _db.collection(accounts);
  CollectionRef<TransferDoc> get _transfers => _db.collection(transfers);
  CollectionRef<SavingsTickDoc> get _savingsTicks =>
      _db.collection(savings_ticks);

  @override
  Stream<List<Account>> watchAccounts() => _accounts
      .orderBy(AccountDoc$.name)
      .watch()
      .map((page) => [for (final s in page.docs) s.toDomain()])
      .guarded('watchAccounts');

  @override
  Future<void> addAccount(Account account) => guardStorage(
    'addAccount',
    () => _accounts.doc(account.id).set(account.toDoc(now: _clock.now())),
  );

  @override
  Future<void> updateAccount(Account account) => guardStorage(
    'updateAccount',
    () => _db.runTransaction((tx) async {
      final ref = _accounts.doc(account.id);
      final current = await tx.get(ref);
      if (current == null) throw const NotFoundFailure('account');
      if (current.data.currency != account.currency.code) {
        throw const ValidationFailure(
          "An account's currency can't be changed.",
        );
      }
      await tx.set(
        ref,
        account.toDoc(now: _clock.now(), createdAt: current.data.createdAt),
      );
    }),
  );

  @override
  Future<void> deleteAccount(String accountId) =>
      guardStorage('deleteAccount', () async {
        // Its reconciliations mean nothing without it. Records stay.
        final statements = await _db
            .collection(reconciliations)
            .where(ReconciliationDoc$.accountId.isEqualTo(accountId))
            .get();
        final ticks = await _db
            .collection(cleared_entries)
            .where(ClearedEntryDoc$.accountId.isEqualTo(accountId))
            .get();
        final batch = _db.batch();
        for (final s in statements.docs) {
          batch.delete(s.ref);
        }
        for (final s in ticks.docs) {
          batch.delete(s.ref);
        }
        batch.delete(_accounts.doc(accountId));
        await batch.commit();
      });

  @override
  Future<void> transfer({
    required String fromId,
    required String toId,
    required Money amount,
    DateTime? date,
    String note = '',
  }) {
    if (fromId == toId) {
      throw const ValidationFailure('Cannot transfer to the same account.');
    }
    if (!amount.isPositive) {
      throw const ValidationFailure('Enter an amount greater than zero.');
    }
    return guardStorage('transfer', () async {
      final now = _clock.now().toUtc();
      final record = Transfer(
        id: const Uuid().v4(),
        fromAccountId: fromId,
        toAccountId: toId,
        amount: amount,
        date: date ?? now,
        note: note.trim(),
      );
      final ticks = await _ticksFor(record, now);
      await _db.runTransaction((tx) async {
        await recordTransfer(_db, tx, record, now: now);
        for (final (ref, tick) in ticks) {
          if (await tx.get(ref) == null) await tx.set(ref, tick);
        }
      });
    });
  }

  /// The ipon boxes that [t] fills, in the oldest challenge kept in its
  /// receiving account that has any. Only one: the money is counted once.
  Future<List<(DocRef<SavingsTickDoc>, SavingsTickDoc)>> _ticksFor(
    Transfer t,
    DateTime now,
  ) async {
    final found = await _db
        .collection(savings_challenges)
        .orderBy(SavingsChallengeDoc$.startOn, descending: true)
        .get();
    for (final snap in found.docs.reversed) {
      if (snap.data.toAccountId != t.toAccountId) continue;
      final ticked = await _savingsTicks
          .where(SavingsTickDoc$.challengeId.isEqualTo(snap.id))
          .get();
      final c = snap.toDomain({
        for (final s in ticked.docs) s.data.slot: s.data.toDomain(),
      });
      final slots = c.coveredBy(t.amount, t.date.toLocal());
      if (slots.isEmpty) continue;
      return [
        for (final slot in slots)
          (
            _savingsTicks.doc('${c.id}-$slot'),
            SavingsTickDoc(
              challengeId: c.id,
              slot: slot,
              amountMinor: c.planned(slot).minor,
              currency: c.currency.code,
              transferId: t.id,
              createdAt: now,
            ),
          ),
      ];
    }
    return const [];
  }

  @override
  Stream<List<Transfer>> watchTransfers() => _transfers
      .orderBy(TransferDoc$.occurredAt, descending: true)
      .watch()
      .map((page) => [for (final s in page.docs) s.toDomain()])
      .guarded('watchTransfers');

  @override
  Future<void> updateTransferDetails(
    String transferId, {
    required DateTime date,
    required String note,
  }) => guardStorage(
    'updateTransferDetails',
    () => _db.runTransaction((tx) async {
      final ref = _transfers.doc(transferId);
      final t = await tx.get(ref);
      if (t == null) throw const NotFoundFailure('transfer');
      await tx.set(
        ref,
        t.data.copyWith(
          occurredAt: date.toUtc(),
          occurredOn: localYyyymmdd(date),
          note: note.trim(),
          updatedAt: _clock.now().toUtc(),
        ),
      );
    }),
  );

  @override
  Future<void> deleteTransfer(String transferId) =>
      guardStorage('deleteTransfer', () async {
        final ticked = await _savingsTicks
            .where(SavingsTickDoc$.transferId.isEqualTo(transferId))
            .get();
        await _db.runTransaction((tx) async {
          final ref = _transfers.doc(transferId);
          final t = await tx.get(ref);
          if (t == null) throw const NotFoundFailure('transfer');
          if (transferId.startsWith(Transfer.recoveredPrefix)) {
            await tx.delete(ref);
            return;
          }
          await undoTransfer(_db, tx, t, now: _clock.now().toUtc());
          // Its boxes in an ipon challenge open again.
          for (final s in ticked.docs) {
            await tx.delete(s.ref);
          }
          if (transferId.startsWith(Transfer.savingsPrefix)) {
            await tx.delete(
              _savingsTicks.doc(
                transferId.substring(Transfer.savingsPrefix.length),
              ),
            );
          }
        });
      });
}
