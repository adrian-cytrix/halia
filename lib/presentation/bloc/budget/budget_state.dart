part of 'budget_bloc.dart';

sealed class BudgetState extends Equatable {
  const BudgetState();

  @override
  List<Object?> get props => [];
}

final class BudgetInitial extends BudgetState {
  const BudgetInitial();
}

final class BudgetLoading extends BudgetState {
  const BudgetLoading();
}

final class BudgetLoaded extends BudgetState {
  const BudgetLoaded(this.budgets, {this.failure, this.failureSeq = 0});

  /// Each budget carries its aggregate `spent`.
  final List<BudgetGoal> budgets;

  /// The last write that failed, shown once by the UI.
  final Failure? failure;
  final int failureSeq;

  BudgetLoaded withFailure(Failure f, int seq) =>
      BudgetLoaded(budgets, failure: f, failureSeq: seq);

  @override
  List<Object?> get props => [budgets, failure, failureSeq];
}

final class BudgetError extends BudgetState {
  const BudgetError(this.failure);

  final Failure failure;

  String get message => failure.userMessage;

  @override
  List<Object?> get props => [failure];
}
