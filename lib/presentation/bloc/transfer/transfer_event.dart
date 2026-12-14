part of 'transfer_bloc.dart';

sealed class TransferEvent extends Equatable {
  const TransferEvent();

  @override
  List<Object?> get props => [];
}

final class LoadTransfers extends TransferEvent {
  const LoadTransfers();
}

/// Deletes the record and moves the money back (one transaction).
final class DeleteTransfer extends TransferEvent {
  const DeleteTransfer(this.id);

  final String id;

  @override
  List<Object?> get props => [id];
}

/// Changes the date and note only; balances stay as they are.
final class UpdateTransferDetails extends TransferEvent {
  const UpdateTransferDetails(
    this.id, {
    required this.date,
    required this.note,
  });

  final String id;
  final DateTime date;
  final String note;

  @override
  List<Object?> get props => [id, date, note];
}
