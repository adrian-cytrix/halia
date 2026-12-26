import 'dart:io';

import 'package:cocoon/cocoon.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/data/cocoon/docs/docs.dart';
import 'package:halia/data/cocoon/user_database.dart';
import 'package:halia/domain/models/account.dart' show AccountType;

void main() {
  test(
    'a file from before transfers were recorded opens and keeps its data',
    () async {
      final dir = await Directory.systemTemp.createTemp('halia_upgrade_');
      addTearDown(() => dir.delete(recursive: true));
      final udb = UserDatabase()
        ..directoryOverride = dir
        ..strictIndexes = true;
      final path = await udb.path();
      final now = DateTime.utc(2026, 11, 22);

      // Schema version 2 had every collection except transfers.
      final old = await Cocoon.open(
        path,
        collections: [
          for (final c in UserDatabase.collections)
            if (!identical(c, transfers)) c,
        ],
        schemaVersion: 2,
      );
      await old
          .collection(accounts)
          .doc('a1')
          .set(
            AccountDoc(
              name: 'Wallet',
              type: AccountType.wallet,
              balanceMinor: 1000,
              currency: 'PHP',
              iconKey: 'wallet',
              colorHex: 0,
              createdAt: now,
              updatedAt: now,
            ),
          );
      await old.close();

      final db = await udb.open();
      addTearDown(db.close);
      final a = await db.collection(accounts).doc('a1').get();
      expect(a?.data.balanceMinor, 1000);
      expect(
        (await db.collection(transfers).orderBy(TransferDoc$.occurredAt).get())
            .docs,
        isEmpty,
      );
    },
  );

  test('a file from before loans opens with no loans', () async {
    final dir = await Directory.systemTemp.createTemp('halia_upgrade_');
    addTearDown(() => dir.delete(recursive: true));
    final udb = UserDatabase()
      ..directoryOverride = dir
      ..strictIndexes = true;
    final old = await Cocoon.open(
      await udb.path(),
      collections: [
        for (final c in UserDatabase.collections)
          if (!identical(c, loans)) c,
      ],
      schemaVersion: 3,
    );
    await old.close();

    final db = await udb.open();
    addTearDown(db.close);
    expect(
      (await db.collection(loans).orderBy(LoanDoc$.name).get()).docs,
      isEmpty,
    );
  });

  test('a file from before attachments opens with none', () async {
    final dir = await Directory.systemTemp.createTemp('halia_upgrade_');
    addTearDown(() => dir.delete(recursive: true));
    final udb = UserDatabase()
      ..directoryOverride = dir
      ..strictIndexes = true;
    final old = await Cocoon.open(
      await udb.path(),
      collections: [
        for (final c in UserDatabase.collections)
          if (!identical(c, attachments)) c,
      ],
      schemaVersion: 11,
    );
    await old.close();

    final db = await udb.open();
    addTearDown(db.close);
    expect(
      (await db.collection(attachments).orderBy(AttachmentDoc$.addedAt).get())
          .docs,
      isEmpty,
    );
  });

  test('a file from before ipon challenges opens with none', () async {
    final dir = await Directory.systemTemp.createTemp('halia_upgrade_');
    addTearDown(() => dir.delete(recursive: true));
    final udb = UserDatabase()
      ..directoryOverride = dir
      ..strictIndexes = true;
    final old = await Cocoon.open(
      await udb.path(),
      collections: [
        for (final c in UserDatabase.collections)
          if (!identical(c, savings_challenges) && !identical(c, savings_ticks))
            c,
      ],
      schemaVersion: 13,
    );
    await old.close();

    final db = await udb.open();
    addTearDown(db.close);
    expect(
      (await db
              .collection(savings_challenges)
              .orderBy(SavingsChallengeDoc$.startOn, descending: true)
              .get())
          .docs,
      isEmpty,
    );
  });

  test('a file from before reconciliations opens with none', () async {
    final dir = await Directory.systemTemp.createTemp('halia_upgrade_');
    addTearDown(() => dir.delete(recursive: true));
    final udb = UserDatabase()
      ..directoryOverride = dir
      ..strictIndexes = true;
    final old = await Cocoon.open(
      await udb.path(),
      collections: [
        for (final c in UserDatabase.collections)
          if (!identical(c, reconciliations) && !identical(c, cleared_entries))
            c,
      ],
      schemaVersion: 12,
    );
    await old.close();

    final db = await udb.open();
    addTearDown(db.close);
    expect(
      (await db
              .collection(reconciliations)
              .where(ReconciliationDoc$.accountId.isEqualTo('a1'))
              .get())
          .docs,
      isEmpty,
    );
  });
}
