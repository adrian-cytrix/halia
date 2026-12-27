/// Opens and closes the app's on-device session (its Cocoon file plus the
/// session-scoped repositories).
abstract class SessionGateway {
  /// Opens the session. If a restore was cut off or failed, the data it was
  /// replacing is put back first.
  Future<void> open();
  Future<void> close();

  /// Closes the session and deletes the data file on this device.
  Future<void> deleteLocalData();

  /// Closes the session, replaces this device's data with the backup that
  /// `BackupRepository.openBackup` made ready, and opens it. If it
  /// throws, [open] brings the old data back.
  Future<void> restoreBackup();
}
