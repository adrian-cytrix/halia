import 'dart:io';

import 'package:cocoon/cocoon.dart';

import '../../domain/models/attachment.dart';
import '../cocoon/docs/attachment_doc.dart';

extension AttachmentDocToDomain on DocSnapshot<AttachmentDoc> {
  /// [directory] is the attachments folder.
  Attachment toDomain(String directory) => Attachment(
    id: id,
    ownerId: data.ownerId,
    fileName: data.fileName,
    sizeBytes: data.sizeBytes,
    addedAt: data.addedAt.toLocal(),
    path: '$directory${Platform.pathSeparator}${data.storedName}',
  );
}
