import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../domain/failures.dart';
import '../../../data/core/combine_latest.dart';
import '../../../domain/models/loan.dart';
import '../../../domain/models/loan_entry.dart';
import '../../../domain/repositories/loan_repository.dart';

part 'loan_event.dart';
part 'loan_state.dart';

@Scope('session')
@injectable
class LoanBloc extends Bloc<LoanEvent, LoanState> {
  LoanBloc(this._repository) : super(const LoanInitial()) {
    on<LoadLoans>(_onLoad, transformer: restartable());
    on<AddLoan>(_onAdd, transformer: sequential());
    on<UpdateLoan>(_onUpdate, transformer: sequential());
    on<DeleteLoan>(_onDelete, transformer: sequential());
    on<AddLoanEntry>(
      (e, emit) => _write(emit, () => _repository.addEntry(e.entry)),
      transformer: sequential(),
    );
    on<UpdateLoanEntry>(
      (e, emit) => _write(emit, () => _repository.updateEntry(e.entry)),
      transformer: sequential(),
    );
    on<DeleteLoanEntry>(
      (e, emit) => _write(emit, () => _repository.deleteEntry(e.id)),
      transformer: sequential(),
    );
    on<ConvertLoanRecords>(
      (e, emit) => _write(
        emit,
        () => _repository.convertRecords(
          e.loanId,
          expenseIds: e.expenseIds,
          incomeIds: e.incomeIds,
        ),
      ),
      transformer: sequential(),
    );
  }

  final LoanRepository _repository;
  int _failureSeq = 0;

  Future<void> _onLoad(LoadLoans event, Emitter<LoanState> emit) async {
    emit(const LoanLoading());
    await emit.forEach<(List<Loan>, List<LoanEntry>)>(
      combineLatest2(
        _repository.watchLoans(),
        _repository.watchEntries(),
        (List<Loan> l, List<LoanEntry> e) => (l, e),
      ),
      onData: (d) =>
          LoanLoaded(List.unmodifiable(d.$1), entries: List.unmodifiable(d.$2)),
      onError: (err, _) => LoanError(toFailure(err)),
    );
  }

  Future<void> _write(
    Emitter<LoanState> emit,
    Future<void> Function() body,
  ) async {
    try {
      await body();
    } catch (e) {
      final s = state;
      emit(
        s is LoanLoaded
            ? s.withFailure(toFailure(e), ++_failureSeq)
            : LoanError(toFailure(e)),
      );
    }
  }

  Future<void> _onAdd(AddLoan event, Emitter<LoanState> emit) =>
      _write(emit, () async {
        await _repository.addLoan(event.loan);
        if (event.firstBorrowing case final b?) {
          await _repository.addEntry(b);
        }
      });

  Future<void> _onUpdate(UpdateLoan event, Emitter<LoanState> emit) =>
      _write(emit, () => _repository.updateLoan(event.loan));

  Future<void> _onDelete(DeleteLoan event, Emitter<LoanState> emit) =>
      _write(emit, () => _repository.deleteLoan(event.id));
}
