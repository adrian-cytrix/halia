part of 'loan_bloc.dart';

sealed class LoanState extends Equatable {
  const LoanState();

  @override
  List<Object?> get props => [];
}

final class LoanInitial extends LoanState {
  const LoanInitial();
}

final class LoanLoading extends LoanState {
  const LoanLoading();
}

final class LoanLoaded extends LoanState {
  const LoanLoaded(
    this.loans, {
    this.entries = const [],
    this.failure,
    this.failureSeq = 0,
  });

  /// Each loan carries its paid and borrowed totals.
  final List<Loan> loans;

  /// Borrowing and repayments, newest first.
  final List<LoanEntry> entries;

  /// The last write that failed, shown once by the UI.
  final Failure? failure;
  final int failureSeq;

  LoanLoaded withFailure(Failure f, int seq) =>
      LoanLoaded(loans, entries: entries, failure: f, failureSeq: seq);

  @override
  List<Object?> get props => [loans, entries, failure, failureSeq];
}

final class LoanError extends LoanState {
  const LoanError(this.failure);

  final Failure failure;

  String get message => failure.userMessage;

  @override
  List<Object?> get props => [failure];
}
