part of 'transfer_bloc.dart';

sealed class TransferState extends Equatable {
  const TransferState();

  @override
  List<Object?> get props => [];
}

final class TransferLoading extends TransferState {
  const TransferLoading();
}

final class TransferLoaded extends TransferState {
  const TransferLoaded(this.transfers, {this.failure, this.failureSeq = 0});

  final List<Transfer> transfers;

  /// The last write that failed, shown once by the UI.
  final Failure? failure;
  final int failureSeq;

  TransferLoaded withFailure(Failure f, int seq) =>
      TransferLoaded(transfers, failure: f, failureSeq: seq);

  @override
  List<Object?> get props => [transfers, failure, failureSeq];
}

final class TransferError extends TransferState {
  const TransferError(this.failure);

  final Failure failure;

  String get message => failure.userMessage;

  @override
  List<Object?> get props => [failure];
}
