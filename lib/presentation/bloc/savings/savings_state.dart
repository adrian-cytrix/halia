part of 'savings_bloc.dart';

sealed class SavingsState extends Equatable {
  const SavingsState();

  @override
  List<Object?> get props => [];
}

final class SavingsLoading extends SavingsState {
  const SavingsLoading();
}

final class SavingsLoaded extends SavingsState {
  const SavingsLoaded(this.challenges, {this.failure, this.failureSeq = 0});

  /// Latest start first.
  final List<SavingsChallenge> challenges;

  /// The last write that failed, shown once by the UI.
  final Failure? failure;
  final int failureSeq;

  SavingsChallenge? byId(String id) =>
      challenges.where((a) => a.id == id).firstOrNull;

  SavingsLoaded withFailure(Failure f, int seq) =>
      SavingsLoaded(challenges, failure: f, failureSeq: seq);

  @override
  List<Object?> get props => [challenges, failure, failureSeq];
}

final class SavingsError extends SavingsState {
  const SavingsError(this.failure);

  final Failure failure;

  @override
  List<Object?> get props => [failure];
}
