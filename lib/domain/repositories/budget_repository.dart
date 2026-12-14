import '../models/budget_goal.dart';
import '../money/money.dart';

/// Budget goals. Spent is an aggregate over each budget's expenses.
abstract class BudgetRepository {
  /// Budgets, newest start date first, each with its current spent total.
  Stream<List<BudgetGoal>> watchBudgets();

  /// The spent total of one budget, in the budget's currency.
  Stream<Money> watchSpent(String budgetId);

  Future<void> addBudget(BudgetGoal budget);
  Future<void> updateBudget(BudgetGoal budget);
  Future<void> deleteBudget(String id);
}
