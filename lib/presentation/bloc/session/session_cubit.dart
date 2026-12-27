import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../domain/failures.dart';
import '../../../domain/repositories/session_gateway.dart';

sealed class SessionState extends Equatable {
  const SessionState();

  @override
  List<Object?> get props => [];
}

/// Opening the on-device database.
final class SessionOpening extends SessionState {
  const SessionOpening();
}

/// The database could not be opened.
final class SessionFailed extends SessionState {
  const SessionFailed(this.failure);

  final Failure failure;

  @override
  List<Object?> get props => [failure];
}

/// The session scope is open; data screens may read the database.
final class SessionReady extends SessionState {
  const SessionReady({this.notice});

  /// Something to tell the user once the app shows, such as how a restore
  /// went.
  final String? notice;

  @override
  List<Object?> get props => [notice];
}

/// Owns the session lifecycle: opens the app's Cocoon database at start-up
/// and closes it when the app shuts down. There is no sign-in; all data is
/// local to this device.
@lazySingleton
class SessionCubit extends Cubit<SessionState> {
  SessionCubit(this._gateway) : super(const SessionOpening());

  final SessionGateway _gateway;

  /// Opens the database. Safe to call again after a failure.
  Future<void> start() async {
    emit(const SessionOpening());
    try {
      await _gateway.open();
      emit(const SessionReady());
    } catch (e) {
      emit(SessionFailed(toFailure(e)));
    }
  }

  /// "Delete my data on this device": closes and deletes the file, then
  /// opens a fresh, empty one.
  Future<void> deleteLocalData() async {
    emit(const SessionOpening());
    try {
      await _gateway.deleteLocalData();
    } catch (e) {
      emit(SessionFailed(toFailure(e)));
      return;
    }
    await start();
  }

  /// Replaces this device's data with the backup `BackupCubit` checked. If
  /// that fails, the old data is back and the notice says so.
  Future<void> restoreBackup() async {
    emit(const SessionOpening());
    try {
      await _gateway.restoreBackup();
      emit(const SessionReady(notice: 'Backup restored.'));
    } catch (e) {
      final failure = toFailure(e);
      try {
        await _gateway.open();
        emit(
          const SessionReady(
            notice: "The backup couldn't be restored. Your data is as it was.",
          ),
        );
      } catch (_) {
        emit(SessionFailed(failure));
      }
    }
  }

  @override
  Future<void> close() async {
    await _gateway.close();
    return super.close();
  }
}
