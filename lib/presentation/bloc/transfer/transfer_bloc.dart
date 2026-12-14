import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../domain/failures.dart';
import '../../../domain/models/transfer.dart';
import '../../../domain/repositories/account_repository.dart';

part 'transfer_event.dart';
part 'transfer_state.dart';

/// Recorded transfers between accounts, for History. New transfers are
/// made through `AccountBloc`'s `TransferFunds`.
@Scope('session')
@injectable
class TransferBloc extends Bloc<TransferEvent, TransferState> {
  TransferBloc(this._repository) : super(const TransferLoading()) {
    on<LoadTransfers>(_onLoad, transformer: restartable());
    on<DeleteTransfer>(_onDelete, transformer: sequential());
    on<UpdateTransferDetails>(_onUpdate, transformer: sequential());
  }

  final AccountRepository _repository;
  int _failureSeq = 0;

  Future<void> _onLoad(LoadTransfers event, Emitter<TransferState> emit) async {
    emit(const TransferLoading());
    await emit.forEach<List<Transfer>>(
      _repository.watchTransfers(),
      onData: (list) => TransferLoaded(List.unmodifiable(list)),
      onError: (err, _) => TransferError(toFailure(err)),
    );
  }

  Future<void> _onDelete(DeleteTransfer event, Emitter<TransferState> emit) =>
      _write(emit, () => _repository.deleteTransfer(event.id));

  Future<void> _onUpdate(
    UpdateTransferDetails event,
    Emitter<TransferState> emit,
  ) => _write(
    emit,
    () => _repository.updateTransferDetails(
      event.id,
      date: event.date,
      note: event.note,
    ),
  );

  Future<void> _write(
    Emitter<TransferState> emit,
    Future<void> Function() body,
  ) async {
    try {
      await body();
    } catch (e) {
      final s = state;
      emit(
        s is TransferLoaded
            ? s.withFailure(toFailure(e), ++_failureSeq)
            : TransferError(toFailure(e)),
      );
    }
  }
}
