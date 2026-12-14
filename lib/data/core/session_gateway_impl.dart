import 'package:injectable/injectable.dart';

import '../../domain/repositories/session_gateway.dart';
import '../../injection.dart';
import '../cocoon/user_database.dart';

@LazySingleton(as: SessionGateway)
class GetItSessionGateway implements SessionGateway {
  GetItSessionGateway(this._database);

  final UserDatabase _database;

  @override
  Future<void> open() => openSession();

  @override
  Future<void> close() => closeSession();

  @override
  Future<void> deleteLocalData() async {
    await closeSession();
    await _database.deleteFile();
  }
}
