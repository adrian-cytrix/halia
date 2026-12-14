import '../models/income.dart';

/// Incomes. Writes adjust the receiving account's balance in the same
/// transaction. Every method may throw a `Failure`.
abstract class IncomeRepository {
  /// Every income, newest first.
  Stream<List<Income>> watchAllIncomes();

  /// Saves [income] and credits its account.
  Future<void> addIncome(Income income);

  /// Saves [income]; reverts the stored version's credit and applies the
  /// new one.
  Future<void> updateIncome(Income income);

  /// Deletes the income and reverts its credit.
  Future<void> deleteIncome(String id);
}
