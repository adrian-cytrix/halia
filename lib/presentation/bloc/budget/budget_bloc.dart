import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../domain/failures.dart';
import '../../../domain/models/budget_goal.dart';
import '../../../domain/repositories/budget_repository.dart';

part 'budget_event.dart';
part 'budget_state.dart';

@Scope('session')
@injectable
class BudgetBloc extends Bloc<BudgetEvent, BudgetState> {
  BudgetBloc(this._repository) : super(const BudgetInitial()) {
    on<LoadBudgets>(_onLoad, transformer: restartable());
    on<AddBudget>(_onAdd, transformer: sequential());
    on<UpdateBudget>(_onUpdate, transformer: sequential());
    on<DeleteBudget>(_onDelete, transformer: sequential());
  }

  final BudgetRepository _repository;
  int _failureSeq = 0;

  Future<void> _onLoad(LoadBudgets event, Emitter<BudgetState> emit) async {
    emit(const BudgetLoading());
    await emit.forEach<List<BudgetGoal>>(
      _repository.watchBudgets(),
      onData: (list) => BudgetLoaded(List.unmodifiable(list)),
      onError: (err, _) => BudgetError(toFailure(err)),
    );
  }

  Future<void> _write(
    Emitter<BudgetState> emit,
    Future<void> Function() body,
  ) async {
    try {
      await body();
    } catch (e) {
      final s = state;
      emit(
        s is BudgetLoaded
            ? s.withFailure(toFailure(e), ++_failureSeq)
            : BudgetError(toFailure(e)),
      );
    }
  }

  Future<void> _onAdd(AddBudget event, Emitter<BudgetState> emit) =>
      _write(emit, () => _repository.addBudget(event.budget));

  Future<void> _onUpdate(UpdateBudget event, Emitter<BudgetState> emit) =>
      _write(emit, () => _repository.updateBudget(event.budget));

  Future<void> _onDelete(DeleteBudget event, Emitter<BudgetState> emit) =>
      _write(emit, () => _repository.deleteBudget(event.id));
}
