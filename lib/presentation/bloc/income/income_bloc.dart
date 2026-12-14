import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../domain/failures.dart';
import '../../../domain/models/income.dart';
import '../../../domain/repositories/income_repository.dart';

part 'income_event.dart';
part 'income_state.dart';

@Scope('session')
@injectable
class IncomeBloc extends Bloc<IncomeEvent, IncomeState> {
  IncomeBloc(this._repository) : super(const IncomeInitial()) {
    on<LoadIncomes>(_onLoad, transformer: restartable());
    on<AddIncome>(_onAdd, transformer: sequential());
    on<UpdateIncome>(_onUpdate, transformer: sequential());
    on<DeleteIncome>(_onDelete, transformer: sequential());
  }

  final IncomeRepository _repository;
  int _failureSeq = 0;

  Future<void> _onLoad(LoadIncomes event, Emitter<IncomeState> emit) async {
    emit(const IncomeLoading());
    await emit.forEach<List<Income>>(
      _repository.watchAllIncomes(),
      onData: (list) => IncomeLoaded(List.unmodifiable(list)),
      onError: (err, _) => IncomeError(toFailure(err)),
    );
  }

  Future<void> _write(
    Emitter<IncomeState> emit,
    Future<void> Function() body,
  ) async {
    try {
      await body();
    } catch (e) {
      final s = state;
      emit(
        s is IncomeLoaded
            ? s.withFailure(toFailure(e), ++_failureSeq)
            : IncomeError(toFailure(e)),
      );
    }
  }

  Future<void> _onAdd(AddIncome event, Emitter<IncomeState> emit) =>
      _write(emit, () => _repository.addIncome(event.income));

  Future<void> _onUpdate(UpdateIncome event, Emitter<IncomeState> emit) =>
      _write(emit, () => _repository.updateIncome(event.income));

  Future<void> _onDelete(DeleteIncome event, Emitter<IncomeState> emit) =>
      _write(emit, () => _repository.deleteIncome(event.id));
}
