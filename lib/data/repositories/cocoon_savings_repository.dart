import 'package:cocoon/cocoon.dart';
import 'package:injectable/injectable.dart';

import '../../domain/clock.dart';
import '../../domain/failures.dart';
import '../../domain/models/savings_challenge.dart';
import '../../domain/models/transfer.dart';
import '../../domain/repositories/savings_repository.dart';
import '../cocoon/docs/account_doc.dart';
import '../cocoon/docs/savings_challenge_doc.dart';
import '../cocoon/docs/savings_tick_doc.dart';
import '../cocoon/docs/transfer_doc.dart';
import '../core/combine_latest.dart';
import '../core/storage_guard.dart';
import '../mappers/savings_mapper.dart';
import 'transfer_moves.dart';

@Scope('session')
@LazySingleton(as: SavingsRepository)
final class CocoonSavingsRepository implements SavingsRepository {
  CocoonSavingsRepository(this._db, this._clock);

  final Cocoon _db;
  final Clock _clock;

  CollectionRef<SavingsChallengeDoc> get _challenges =>
      _db.collection(savings_challenges);
  CollectionRef<SavingsTickDoc> get _ticks => _db.collection(savings_ticks);

  static String _tickId(String id, int slot) => '$id-$slot';

  @override
  Stream<List<SavingsChallenge>> watchChallenges() => combineLatest2(
    _challenges.orderBy(SavingsChallengeDoc$.startOn, descending: true).watch(),
    _ticks.orderBy(SavingsTickDoc$.createdAt).watch(),
    (challenges, ticks) {
      final byChallenge = <String, Map<int, SavingsTick>>{};
      for (final t in ticks.docs) {
        (byChallenge[t.data.challengeId] ??= {})[t.data.slot] = t.data
            .toDomain();
      }
      return [
        for (final c in challenges.docs)
          c.toDomain(byChallenge[c.id] ?? const {}),
      ];
    },
  ).guarded('watchChallenges');

  Future<List<DocSnapshot<SavingsTickDoc>>> _ticksOf(String id) async =>
      (await _ticks.where(SavingsTickDoc$.challengeId.isEqualTo(id)).get())
          .docs;

  static void _validate(SavingsChallenge c) {
    if (c.name.trim().isEmpty) {
      throw const ValidationFailure('Give the challenge a name.');
    }
    if (c.days < 1) {
      throw const ValidationFailure('The last day must be after the first.');
    }
    if (c.days > SavingsChallenge.maxDays) {
      throw const ValidationFailure('A challenge can last up to five years.');
    }
    if (c.slots < 1) {
      throw const ValidationFailure('No saving day falls between those dates.');
    }
    if (!c.amount.isPositive || !c.step.isPositive) {
      throw const ValidationFailure('Enter an amount greater than zero.');
    }
    if (c.fromAccountId.isEmpty != c.toAccountId.isEmpty) {
      throw const ValidationFailure('Choose both accounts.');
    }
    if (c.connected && c.fromAccountId == c.toAccountId) {
      throw const ValidationFailure('Choose two different accounts.');
    }
  }

  @override
  Future<void> saveChallenge(SavingsChallenge challenge) =>
      guardStorage('saveChallenge', () async {
        _validate(challenge);
        final started = (await _ticksOf(challenge.id)).isNotEmpty;
        await _db.runTransaction((tx) async {
          final ref = _challenges.doc(challenge.id);
          final old = await tx.get(ref);
          if (challenge.connected) {
            final pair = await tx.getAll([
              _db.collection(accounts).doc(challenge.fromAccountId),
              _db.collection(accounts).doc(challenge.toAccountId),
            ]);
            for (final a in pair) {
              if (a == null) throw const NotFoundFailure('account');
              if (a.data.currency != challenge.currency.code) {
                throw ValidationFailure(
                  'Both accounts must use ${challenge.currency.code}.',
                );
              }
            }
          }
          final now = _clock.now();
          final doc = challenge.toDoc(now: now, createdAt: old?.data.createdAt);
          if (started && old != null && !_samePlan(old.data, doc)) {
            throw const ValidationFailure(
              'The amounts and dates are fixed once a box is ticked.',
            );
          }
          await tx.set(ref, doc);
        });
      });

  static bool _samePlan(SavingsChallengeDoc a, SavingsChallengeDoc b) =>
      a.method == b.method &&
      a.currency == b.currency &&
      a.startOn == b.startOn &&
      a.endOn == b.endOn &&
      a.frequency == b.frequency &&
      // 0 is how schema v14 kept an amount of 1.
      (a.amountMinor == 0 || a.amountMinor == b.amountMinor) &&
      (a.stepMinor == 0 || a.stepMinor == b.stepMinor) &&
      a.seed == b.seed;

  @override
  Future<void> deleteChallenge(String id) =>
      guardStorage('deleteChallenge', () async {
        final batch = _db.batch();
        for (final t in await _ticksOf(id)) {
          batch.delete(t.ref);
        }
        batch.delete(_challenges.doc(id));
        await batch.commit();
      });

  @override
  Future<void> tick(String id, int slot) => guardStorage(
    'tickSavings',
    () => _db.runTransaction((tx) async {
      final snap = await tx.get(_challenges.doc(id));
      if (snap == null) throw const NotFoundFailure('challenge');
      final c = snap.toDomain();
      if (slot < 1 || slot > c.slots) {
        throw const ValidationFailure("That day isn't in the challenge.");
      }
      final tickId = _tickId(id, slot);
      final ref = _ticks.doc(tickId);
      if (await tx.get(ref) != null) return;
      final amount = c.planned(slot);
      final now = _clock.now();
      if (c.connected) {
        await recordTransfer(
          _db,
          tx,
          Transfer(
            id: '${Transfer.savingsPrefix}$tickId',
            fromAccountId: c.fromAccountId,
            toAccountId: c.toAccountId,
            amount: amount,
            date: _dateFor(c, slot, now),
            note: !c.byDay
                ? c.name
                : c.frequency == SavingsFrequency.daily
                ? '${c.name}, day $slot'
                : '${c.name}, $slot of ${c.slots}',
          ),
          now: now.toUtc(),
        );
      }
      await tx.set(
        ref,
        SavingsTickDoc(
          challengeId: id,
          slot: slot,
          amountMinor: amount.minor,
          currency: amount.currency.code,
          moved: c.connected,
          createdAt: now.toUtc(),
        ),
      );
    }),
  );

  /// A box ticked late belongs to its own day; one ticked ahead to today,
  /// since that is when the money moves.
  static DateTime _dateFor(SavingsChallenge c, int slot, DateTime now) {
    if (!c.byDay) return now;
    final local = now.toLocal();
    final day = c.dayOf(slot);
    return day.isBefore(DateTime(local.year, local.month, local.day))
        ? DateTime(day.year, day.month, day.day, 12)
        : now;
  }

  @override
  Future<void> untick(String id, int slot) => guardStorage(
    'untickSavings',
    () => _db.runTransaction((tx) async {
      final tickId = _tickId(id, slot);
      final ref = _ticks.doc(tickId);
      final tick = await tx.get(ref);
      if (tick == null) return;
      if (tick.data.moved) {
        final transfer = await tx.get(
          _db.collection(transfers).doc('${Transfer.savingsPrefix}$tickId'),
        );
        if (transfer != null) {
          await undoTransfer(_db, tx, transfer, now: _clock.now().toUtc());
        }
      }
      await tx.delete(ref);
    }),
  );
}
