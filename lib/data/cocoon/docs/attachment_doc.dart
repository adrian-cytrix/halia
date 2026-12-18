import 'dart:typed_data';

import 'package:cocoon/cocoon.dart';

part 'attachment_doc.cocoon.dart';

/// A file kept with an expense or income (a receipt, a payslip).
///
/// Only the record lives in Cocoon: the file is stored beside the database
/// in the attachments folder as [storedName], as Cocoon advises for large
/// binaries.
@Collection('attachments')
@Index(['addedAt'])
@Index(['ownerId'])
class AttachmentDoc {
  const AttachmentDoc({
    required this.ownerId,
    required this.fileName,
    required this.storedName,
    required this.sizeBytes,
    required this.addedAt,
  });

  /// The expense or income id.
  final String ownerId;

  /// The original file name.
  final String fileName;

  /// The file's name inside the attachments folder.
  final String storedName;
  final int sizeBytes;

  /// UTC instant.
  final DateTime addedAt;
}
