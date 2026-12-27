import 'dart:io';

import 'package:cocoon/cocoon.dart';
import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';
import 'package:path_provider/path_provider.dart';

import '../../cocoon_schema.g.dart';
import '../../domain/failures.dart';
import 'docs/docs.dart';

/// Opens and deletes the app's Cocoon file, `halia.cocoon` in the
/// app-support directory. All data lives on this device only.
///
/// This is the only place that opens a Cocoon file.
@lazySingleton
class UserDatabase {
  UserDatabase();

  /// Test hook: where files go instead of the app-support directory.
  @visibleForTesting
  Directory? directoryOverride;

  /// Test hook: throw on unindexed queries even in debug, as release does.
  @visibleForTesting
  bool strictIndexes = false;

  /// Every collection, registered exactly once.
  static const collections = <CollectionAdapter<Object?>>[
    accounts,
    expenses,
    incomes,
    budgets,
    expense_categories,
    income_categories,
    stock_transactions,
    transfers,
    loans,
    loan_entries,
    assets,
    attachments,
    reconciliations,
    cleared_entries,
    savings_challenges,
    savings_ticks,
  ];

  static const fileName = 'halia.cocoon';

  /// Receipts and payslips are stored as files in this folder, beside the
  /// database file.
  static const attachmentsFolder = 'halia-attachments';

  Future<Directory> _directory() async =>
      directoryOverride ?? await getApplicationSupportDirectory();

  Future<String> path() async => '${(await _directory()).path}/$fileName';

  /// The folder for attached files; created on first use.
  Future<Directory> attachmentsDirectory() async {
    final dir = Directory(
      '${(await _directory()).path}${Platform.pathSeparator}$attachmentsFolder',
    );
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<Cocoon> open() async => Cocoon.open(
    await path(),
    collections: collections,
    schemaVersion: cocoonSchemaVersion,
    preloadPrefs: true,
    options: CocoonOptions(
      isolate: CocoonIsolate.auto,
      onMissingIndex: kDebugMode && !strictIndexes
          ? MissingIndexMode.scanAndWarn
          : MissingIndexMode.throwError,
    ),
  );

  /// Where a restore keeps what it needs, beside the database so that files
  /// can be moved into place: the unpacked backup, the data it replaces and
  /// the marker that says a restore is under way.
  static const _stagingFolder = 'halia-restore';
  static const _marker = 'halia-restore.pending';
  static const _previous = '.before-restore';
  static const _sidecars = ['-wal', '-shm', '-journal'];

  Future<String> _inside(String name) async =>
      '${(await _directory()).path}${Platform.pathSeparator}$name';

  /// The folder a backup is made in or unpacked to, new and empty, with an
  /// [attachmentsFolder] inside.
  Future<Directory> newStaging() async {
    await clearStaging();
    final staging = Directory(await _inside(_stagingFolder));
    await Directory(
      '${staging.path}${Platform.pathSeparator}$attachmentsFolder',
    ).create(recursive: true);
    return staging;
  }

  Future<void> clearStaging() async =>
      _deleteFolder(Directory(await _inside(_stagingFolder)));

  /// Checks the unpacked database in the staging folder; when it was made.
  Future<DateTime> inspectStaged() async {
    final staged =
        '${await _inside(_stagingFolder)}${Platform.pathSeparator}$fileName';
    final BackupInfo info;
    try {
      info = await Cocoon.inspectBackup(staged);
    } on BackupFormatTooNewException {
      throw _tooNew;
    } on NotCocoonBackupException {
      throw _notABackup;
    } on BackupDamagedException {
      throw _notABackup;
    }
    if ((info.schemaVersion ?? 0) > cocoonSchemaVersion) throw _tooNew;
    return info.createdAt.toLocal();
  }

  static const _tooNew = ValidationFailure(
    'That backup is from a newer Halia. Update Halia on this device first.',
  );
  static const _notABackup = ValidationFailure(
    "That file isn't a Halia backup, or it is damaged.",
  );

  /// Puts the staged backup in place of the current data, which is kept
  /// until [finishRestore]. Call only while the file is closed. After a
  /// failure or a crash, [undoUnfinishedRestore] puts everything back.
  Future<void> swapInBackup() async {
    final staging = await _inside(_stagingFolder);
    final staged = '$staging${Platform.pathSeparator}$fileName';
    if (!await File(staged).exists()) {
      throw const StorageFailure('no backup is ready to restore');
    }
    final current = await attachmentsDirectory();
    // Leftovers of a finished restore, which would look like this one's.
    await _deletePrevious();
    await File(await _inside(_marker)).writeAsString('', flush: true);
    await current.rename('${current.path}$_previous');
    await Directory('$staging${Platform.pathSeparator}$attachmentsFolder')
        .rename(current.path);
    // Moves the current file to `halia.cocoon.before-restore`.
    await Cocoon.restoreBackup(
      backup: staged,
      path: await path(),
      collections: collections,
      schemaVersion: cocoonSchemaVersion,
    );
  }

  /// The restored data opened: drops the data it replaced.
  Future<void> finishRestore() async {
    // Without the marker the restore counts as done, whatever is left.
    await _deleteFile(await _inside(_marker));
    await _clearLeftovers();
  }

  /// A file another app still holds open must not fail a restore that is
  /// done, or keep Halia from opening; the next start tries again.
  Future<void> _clearLeftovers() async {
    try {
      await _deletePrevious();
      await clearStaging();
    } on FileSystemException catch (e) {
      debugPrint('Restore leftovers not cleared: ${e.osError}');
    }
  }

  /// Puts back the data of a restore that didn't reach [finishRestore], and
  /// clears what a finished one or a cancelled backup left. Call only while
  /// the file is closed.
  Future<void> undoUnfinishedRestore() async {
    final marker = File(await _inside(_marker));
    if (await marker.exists()) {
      final base = await path();
      if (await File('$base$_previous').exists()) {
        // The main file goes last each way: while it is missing, the files
        // beside it belong to the old data.
        if (await File(base).exists()) {
          for (final suffix in _sidecars) {
            await _deleteFile('$base$suffix');
          }
          await _deleteFile(base);
        }
        for (final suffix in [..._sidecars, '']) {
          final old = File('$base$_previous$suffix');
          if (await old.exists()) await old.rename('$base$suffix');
        }
      }
      final files = await _inside(attachmentsFolder);
      final old = Directory('$files$_previous');
      if (await old.exists()) {
        await _deleteFolder(Directory(files));
        await old.rename(files);
      }
      await marker.delete();
    }
    await _clearLeftovers();
  }

  Future<void> _deletePrevious() async {
    final base = await path();
    for (final suffix in ['', ..._sidecars]) {
      await _deleteFile('$base$_previous$suffix');
    }
    await _deleteFile('$base.restoring');
    await _deleteFolder(
      Directory('${await _inside(attachmentsFolder)}$_previous'),
    );
  }

  static Future<void> _deleteFile(String path) async {
    final f = File(path);
    if (await f.exists()) await f.delete();
  }

  static Future<void> _deleteFolder(Directory dir) async {
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  /// "Delete my data on this device", attached files included. Call only
  /// while the file is closed.
  Future<void> deleteFile() async {
    final base = await path();
    for (final suffix in ['', '-wal', '-shm']) {
      await _deleteFile('$base$suffix');
    }
    await _deleteFolder(Directory(await _inside(attachmentsFolder)));
    await _deletePrevious();
    await clearStaging();
  }
}
