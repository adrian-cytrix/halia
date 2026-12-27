import 'dart:io';

import 'package:cocoon/cocoon.dart';
import 'package:injectable/injectable.dart';

import '../../domain/clock.dart';
import '../../domain/models/backup_summary.dart';
import '../../domain/repositories/backup_dialogs.dart';
import '../../domain/repositories/backup_repository.dart';
import '../cocoon/user_database.dart';
import '../core/backup_archive.dart';

/// Backups through Cocoon's own consistent copy, so records still in the
/// write-ahead log are in it, zipped with the attached files.
@Scope('session')
@LazySingleton(as: BackupRepository)
final class CocoonBackupRepository implements BackupRepository {
  CocoonBackupRepository(this._db, this._database, this._dialogs, this._clock);

  final Cocoon _db;
  final UserDatabase _database;
  final BackupDialogs _dialogs;
  final Clock _clock;

  static const extension = 'halia';

  static String _in(Directory dir, String name) =>
      '${dir.path}${Platform.pathSeparator}$name';

  @override
  Future<bool> saveBackup() async {
    final staging = await _database.newStaging();
    try {
      final copy = _in(staging, UserDatabase.fileName);
      await _db.backupTo(copy);
      final target = _in(staging, 'backup.$extension');
      await BackupArchive.pack(
        target: target,
        database: copy,
        databaseName: UserDatabase.fileName,
        attachments: (await _database.attachmentsDirectory()).path,
        attachmentsName: UserDatabase.attachmentsFolder,
      );
      final day = _clock.now().toLocal().toIso8601String().substring(0, 10);
      return await _dialogs.save(
        path: target,
        fileName: 'Halia-backup-$day.$extension',
      );
    } finally {
      await _database.clearStaging();
    }
  }

  @override
  Future<BackupSummary?> openBackup() async {
    final content = await _dialogs.open();
    if (content == null) return null;
    final staging = await _database.newStaging();
    try {
      final picked = File(_in(staging, 'picked.$extension'));
      final sink = picked.openWrite();
      try {
        await sink.addStream(content);
      } finally {
        await sink.close();
      }
      final count = await BackupArchive.unpack(
        source: picked.path,
        into: staging.path,
        databaseName: UserDatabase.fileName,
        attachmentsName: UserDatabase.attachmentsFolder,
      );
      await picked.delete();
      return BackupSummary(
        createdAt: await _database.inspectStaged(),
        attachmentCount: count,
      );
    } catch (_) {
      await _database.clearStaging();
      rethrow;
    }
  }

  @override
  Future<void> discardBackup() => _database.clearStaging();
}
