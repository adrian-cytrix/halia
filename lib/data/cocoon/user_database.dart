import 'dart:io';

import 'package:cocoon/cocoon.dart';
import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';
import 'package:path_provider/path_provider.dart';

import '../../cocoon_schema.g.dart';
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

  /// "Delete my data on this device", attached files included. Call only
  /// while the file is closed.
  Future<void> deleteFile() async {
    final base = await path();
    for (final suffix in ['', '-wal', '-shm']) {
      final f = File('$base$suffix');
      if (await f.exists()) await f.delete();
    }
    final files = Directory(
      '${(await _directory()).path}${Platform.pathSeparator}$attachmentsFolder',
    );
    if (await files.exists()) await files.delete(recursive: true);
  }
}
