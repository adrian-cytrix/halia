part of 'account_bloc.dart';

sealed class AccountState extends Equatable {
  const AccountState();

  @override
  List<Object?> get props => [];
}

final class AccountLoading extends AccountState {
  const AccountLoading();
}

final class AccountLoaded extends AccountState {
  const AccountLoaded(this.accounts, {this.failure, this.failureSeq = 0});

  final List<Account> accounts;

  /// The last write that failed, shown once by the UI.
  final Failure? failure;
  final int failureSeq;

  AccountLoaded withFailure(Failure f, int seq) =>
      AccountLoaded(accounts, failure: f, failureSeq: seq);

  @override
  List<Object?> get props => [accounts, failure, failureSeq];
}

final class AccountError extends AccountState {
  const AccountError(this.failure);

  final Failure failure;

  String get message => failure.userMessage;

  @override
  List<Object?> get props => [failure];
}
