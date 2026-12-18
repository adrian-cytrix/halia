import 'dart:io';
import 'dart:typed_data';

import 'package:cocoon/cocoon.dart';
import 'package:injectable/injectable.dart';
import 'package:uuid/uuid.dart';

import '../../domain/clock.dart';
import '../../domain/failures.dart';
import '../../domain/models/attachment.dart';
import '../../domain/repositories/attachment_repository.dart';
import '../cocoon/docs/attachment_doc.dart';
import '../cocoon/user_database.dart';
import '../core/storage_guard.dart';
import '../mappers/attachment_mapper.dart';

/// Attachment records in Cocoon, files in [UserDatabase.attachmentsDirectory].
///
/// A file is written before its record and deleted after it, so a crash
/// leaves at worst a stray file (see [removeStrayFiles]), never a record
/// without its file.
@Scope('session')
@LazySingleton(as: AttachmentRepository)
final class CocoonAttachmentRepository implements AttachmentRepository {
  CocoonAttachmentRepository(this._db, this._database, this._clock);

  final Cocoon _db;
  final UserDatabase _database;
  final Clock _clock;

  CollectionRef<AttachmentDoc> get _attachments => _db.collection(attachments);

  Future<String> _dir() async => (await _database.attachmentsDirectory()).path;

  File _file(String dir, String storedName) =>
      File('$dir${Platform.pathSeparator}$storedName');

  @override
  Stream<List<Attachment>> watchAttachments() => _attachments
      .orderBy(AttachmentDoc$.addedAt)
      .watch()
      .asyncMap((page) async {
        final dir = await _dir();
        return [for (final s in page.docs) s.toDomain(dir)];
      })
      .guarded('watchAttachments');

  @override
  Future<void> addAttachment({
    required String ownerId,
    required String fileName,
    required Uint8List bytes,
  }) async {
    if (ownerId.isEmpty) {
      throw const ValidationFailure('Save the record before attaching files.');
    }
    if (bytes.isEmpty) {
      throw const ValidationFailure('That file is empty.');
    }
    if (bytes.length > Attachment.maxBytes) {
      throw const ValidationFailure(
        'That file is over 25 MB. Attach a smaller copy.',
      );
    }
    final id = const Uuid().v4();
    final ext = Attachment.extensionOf(fileName);
    final storedName = ext.isEmpty ? id : '$id.$ext';
    final name = fileName.trim().isEmpty ? storedName : fileName.trim();
    return guardStorage('addAttachment', () async {
      final file = _file(await _dir(), storedName);
      await file.writeAsBytes(bytes, flush: true);
      try {
        await _attachments
            .doc(id)
            .set(
              AttachmentDoc(
                ownerId: ownerId,
                fileName: name,
                storedName: storedName,
                sizeBytes: bytes.length,
                addedAt: _clock.now().toUtc(),
              ),
            );
      } catch (_) {
        if (await file.exists()) await file.delete();
        rethrow;
      }
    });
  }

  @override
  Future<void> deleteAttachment(String id) =>
      guardStorage('deleteAttachment', () async {
        final ref = _attachments.doc(id);
        final snap = await ref.get();
        if (snap == null) return;
        await ref.delete();
        await _deleteFile(snap.data.storedName);
      });

  @override
  Future<void> deleteAttachmentsOf(String ownerId) =>
      guardStorage('deleteAttachmentsOf', () async {
        final page = await _attachments
            .where(AttachmentDoc$.ownerId.isEqualTo(ownerId))
            .get();
        if (page.docs.isEmpty) return;
        await _db.runTransaction((tx) async {
          for (final s in page.docs) {
            await tx.delete(_attachments.doc(s.id));
          }
        });
        for (final s in page.docs) {
          await _deleteFile(s.data.storedName);
        }
      });

  @override
  Future<void> removeStrayFiles() => guardStorage('removeStrayFiles', () async {
    final dir = Directory(await _dir());
    final page = await _attachments.orderBy(AttachmentDoc$.addedAt).get();
    final kept = {for (final s in page.docs) s.data.storedName};
    await for (final entity in dir.list()) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.last;
      if (!kept.contains(name)) await entity.delete();
    }
  });

  Future<void> _deleteFile(String storedName) async {
    final file = _file(await _dir(), storedName);
    if (await file.exists()) await file.delete();
  }
}
