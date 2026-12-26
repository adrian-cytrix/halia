import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../domain/failures.dart';
import '../../../domain/models/savings_challenge.dart';
import '../../../domain/repositories/savings_repository.dart';

part 'savings_event.dart';
part 'savings_state.dart';

@Scope('session')
@injectable
class SavingsBloc extends Bloc<SavingsEvent, SavingsState> {
  SavingsBloc(this._repository) : super(const SavingsLoading()) {
    on<LoadSavings>(_onLoad, transformer: restartable());
    on<SaveChallenge>(
      (e, emit) => _write(emit, () => _repository.saveChallenge(e.challenge)),
      transformer: sequential(),
    );
    on<DeleteChallenge>(
      (e, emit) => _write(emit, () => _repository.deleteChallenge(e.id)),
      transformer: sequential(),
    );
    on<TickSavings>(
      (e, emit) => _write(
        emit,
        () => e.ticked
            ? _repository.tick(e.id, e.slot)
            : _repository.untick(e.id, e.slot),
      ),
      transformer: sequential(),
    );
  }

  final SavingsRepository _repository;
  int _failureSeq = 0;

  Future<void> _onLoad(LoadSavings event, Emitter<SavingsState> emit) async {
    emit(const SavingsLoading());
    await emit.forEach<List<SavingsChallenge>>(
      _repository.watchChallenges(),
      onData: (a) => SavingsLoaded(List.unmodifiable(a)),
      onError: (err, _) => SavingsError(toFailure(err)),
    );
  }

  Future<void> _write(
    Emitter<SavingsState> emit,
    Future<void> Function() body,
  ) async {
    try {
      await body();
    } catch (e) {
      final s = state;
      emit(
        s is SavingsLoaded
            ? s.withFailure(toFailure(e), ++_failureSeq)
            : SavingsError(toFailure(e)),
      );
    }
  }
}
