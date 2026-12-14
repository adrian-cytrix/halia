part of 'loan_bloc.dart';

sealed class LoanEvent extends Equatable {
  const LoanEvent();

  @override
  List<Object?> get props => [];
}

final class LoadLoans extends LoanEvent {
  const LoadLoans();
}

/// Adds [loan]; with [firstBorrowing], also records the money received.
final class AddLoan extends LoanEvent {
  const AddLoan(this.loan, {this.firstBorrowing});

  final Loan loan;
  final LoanEntry? firstBorrowing;

  @override
  List<Object?> get props => [loan, firstBorrowing];
}

final class UpdateLoan extends LoanEvent {
  const UpdateLoan(this.loan);

  final Loan loan;

  @override
  List<Object?> get props => [loan];
}

final class DeleteLoan extends LoanEvent {
  const DeleteLoan(this.id);

  final String id;

  @override
  List<Object?> get props => [id];
}

final class AddLoanEntry extends LoanEvent {
  const AddLoanEntry(this.entry);

  final LoanEntry entry;

  @override
  List<Object?> get props => [entry];
}

final class UpdateLoanEntry extends LoanEvent {
  const UpdateLoanEntry(this.entry);

  final LoanEntry entry;

  @override
  List<Object?> get props => [entry];
}

final class DeleteLoanEntry extends LoanEvent {
  const DeleteLoanEntry(this.id);

  final String id;

  @override
  List<Object?> get props => [id];
}

/// Turns past expenses into repayments and incomes into borrowing.
final class ConvertLoanRecords extends LoanEvent {
  const ConvertLoanRecords(
    this.loanId, {
    required this.expenseIds,
    required this.incomeIds,
  });

  final String loanId;
  final Set<String> expenseIds;
  final Set<String> incomeIds;

  @override
  List<Object?> get props => [loanId, expenseIds, incomeIds];
}
