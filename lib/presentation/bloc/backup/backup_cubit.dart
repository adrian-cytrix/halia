import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../domain/failures.dart';
import '../../../domain/models/backup_summary.dart';
import '../../../domain/repositories/backup_repository.dart';

sealed class BackupState extends Equatable {
  const BackupState();

  @override
  List<Object?> get props => [];
}

final class BackupIdle extends BackupState {
  const BackupIdle();
}

/// Making a backup, or reading one.
final class BackupBusy extends BackupState {
  const BackupBusy();
}

/// The backup is saved where the user chose.
final class BackupSaved extends BackupState {
  const BackupSaved();
}

/// A backup is open and checked. The user confirms before
/// `SessionCubit.restoreBackup` replaces the data on this device.
final class BackupOpened extends BackupState {
  const BackupOpened(this.summary);

  final BackupSummary summary;

  @override
  List<Object?> get props => [summary];
}

final class BackupFailed extends BackupState {
  const BackupFailed(this.failure);

  final Failure failure;

  @override
  List<Object?> get props => [failure];
}

/// "Back up my data" and the first half of "Restore a backup" in Settings.
@Scope('session')
@injectable
class BackupCubit extends Cubit<BackupState> {
  BackupCubit(this._repository) : super(const BackupIdle());

  final BackupRepository _repository;

  Future<void> save() => _run(
    () async => await _repository.saveBackup()
        ? const BackupSaved()
        : const BackupIdle(),
  );

  Future<void> open() => _run(() async {
    final summary = await _repository.openBackup();
    return summary == null ? const BackupIdle() : BackupOpened(summary);
  });

  /// The user chose not to restore the open backup.
  Future<void> discard() => _run(() async {
    await _repository.discardBackup();
    return const BackupIdle();
  });

  Future<void> _run(Future<BackupState> Function() work) async {
    if (state is BackupBusy) return;
    emit(const BackupBusy());
    BackupState next;
    try {
      next = await work();
    } catch (e) {
      next = BackupFailed(toFailure(e));
    }
    if (!isClosed) emit(next);
  }
}
