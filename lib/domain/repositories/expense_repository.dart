import '../models/expense.dart';

/// Expenses. Writes adjust the paying account's balance in the same
/// transaction. Every method may throw a `Failure`.
abstract class ExpenseRepository {
  /// Expenses of one budget, newest first.
  Stream<List<Expense>> watchExpenses(String budgetId);

  /// Every expense, newest first.
  Stream<List<Expense>> watchAllExpenses();

  /// Saves [expense] and debits its account.
  Future<void> addExpense(Expense expense);

  /// Saves [expense]; refunds the stored version's account and charges the
  /// new one.
  Future<void> updateExpense(Expense expense);

  /// Deletes the expense and refunds its account.
  Future<void> deleteExpense(String id);
}
