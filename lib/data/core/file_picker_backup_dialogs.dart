import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:injectable/injectable.dart';

import '../../domain/repositories/backup_dialogs.dart';

@LazySingleton(as: BackupDialogs)
class FilePickerBackupDialogs implements BackupDialogs {
  @override
  Future<bool> save({required String path, required String fileName}) async {
    final saved = await FilePicker.saveFile(
      dialogTitle: 'Save your Halia backup',
      fileName: fileName,
      bytes: await File(path).readAsBytes(),
    );
    return saved != null;
  }

  /// Any file can be picked: phones don't know the `.halia` type, and would
  /// grey the backup out.
  @override
  Future<Stream<Uint8List>?> open() async {
    final file = await FilePicker.pickFile(dialogTitle: 'Open a Halia backup');
    return file?.readAsByteStream();
  }
}
