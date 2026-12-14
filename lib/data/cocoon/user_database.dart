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
  ];

  static const fileName = 'halia.cocoon';

  Future<String> path() async {
    final dir = directoryOverride ?? await getApplicationSupportDirectory();
    return '${dir.path}/$fileName';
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

  /// "Delete my data on this device". Call only while the file is closed.
  Future<void> deleteFile() async {
    final base = await path();
    for (final suffix in ['', '-wal', '-shm']) {
      final f = File('$base$suffix');
      if (await f.exists()) await f.delete();
    }
  }
}
