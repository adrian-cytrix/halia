import 'dart:typed_data';

import '../models/attachment.dart';

/// Receipts, payslips and other files kept with expenses and incomes.
/// Every method may throw a `Failure`.
abstract class AttachmentRepository {
  /// Every attachment, oldest first.
  Stream<List<Attachment>> watchAttachments();

  /// Stores a copy of [bytes] as [fileName] for the expense or income
  /// [ownerId].
  Future<void> addAttachment({
    required String ownerId,
    required String fileName,
    required Uint8List bytes,
  });

  /// Removes one attachment and its stored file.
  Future<void> deleteAttachment(String id);

  /// Removes every attachment of [ownerId], e.g. after it was deleted.
  Future<void> deleteAttachmentsOf(String ownerId);

  /// Deletes stored files that no attachment points to (left behind by a
  /// crash between writing a file and saving its record).
  Future<void> removeStrayFiles();
}

/// Opens a stored file in the app the device uses for its type.
abstract class FileOpener {
  /// Throws a `Failure` when no app can open it.
  Future<void> open(String path);
}
