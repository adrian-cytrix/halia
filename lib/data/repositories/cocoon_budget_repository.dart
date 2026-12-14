import 'package:cocoon/cocoon.dart';
import 'package:injectable/injectable.dart';

import '../../domain/clock.dart';
import '../../domain/failures.dart';
import '../../domain/models/budget_goal.dart';
import '../../domain/money/money.dart';
import '../../domain/repositories/budget_repository.dart';
import '../cocoon/docs/budget_doc.dart';
import '../cocoon/docs/expense_doc.dart';
import '../core/combine_latest.dart';
import '../core/storage_guard.dart';
import '../mappers/budget_mapper.dart';

@Scope('session')
@LazySingleton(as: BudgetRepository)
final class CocoonBudgetRepository implements BudgetRepository {
  CocoonBudgetRepository(this._db, this._clock);

  final Cocoon _db;
  final Clock _clock;

  CollectionRef<BudgetDoc> get _budgets => _db.collection(budgets);

  static final _budgetKey = key(ExpenseDoc$.budgetId);
  static final _currencyKey = key(ExpenseDoc$.currency);

  /// Spent per (budgetId, currency), computed in SQLite.
  Stream<Map<(String, String), int>> _watchSpentByBudget() => _db
      .collection(expenses)
      .groupBy([_budgetKey, _currencyKey])
      .aggregate([sum(ExpenseDoc$.amountMinor)])
      .watch()
      .map(
        (groups) => {
          for (final g in groups)
            (g.key(_budgetKey), g.key(_currencyKey)): g.getSum(
              ExpenseDoc$.amountMinor,
            ),
        },
      );

  @override
  Stream<List<BudgetGoal>> watchBudgets() => combineLatest2(
    _budgets.orderBy(BudgetDoc$.startDate, descending: true).watch(),
    _watchSpentByBudget(),
    (QueryPage<BudgetDoc> page, Map<(String, String), int> spent) => [
      for (final s in page.docs)
        // Expenses in another currency than the budget's don't count.
        s.toDomain(spentMinor: spent[(s.id, s.data.currency)] ?? 0),
    ],
  ).guarded('watchBudgets');

  @override
  Stream<Money> watchSpent(String budgetId) => combineLatest2(
    _budgets.doc(budgetId).watch(),
    _db
        .collection(expenses)
        .where(ExpenseDoc$.budgetId.isEqualTo(budgetId))
        .groupBy([_currencyKey])
        .aggregate([sum(ExpenseDoc$.amountMinor)])
        .watch(),
    (DocSnapshot<BudgetDoc>? budget, List<AggregateGroup<ExpenseDoc>> groups) {
      if (budget == null) throw const NotFoundFailure('budget');
      final currency = Currency.of(budget.data.currency);
      final match = groups
          .where((g) => g.key(_currencyKey) == currency.code)
          .firstOrNull;
      return Money.fromMinor(
        match?.getSum(ExpenseDoc$.amountMinor) ?? 0,
        currency,
      );
    },
  ).guarded('watchSpent');

  @override
  Future<void> addBudget(BudgetGoal budget) => guardStorage(
    'addBudget',
    () => _budgets.doc(budget.id).set(budget.toDoc(now: _clock.now())),
  );

  @override
  Future<void> updateBudget(BudgetGoal budget) => guardStorage(
    'updateBudget',
    () => _db.runTransaction((tx) async {
      final ref = _budgets.doc(budget.id);
      final current = await tx.get(ref);
      if (current == null) throw const NotFoundFailure('budget');
      await tx.set(
        ref,
        budget.toDoc(now: _clock.now(), createdAt: current.data.createdAt),
      );
    }),
  );

  @override
  Future<void> deleteBudget(String id) =>
      guardStorage('deleteBudget', () => _budgets.doc(id).delete());
}
