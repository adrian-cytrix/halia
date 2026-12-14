import '../models/loan.dart';
import '../models/loan_entry.dart';

/// Loans and the money moving between them and accounts. Every method may
/// throw a `Failure`.
abstract class LoanRepository {
  /// All loans, ordered by name, each with its borrowed and repaid totals.
  Stream<List<Loan>> watchLoans();

  /// Every borrowing and repayment, newest first.
  Stream<List<LoanEntry>> watchEntries();

  Future<void> addLoan(Loan loan);

  /// Saves name, starting balance and schedule. The currency is fixed.
  Future<void> updateLoan(Loan loan);

  /// Deletes a loan with no borrowings, repayments or lender-paid expenses.
  Future<void> deleteLoan(String id);

  /// Records borrowing into, or a repayment out of, an account; the
  /// balance changes in the same transaction.
  Future<void> addEntry(LoanEntry entry);

  /// Changes amount, account, date or note, moving the balances to match.
  Future<void> updateEntry(LoanEntry entry);

  /// Deletes an entry and moves its money back.
  Future<void> deleteEntry(String id);

  /// Turns existing expenses into repayments and incomes into borrowing
  /// for [loanId], keeping their account, amount, date and note. Balances
  /// don't change. One transaction.
  Future<void> convertRecords(
    String loanId, {
    required Set<String> expenseIds,
    required Set<String> incomeIds,
  });
}
