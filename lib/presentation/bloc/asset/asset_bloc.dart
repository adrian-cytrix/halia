import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../domain/failures.dart';
import '../../../domain/models/personal_asset.dart';
import '../../../domain/repositories/asset_repository.dart';

part 'asset_event.dart';
part 'asset_state.dart';

/// The asset id used for something bought with expense [expenseId].
String assetIdForExpense(String expenseId) => 'expense-$expenseId';

@Scope('session')
@injectable
class AssetBloc extends Bloc<AssetEvent, AssetState> {
  AssetBloc(this._repository) : super(const AssetLoading()) {
    on<LoadAssets>(_onLoad, transformer: restartable());
    on<SaveAsset>(
      (e, emit) => _write(emit, () => _repository.saveAsset(e.asset)),
      transformer: sequential(),
    );
    on<DeleteAsset>(
      (e, emit) => _write(emit, () => _repository.deleteAsset(e.id)),
      transformer: sequential(),
    );
  }

  final AssetRepository _repository;
  int _failureSeq = 0;

  Future<void> _onLoad(LoadAssets event, Emitter<AssetState> emit) async {
    emit(const AssetLoading());
    await emit.forEach<List<PersonalAsset>>(
      _repository.watchAssets(),
      onData: (a) => AssetLoaded(List.unmodifiable(a)),
      onError: (err, _) => AssetError(toFailure(err)),
    );
  }

  Future<void> _write(
    Emitter<AssetState> emit,
    Future<void> Function() body,
  ) async {
    try {
      await body();
    } catch (e) {
      final s = state;
      emit(
        s is AssetLoaded
            ? s.withFailure(toFailure(e), ++_failureSeq)
            : AssetError(toFailure(e)),
      );
    }
  }
}
