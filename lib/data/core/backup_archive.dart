import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';

import '../../domain/failures.dart';

/// Packs and unpacks a backup file: a zip with the database copy and the
/// attached files. Both run on their own isolate, one entry at a time.
abstract final class BackupArchive {
  /// Stored names are an id and an extension (see
  /// `CocoonAttachmentRepository`), so anything with a path in it is not
  /// ours.
  static final _attachmentName = RegExp(r'^[A-Za-z0-9_-]+(\.[A-Za-z0-9]+)?$');

  /// Writes [database] as [databaseName], and the files in [attachments]
  /// under [attachmentsName], to a new zip at [target].
  static Future<void> pack({
    required String target,
    required String database,
    required String databaseName,
    required String attachments,
    required String attachmentsName,
  }) => Isolate.run(() {
    final zip = ZipFileEncoder()..create(target);
    try {
      zip.addFileSync(File(database), databaseName);
      final folder = Directory(attachments);
      if (folder.existsSync()) {
        for (final file in folder.listSync().whereType<File>()) {
          final name = file.uri.pathSegments.last;
          if (_attachmentName.hasMatch(name)) {
            zip.addFileSync(file, '$attachmentsName/$name');
          }
        }
      }
    } finally {
      zip.closeSync();
    }
  });

  /// Unpacks the zip at [source] into the existing folder [into], which has
  /// an [attachmentsName] folder; the number of attached files. Throws a
  /// [ValidationFailure] when it isn't a whole Halia backup.
  static Future<int> unpack({
    required String source,
    required String into,
    required String databaseName,
    required String attachmentsName,
  }) async {
    final count = await Isolate.run(() {
      final input = InputFileStream(source);
      try {
        final archive = ZipDecoder().decodeStream(
          input,
          verify: true,
          throwOnError: true,
        );
        var files = 0;
        var hasDatabase = false;
        for (final entry in archive) {
          if (!entry.isFile) continue;
          final parts = entry.name.split('/');
          final String path;
          if (entry.name == databaseName) {
            hasDatabase = true;
            path = '$into/$databaseName';
          } else if (parts.length == 2 &&
              parts.first == attachmentsName &&
              _attachmentName.hasMatch(parts.last)) {
            files++;
            path = '$into/$attachmentsName/${parts.last}';
          } else {
            continue;
          }
          final output = OutputFileStream(path);
          try {
            entry.writeContent(output);
          } finally {
            output.closeSync();
          }
        }
        return hasDatabase ? files : null;
      } on ArchiveException {
        return null;
      } finally {
        input.closeSync();
      }
    });
    if (count == null) {
      throw const ValidationFailure(
        "That file isn't a Halia backup, or part of it is missing.",
      );
    }
    return count;
  }
}
