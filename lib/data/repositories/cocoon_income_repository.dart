import 'package:cocoon/cocoon.dart';
import 'package:injectable/injectable.dart';

import '../../domain/clock.dart';
import '../../domain/failures.dart';
import '../../domain/models/income.dart';
import '../../domain/repositories/income_repository.dart';
import '../cocoon/docs/income_doc.dart';
import '../core/storage_guard.dart';
import '../mappers/income_mapper.dart';
import 'balance_adjust.dart';

@Scope('session')
@LazySingleton(as: IncomeRepository)
final class CocoonIncomeRepository implements IncomeRepository {
  CocoonIncomeRepository(this._db, this._clock);

  final Cocoon _db;
  final Clock _clock;

  CollectionRef<IncomeDoc> get _incomes => _db.collection(incomes);

  @override
  Stream<List<Income>> watchAllIncomes() => _incomes
      .orderBy(IncomeDoc$.occurredAt, descending: true)
      .watch()
      .map((page) => [for (final s in page.docs) s.toDomain()])
      .guarded('watchAllIncomes');

  @override
  Future<void> addIncome(Income income) {
    _validate(income);
    return guardStorage(
      'addIncome',
      () => _db.runTransaction((tx) async {
        final now = _clock.now();
        await adjustBalance(
          _db,
          tx,
          accountId: income.accountId,
          deltaMinor: income.amount.minor,
          currency: income.amount.currency.code,
          now: now,
        );
        await tx.set(_incomes.doc(income.id), income.toDoc(now: now));
      }),
    );
  }

  @override
  Future<void> updateIncome(Income income) {
    _validate(income);
    return guardStorage(
      'updateIncome',
      () => _db.runTransaction((tx) async {
        final ref = _incomes.doc(income.id);
        final old = await tx.get(ref);
        if (old == null) throw const NotFoundFailure('income');
        final now = _clock.now();
        await adjustBalance(
          _db,
          tx,
          accountId: old.data.accountId,
          deltaMinor: -old.data.amountMinor,
          currency: old.data.currency,
          now: now,
          required: false,
        );
        await adjustBalance(
          _db,
          tx,
          accountId: income.accountId,
          deltaMinor: income.amount.minor,
          currency: income.amount.currency.code,
          now: now,
        );
        await tx.set(
          ref,
          income.toDoc(now: now, createdAt: old.data.createdAt),
        );
      }),
    );
  }

  @override
  Future<void> deleteIncome(String id) => guardStorage(
    'deleteIncome',
    () => _db.runTransaction((tx) async {
      final ref = _incomes.doc(id);
      final old = await tx.get(ref);
      if (old == null) return;
      await adjustBalance(
        _db,
        tx,
        accountId: old.data.accountId,
        deltaMinor: -old.data.amountMinor,
        currency: old.data.currency,
        now: _clock.now(),
        required: false,
      );
      await tx.delete(ref);
    }),
  );

  void _validate(Income i) {
    if (!i.amount.isPositive) {
      throw const ValidationFailure('Enter an amount greater than zero.');
    }
  }
}
