import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../domain/failures.dart';
import '../../../domain/models/expense.dart';
import '../../../domain/repositories/expense_repository.dart';

part 'expense_event.dart';
part 'expense_state.dart';

@Scope('session')
@injectable
class ExpenseBloc extends Bloc<ExpenseEvent, ExpenseState> {
  ExpenseBloc(this._repository) : super(const ExpenseInitial()) {
    on<LoadAllExpenses>(_onLoad, transformer: restartable());
    on<AddExpense>(_onAdd, transformer: sequential());
    on<UpdateExpense>(_onUpdate, transformer: sequential());
    on<DeleteExpense>(_onDelete, transformer: sequential());
  }

  final ExpenseRepository _repository;
  int _failureSeq = 0;

  Future<void> _onLoad(
    LoadAllExpenses event,
    Emitter<ExpenseState> emit,
  ) async {
    emit(const ExpenseLoading());
    await emit.forEach<List<Expense>>(
      _repository.watchAllExpenses(),
      onData: (list) => ExpenseLoaded(List.unmodifiable(list)),
      onError: (err, _) => ExpenseError(toFailure(err)),
    );
  }

  Future<void> _write(
    Emitter<ExpenseState> emit,
    Future<void> Function() body,
  ) async {
    try {
      await body();
    } catch (e) {
      final s = state;
      emit(
        s is ExpenseLoaded
            ? s.withFailure(toFailure(e), ++_failureSeq)
            : ExpenseError(toFailure(e)),
      );
    }
  }

  Future<void> _onAdd(AddExpense event, Emitter<ExpenseState> emit) =>
      _write(emit, () => _repository.addExpense(event.expense));

  Future<void> _onUpdate(UpdateExpense event, Emitter<ExpenseState> emit) =>
      _write(emit, () => _repository.updateExpense(event.expense));

  Future<void> _onDelete(DeleteExpense event, Emitter<ExpenseState> emit) =>
      _write(emit, () => _repository.deleteExpense(event.id));
}
