import 'dart:io';

import 'package:cocoon/cocoon.dart';
import 'package:halia/data/cocoon/user_database.dart';

/// Opens a fresh Cocoon file in a temp directory. Call [close] in tearDown.
class TestDb {
  TestDb._(this.dir, this.db);

  final Directory dir;
  final Cocoon db;

  static Future<TestDb> open() async {
    final dir = await Directory.systemTemp.createTemp('halia_test_');
    final udb = UserDatabase()
      ..directoryOverride = dir
      // Release builds throw on unindexed queries; catch that in tests.
      ..strictIndexes = true;
    return TestDb._(dir, await udb.open());
  }

  /// Opens the file in [dir] again, e.g. after closing it in a test.
  static Future<TestDb> reopen(Directory dir) async {
    final udb = UserDatabase()
      ..directoryOverride = dir
      ..strictIndexes = true;
    return TestDb._(dir, await udb.open());
  }

  Future<void> close() async {
    await db.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}
