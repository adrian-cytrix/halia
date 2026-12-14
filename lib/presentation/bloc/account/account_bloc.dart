import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../domain/failures.dart';
import '../../../domain/models/account.dart';
import '../../../domain/money/money.dart';
import '../../../domain/repositories/account_repository.dart';

part 'account_event.dart';
part 'account_state.dart';

@Scope('session')
@injectable
class AccountBloc extends Bloc<AccountEvent, AccountState> {
  AccountBloc(this._repository) : super(const AccountLoading()) {
    on<LoadAccounts>(_onLoad, transformer: restartable());
    on<AddAccount>(_onAdd, transformer: sequential());
    on<UpdateAccount>(_onUpdate, transformer: sequential());
    on<DeleteAccount>(_onDelete, transformer: sequential());
    on<TransferFunds>(_onTransfer, transformer: droppable());
  }

  final AccountRepository _repository;
  int _failureSeq = 0;

  Future<void> _onLoad(LoadAccounts event, Emitter<AccountState> emit) async {
    emit(const AccountLoading());
    await emit.forEach<List<Account>>(
      _repository.watchAccounts(),
      onData: (accounts) => AccountLoaded(List.unmodifiable(accounts)),
      onError: (err, _) => AccountError(toFailure(err)),
    );
  }

  Future<void> _write(
    Emitter<AccountState> emit,
    Future<void> Function() body,
  ) async {
    try {
      await body();
    } catch (e) {
      final s = state;
      emit(
        s is AccountLoaded
            ? s.withFailure(toFailure(e), ++_failureSeq)
            : AccountError(toFailure(e)),
      );
    }
  }

  Future<void> _onAdd(AddAccount event, Emitter<AccountState> emit) =>
      _write(emit, () => _repository.addAccount(event.account));

  Future<void> _onUpdate(UpdateAccount event, Emitter<AccountState> emit) =>
      _write(emit, () => _repository.updateAccount(event.account));

  Future<void> _onDelete(DeleteAccount event, Emitter<AccountState> emit) =>
      _write(emit, () => _repository.deleteAccount(event.accountId));

  Future<void> _onTransfer(TransferFunds event, Emitter<AccountState> emit) =>
      _write(
        emit,
        () => _repository.transfer(
          fromId: event.fromAccountId,
          toId: event.toAccountId,
          amount: event.amount,
          date: event.date,
          note: event.note,
        ),
      );
}
