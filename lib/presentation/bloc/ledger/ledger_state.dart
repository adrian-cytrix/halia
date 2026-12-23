part of 'ledger_bloc.dart';

sealed class LedgerState extends Equatable {
  const LedgerState();

  @override
  List<Object?> get props => [];
}

final class LedgerLoading extends LedgerState {
  const LedgerLoading();
}

/// The account was deleted.
final class LedgerMissing extends LedgerState {
  const LedgerMissing();
}

final class LedgerLoaded extends LedgerState {
  const LedgerLoaded(this.sheet, {this.failure, this.failureSeq = 0});

  final ReconcileSheet sheet;

  /// The last write that failed, shown once by the page.
  final Failure? failure;
  final int failureSeq;

  LedgerLoaded withFailure(Failure f, int seq) =>
      LedgerLoaded(sheet, failure: f, failureSeq: seq);

  @override
  List<Object?> get props => [sheet, failure, failureSeq];
}

final class LedgerError extends LedgerState {
  const LedgerError(this.failure);

  final Failure failure;

  @override
  List<Object?> get props => [failure];
}
