import '../models/backup_summary.dart';

/// Backups of everything Halia stores: the records and the attached files,
/// in one file that opens on any device Halia runs on. API keys are not in
/// it.
abstract class BackupRepository {
  /// Makes a backup and asks where to save it. False if the user cancelled.
  Future<bool> saveBackup();

  /// Asks for a backup file, checks it and keeps it ready for
  /// `SessionGateway.restoreBackup`. Null if the user cancelled. Nothing on
  /// this device changes yet.
  Future<BackupSummary?> openBackup();

  /// Forgets the backup [openBackup] made ready.
  Future<void> discardBackup();
}
