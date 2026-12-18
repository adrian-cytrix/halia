import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:halia/data/cocoon/user_database.dart';
import 'package:halia/data/repositories/cocoon_attachment_repository.dart';
import 'package:halia/domain/clock.dart';
import 'package:halia/domain/failures.dart';

import 'cocoon_test_db.dart';

void main() {
  final clock = FixedClock(DateTime.utc(2026, 12, 18, 8));
  late TestDb t;
  late UserDatabase udb;
  late CocoonAttachmentRepository repo;
  final pdf = Uint8List.fromList(List.filled(2048, 7));

  setUp(() async {
    t = await TestDb.open();
    udb = UserDatabase()..directoryOverride = t.dir;
    repo = CocoonAttachmentRepository(t.db, udb, clock);
  });

  tearDown(() => t.close());

  Future<List<String>> storedFiles() async => [
    for (final f in (await udb.attachmentsDirectory()).listSync())
      f.uri.pathSegments.last,
  ];

  test('stores the file beside the database and lists it', () async {
    await repo.addAttachment(
      ownerId: 'e1',
      fileName: 'Payslip Nov.PDF',
      bytes: pdf,
    );
    final all = await repo.watchAttachments().first;
    final a = all.single;
    expect(a.ownerId, 'e1');
    expect(a.fileName, 'Payslip Nov.PDF');
    expect(a.extension, 'pdf');
    expect(a.isImage, isFalse);
    expect(a.sizeBytes, 2048);
    expect(a.addedAt, clock.now().toLocal());
    expect(await File(a.path).readAsBytes(), pdf);
    expect(a.path, startsWith((await udb.attachmentsDirectory()).path));
    expect(await storedFiles(), ['${a.id}.pdf']);
  });

  test('deleting one removes its record and file', () async {
    await repo.addAttachment(ownerId: 'e1', fileName: 'a.jpg', bytes: pdf);
    await repo.addAttachment(ownerId: 'e1', fileName: 'b.png', bytes: pdf);
    // Both share the fixed clock's addedAt, so list order is not defined:
    // pick by name.
    final all = await repo.watchAttachments().first;
    final a = all.singleWhere((x) => x.fileName == 'a.jpg');
    await repo.deleteAttachment(a.id);
    final left = await repo.watchAttachments().first;
    expect(left.map((x) => x.fileName), ['b.png']);
    expect(await storedFiles(), [File(left.single.path).uri.pathSegments.last]);
    // Deleting again is a no-op.
    await repo.deleteAttachment(a.id);
  });

  test('deleting an owner\'s files keeps the others', () async {
    await repo.addAttachment(ownerId: 'e1', fileName: 'a.jpg', bytes: pdf);
    await repo.addAttachment(ownerId: 'e1', fileName: 'b.pdf', bytes: pdf);
    await repo.addAttachment(ownerId: 'i1', fileName: 'slip.pdf', bytes: pdf);
    await repo.deleteAttachmentsOf('e1');
    final left = await repo.watchAttachments().first;
    expect(left.map((a) => a.ownerId), ['i1']);
    expect(await storedFiles(), hasLength(1));
    await repo.deleteAttachmentsOf('nobody');
  });

  test('stray files are tidied, attached ones kept', () async {
    await repo.addAttachment(ownerId: 'e1', fileName: 'a.jpg', bytes: pdf);
    final dir = await udb.attachmentsDirectory();
    await File('${dir.path}/left-behind.jpg').writeAsBytes(pdf);
    await repo.removeStrayFiles();
    final kept = (await repo.watchAttachments().first).single;
    expect(await storedFiles(), ['${kept.id}.jpg']);
  });

  test('refuses empty, oversized and ownerless files', () async {
    await expectLater(
      repo.addAttachment(ownerId: 'e1', fileName: 'x.pdf', bytes: Uint8List(0)),
      throwsA(isA<ValidationFailure>()),
    );
    await expectLater(
      repo.addAttachment(
        ownerId: 'e1',
        fileName: 'x.pdf',
        bytes: Uint8List(25 * 1024 * 1024 + 1),
      ),
      throwsA(isA<ValidationFailure>()),
    );
    await expectLater(
      repo.addAttachment(ownerId: '', fileName: 'x.pdf', bytes: pdf),
      throwsA(isA<ValidationFailure>()),
    );
    expect(await repo.watchAttachments().first, isEmpty);
    expect(await storedFiles(), isEmpty);
  });

  test('delete my data removes the attachments folder too', () async {
    await repo.addAttachment(ownerId: 'e1', fileName: 'a.jpg', bytes: pdf);
    await t.db.close();
    await udb.deleteFile();
    expect(
      await Directory('${t.dir.path}/${UserDatabase.attachmentsFolder}')
          .exists(),
      isFalse,
    );
    // Reopen so tearDown can close it.
    t = await TestDb.reopen(t.dir);
  });
}
