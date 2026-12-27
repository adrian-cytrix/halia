import 'package:injectable/injectable.dart';

import '../../domain/repositories/session_gateway.dart';
import '../../injection.dart';
import '../cocoon/user_database.dart';

@LazySingleton(as: SessionGateway)
class GetItSessionGateway implements SessionGateway {
  GetItSessionGateway(this._database);

  final UserDatabase _database;

  @override
  Future<void> open() async {
    // `openSession` closes a session that is still open, but a cut-off
    // restore must be undone while the file is closed.
    await closeSession();
    await _database.undoUnfinishedRestore();
    await openSession();
  }

  @override
  Future<void> close() => closeSession();

  @override
  Future<void> deleteLocalData() async {
    await closeSession();
    await _database.deleteFile();
  }

  @override
  Future<void> restoreBackup() async {
    await closeSession();
    await _database.swapInBackup();
    await openSession();
    await _database.finishRestore();
  }
}
