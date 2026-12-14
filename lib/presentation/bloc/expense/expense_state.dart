part of 'expense_bloc.dart';

sealed class ExpenseState extends Equatable {
  const ExpenseState();

  @override
  List<Object?> get props => [];
}

final class ExpenseInitial extends ExpenseState {
  const ExpenseInitial();
}

final class ExpenseLoading extends ExpenseState {
  const ExpenseLoading();
}

final class ExpenseLoaded extends ExpenseState {
  const ExpenseLoaded(this.expenses, {this.failure, this.failureSeq = 0});

  final List<Expense> expenses;

  /// The last write that failed, shown once by the UI.
  final Failure? failure;
  final int failureSeq;

  ExpenseLoaded withFailure(Failure f, int seq) =>
      ExpenseLoaded(expenses, failure: f, failureSeq: seq);

  @override
  List<Object?> get props => [expenses, failure, failureSeq];
}

final class ExpenseError extends ExpenseState {
  const ExpenseError(this.failure);

  final Failure failure;

  String get message => failure.userMessage;

  @override
  List<Object?> get props => [failure];
}
