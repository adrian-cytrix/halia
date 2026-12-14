import 'package:cocoon/cocoon.dart';
import 'package:injectable/injectable.dart';

import '../../domain/clock.dart';
import '../../domain/models/expense.dart';
import '../../domain/repositories/expense_repository.dart';
import '../../domain/failures.dart';
import '../cocoon/docs/expense_doc.dart';
import '../core/storage_guard.dart';
import '../mappers/expense_mapper.dart';
import 'balance_adjust.dart';

@Scope('session')
@LazySingleton(as: ExpenseRepository)
final class CocoonExpenseRepository implements ExpenseRepository {
  CocoonExpenseRepository(this._db, this._clock);

  final Cocoon _db;
  final Clock _clock;

  CollectionRef<ExpenseDoc> get _expenses => _db.collection(expenses);

  @override
  Stream<List<Expense>> watchAllExpenses() => _expenses
      .orderBy(ExpenseDoc$.occurredAt, descending: true)
      .watch()
      .map((page) => [for (final s in page.docs) s.toDomain()])
      .guarded('watchAllExpenses');

  @override
  Stream<List<Expense>> watchExpenses(String budgetId) => _expenses
      .where(ExpenseDoc$.budgetId.isEqualTo(budgetId))
      .orderBy(ExpenseDoc$.occurredAt, descending: true)
      .watch()
      .map((page) => [for (final s in page.docs) s.toDomain()])
      .guarded('watchExpenses');

  @override
  Future<void> addExpense(Expense expense) {
    _validate(expense);
    return guardStorage(
      'addExpense',
      () => _db.runTransaction((tx) async {
        final now = _clock.now();
        if (!expense.paidByLender) {
          await adjustBalance(
            _db,
            tx,
            accountId: expense.accountId,
            deltaMinor: -expense.amount.minor,
            currency: expense.amount.currency.code,
            now: now,
          );
        }
        await tx.set(_expenses.doc(expense.id), expense.toDoc(now: now));
      }),
    );
  }

  @override
  Future<void> updateExpense(Expense expense) {
    _validate(expense);
    return guardStorage(
      'updateExpense',
      () => _db.runTransaction((tx) async {
        final ref = _expenses.doc(expense.id);
        final old = await tx.get(ref);
        if (old == null) throw const NotFoundFailure('expense');
        final now = _clock.now();
        // Refund the stored version, then charge the new one. Both go
        // through tx, so the second read sees the first write.
        if (!old.data.paidByLender) {
          await adjustBalance(
            _db,
            tx,
            accountId: old.data.accountId,
            deltaMinor: old.data.amountMinor,
            currency: old.data.currency,
            now: now,
            required: false,
          );
        }
        if (!expense.paidByLender) {
          await adjustBalance(
            _db,
            tx,
            accountId: expense.accountId,
            deltaMinor: -expense.amount.minor,
            currency: expense.amount.currency.code,
            now: now,
          );
        }
        await tx.set(
          ref,
          expense.toDoc(now: now, createdAt: old.data.createdAt),
        );
      }),
    );
  }

  @override
  Future<void> deleteExpense(String id) => guardStorage(
    'deleteExpense',
    () => _db.runTransaction((tx) async {
      final ref = _expenses.doc(id);
      final old = await tx.get(ref);
      if (old == null) return;
      if (!old.data.paidByLender) {
        await adjustBalance(
          _db,
          tx,
          accountId: old.data.accountId,
          deltaMinor: old.data.amountMinor,
          currency: old.data.currency,
          now: _clock.now(),
          required: false,
        );
      }
      await tx.delete(ref);
    }),
  );

  void _validate(Expense e) {
    if (!e.amount.isPositive) {
      throw const ValidationFailure('Enter an amount greater than zero.');
    }
    if (e.paidByLender && e.loanId.isEmpty) {
      throw const ValidationFailure(
        'Choose the loan whose lender paid this expense.',
      );
    }
    if (e.paidByLender && e.accountId.isNotEmpty) {
      throw const ValidationFailure(
        'An expense the lender paid comes out of no account.',
      );
    }
  }
}
