part of 'income_bloc.dart';

sealed class IncomeState extends Equatable {
  const IncomeState();

  @override
  List<Object?> get props => [];
}

final class IncomeInitial extends IncomeState {
  const IncomeInitial();
}

final class IncomeLoading extends IncomeState {
  const IncomeLoading();
}

final class IncomeLoaded extends IncomeState {
  const IncomeLoaded(this.incomes, {this.failure, this.failureSeq = 0});

  final List<Income> incomes;

  /// The last write that failed, shown once by the UI.
  final Failure? failure;
  final int failureSeq;

  IncomeLoaded withFailure(Failure f, int seq) =>
      IncomeLoaded(incomes, failure: f, failureSeq: seq);

  @override
  List<Object?> get props => [incomes, failure, failureSeq];
}

final class IncomeError extends IncomeState {
  const IncomeError(this.failure);

  final Failure failure;

  String get message => failure.userMessage;

  @override
  List<Object?> get props => [failure];
}
