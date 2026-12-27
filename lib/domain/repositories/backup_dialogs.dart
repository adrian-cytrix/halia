import 'dart:typed_data';

/// The system's own "save" and "open" dialogs, for backup files.
abstract class BackupDialogs {
  /// Asks where to save the file at [path] and writes it there. False if
  /// the user cancelled.
  Future<bool> save({required String path, required String fileName});

  /// Asks for a file; its content, or null if the user cancelled.
  Future<Stream<Uint8List>?> open();
}
