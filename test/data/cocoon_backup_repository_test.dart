import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:cocoon/cocoon.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/cocoon_schema.g.dart';
import 'package:halia/data/cocoon/user_database.dart';
import 'package:halia/data/repositories/cocoon_attachment_repository.dart';
import 'package:halia/data/repositories/cocoon_backup_repository.dart';
import 'package:halia/domain/clock.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/repositories/backup_dialogs.dart';

/// Stands in for the system dialogs: "saves" to memory, "opens" [picked].
class _Dialogs implements BackupDialogs {
  Uint8List? saved;
  String? savedName;
  bool cancel = false;
  Uint8List? picked;

  @override
  Future<bool> save({required String path, required String fileName}) async {
    if (cancel) return false;
    saved = await File(path).readAsBytes();
    savedName = fileName;
    return true;
  }

  @override
  Future<Stream<Uint8List>?> open() async =>
      picked == null ? null : Stream.value(picked!);
}

/// One device: a folder with a database and attachments.
class _Device {
  _Device._(this.dir, this.udb);

  final Directory dir;
  final UserDatabase udb;
  final dialogs = _Dialogs();
  final clock = FixedClock(DateTime.utc(2026, 12, 28, 4));
  Cocoon? db;

  static Future<_Device> create() async {
    final dir = await Directory.systemTemp.createTemp('halia_backup_');
    final d = _Device._(dir, UserDatabase()..directoryOverride = dir);
    await d.open();
    return d;
  }

  Future<void> open() async => db = await udb.open();

  Future<void> close() async {
    await db?.close();
    db = null;
  }

  CocoonAttachmentRepository get files =>
      CocoonAttachmentRepository(db!, udb, clock);

  CocoonBackupRepository get backups =>
      CocoonBackupRepository(db!, udb, dialogs, clock);

  Future<void> addFile(String name, int byte) => files.addAttachment(
    ownerId: 'e1',
    fileName: name,
    bytes: Uint8List.fromList(List.filled(5000, byte)),
  );

  /// Each attached file's name with its first byte.
  Future<Map<String, int>> content() async => {
    for (final a in await files.watchAttachments().first)
      a.fileName: (await File(a.path).readAsBytes()).first,
  };

  /// What is in the folder besides the data itself.
  List<String> leftovers() => [
    for (final e in dir.listSync()) e.path.split(Platform.pathSeparator).last,
  ].where((n) => n.contains('restore') || n.contains('restoring')).toList();

  Future<void> dispose() async {
    await close();
    await dir.delete(recursive: true);
  }
}

void main() {
  late _Device computer;
  late _Device phone;

  setUp(() async {
    computer = await _Device.create();
    phone = await _Device.create();
    await computer.addFile('lunch.pdf', 1);
    await computer.addFile('payslip.pdf', 2);
    await phone.addFile('phone.pdf', 9);
  });

  tearDown(() async {
    await computer.dispose();
    await phone.dispose();
  });

  Future<void> pickComputersBackup() async {
    expect(await computer.backups.saveBackup(), isTrue);
    phone.dialogs.picked = computer.dialogs.saved;
  }

  test('a backup moves records and files to another device', () async {
    await pickComputersBackup();
    expect(computer.dialogs.savedName, 'Halia-backup-2026-12-28.halia');
    expect(computer.leftovers(), isEmpty);

    final summary = await phone.backups.openBackup();
    expect(summary!.attachmentCount, 2);
    expect(DateTime.now().difference(summary.createdAt).inMinutes, 0);
    // Only looking so far.
    expect(await phone.content(), {'phone.pdf': 9});

    await phone.close();
    await phone.udb.swapInBackup();
    await phone.open();
    await phone.udb.finishRestore();
    expect(await phone.content(), {'lunch.pdf': 1, 'payslip.pdf': 2});
    expect(phone.leftovers(), isEmpty);

    // It is an ordinary database afterwards.
    await phone.addFile('new.pdf', 3);
    await phone.close();
    await phone.udb.undoUnfinishedRestore();
    await phone.open();
    expect((await phone.content()).keys, hasLength(3));
  });

  test('a cancelled save or open changes nothing', () async {
    computer.dialogs.cancel = true;
    expect(await computer.backups.saveBackup(), isFalse);
    expect(computer.leftovers(), isEmpty);
    expect(await phone.backups.openBackup(), isNull);
    expect(await phone.content(), {'phone.pdf': 9});
  });

  test('discarding an opened backup clears it', () async {
    await pickComputersBackup();
    await phone.backups.openBackup();
    await phone.backups.discardBackup();
    expect(phone.leftovers(), isEmpty);
    await phone.close();
    await expectLater(phone.udb.swapInBackup(), throwsA(isA<StorageFailure>()));
    await phone.open();
    expect(await phone.content(), {'phone.pdf': 9});
  });

  test(
    'a restore cut off after the swap is undone at the next start',
    () async {
      await pickComputersBackup();
      await phone.backups.openBackup();
      await phone.close();
      await phone.udb.swapInBackup();
      // The app dies here; the next start undoes the swap before opening.
      await phone.udb.undoUnfinishedRestore();
      await phone.open();
      expect(await phone.content(), {'phone.pdf': 9});
      expect(phone.leftovers(), isEmpty);
    },
  );

  test('a restore cut off half-way is undone at the next start', () async {
    await phone.close();
    final base = await phone.udb.path();
    // The files had moved and the database had just been set aside, its log
    // still beside where it was.
    await File('${phone.dir.path}/halia-restore.pending').writeAsString('');
    final files = await phone.udb.attachmentsDirectory();
    await files.rename('${files.path}.before-restore');
    await Directory(files.path).create();
    await File(base).rename('$base.before-restore');
    final log = File('$base-wal');
    if (!log.existsSync()) await log.writeAsBytes(const []);

    await phone.udb.undoUnfinishedRestore();
    expect(log.existsSync(), isTrue);
    await phone.open();
    expect(await phone.content(), {'phone.pdf': 9});
  });

  test('refuses files that are not whole Halia backups', () async {
    Future<void> refused(List<int> bytes) async {
      phone.dialogs.picked = Uint8List.fromList(bytes);
      await expectLater(
        phone.backups.openBackup(),
        throwsA(isA<ValidationFailure>()),
      );
      expect(phone.leftovers(), isEmpty);
    }

    await refused(const []);
    await refused(List.filled(4000, 65));
    // A zip of something else.
    await refused(
      ZipEncoder().encodeBytes(
        Archive()..add(ArchiveFile.string('notes.txt', 'hello')),
      ),
    );
    // The right name, but not a database.
    await refused(
      ZipEncoder().encodeBytes(
        Archive()..add(ArchiveFile.string('halia.cocoon', 'hello')),
      ),
    );
    await computer.backups.saveBackup();
    final whole = computer.dialogs.saved!;
    // A download that stopped early, and one damaged on the way.
    await refused(whole.sublist(0, whole.length ~/ 2));
    final damaged = Uint8List.fromList(whole);
    for (var i = 200; i < 400; i++) {
      damaged[i] ^= 0xFF;
    }
    await refused(damaged);
    expect(await phone.content(), {'phone.pdf': 9});
  });

  test('ignores entries that would land outside the folder', () async {
    await computer.backups.saveBackup();
    final zip = ZipDecoder().decodeBytes(computer.dialogs.saved!)
      ..add(ArchiveFile.string('../evil.txt', 'x'))
      ..add(ArchiveFile.string('halia-attachments/../../evil.txt', 'x'))
      ..add(ArchiveFile.string(r'halia-attachments/..\evil.txt', 'x'));
    phone.dialogs.picked = ZipEncoder().encodeBytes(zip);
    final summary = await phone.backups.openBackup();
    expect(summary!.attachmentCount, 2);
    expect(File('${phone.dir.path}/evil.txt').existsSync(), isFalse);
    expect(File('${phone.dir.parent.path}/evil.txt').existsSync(), isFalse);
  });

  test('refuses a backup from a newer Halia', () async {
    final dir = await Directory.systemTemp.createTemp('halia_newer_');
    addTearDown(() => dir.delete(recursive: true));
    final newer = await Cocoon.open(
      '${dir.path}/db',
      collections: UserDatabase.collections,
      schemaVersion: cocoonSchemaVersion + 1,
    );
    await newer.backupTo('${dir.path}/copy');
    await newer.close();
    phone.dialogs.picked = ZipEncoder().encodeBytes(
      Archive()..add(
        ArchiveFile.bytes(
          UserDatabase.fileName,
          await File('${dir.path}/copy').readAsBytes(),
        ),
      ),
    );
    await expectLater(
      phone.backups.openBackup(),
      throwsA(
        isA<ValidationFailure>().having(
          (f) => f.userMessage,
          'message',
          contains('Update Halia'),
        ),
      ),
    );
  });

  test('deleting my data takes restore leftovers with it', () async {
    await pickComputersBackup();
    await phone.backups.openBackup();
    await phone.close();
    await phone.udb.swapInBackup();
    await phone.udb.deleteFile();
    await phone.udb.undoUnfinishedRestore();
    await phone.open();
    expect(await phone.content(), isEmpty);
    expect(phone.leftovers(), isEmpty);
  });
}
