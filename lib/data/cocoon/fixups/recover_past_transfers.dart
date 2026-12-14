import 'package:cocoon/cocoon.dart';

import '../../../domain/models/transfer.dart';
import '../docs/docs.dart';
import '../../mappers/date_mapping.dart';

/// One-time fix-up: lists transfers made before transfers were recorded.
///
/// Those transfers only changed two balances, so Cocoon's change log holds
/// a commit that wrote exactly two accounts and nothing else. Nothing else
/// in the app does that. The log keeps when it happened and which two
/// accounts, and the account written first is the sender. The amount is
/// not kept anywhere, so the recovered transfer has a zero amount, which
/// the UI shows as "Amount not recorded". Balances are left as they are:
/// they already include these transfers, and deleting a zero transfer
/// moves nothing.
///
/// Runs once per file (guarded by [doneFlag]) in one batch. Only commits
/// before the first recorded transfer are considered.
abstract final class RecoverPastTransfers {
  static const doneFlag = 'recovered_past_transfers';
  static const idPrefix = Transfer.recoveredPrefix;

  static Future<void> runOnce(Cocoon db, {DateTime? now}) async {
    if (await db.prefs.getBool(doneFlag) ?? false) return;
    final at = (now ?? DateTime.now()).toUtc();

    final log = <Change>[];
    var seq = 0;
    while (true) {
      final page = await db.changesSince(seq);
      if (page.isEmpty) break;
      log.addAll(page);
      seq = page.last.seq;
    }
    // A commit's rows share one timestamp.
    final commits = <List<Change>>[];
    for (final c in log) {
      if (commits.isNotEmpty &&
          commits.last.first.at.microsecondsSinceEpoch ==
              c.at.microsecondsSinceEpoch) {
        commits.last.add(c);
      } else {
        commits.add([c]);
      }
    }
    // From the first recorded transfer on, transfers are in the database.
    final firstRecorded = commits.indexWhere(
      (rows) => rows.any((c) => c.path.startsWith('transfers/')),
    );
    final before = firstRecorded < 0
        ? commits
        : commits.sublist(0, firstRecorded);

    final accountDocs = {
      for (final s in (await db.collection(accounts).get()).docs) s.id: s.data,
    };
    final batch = db.batch();
    for (final commit in before) {
      if (commit.length != 2) continue;
      final [a, b] = commit;
      if (a.op != ChangeOp.set || b.op != ChangeOp.set) continue;
      if (!a.path.startsWith('accounts/') || !b.path.startsWith('accounts/')) {
        continue;
      }
      final fromId = a.path.substring('accounts/'.length);
      final toId = b.path.substring('accounts/'.length);
      if (fromId == toId) continue;
      final currency =
          accountDocs[fromId]?.currency ?? accountDocs[toId]?.currency ?? 'PHP';
      batch.set(
        db.collection(transfers).doc('$idPrefix${a.seq}'),
        TransferDoc(
          fromAccountId: fromId,
          toAccountId: toId,
          amountMinor: 0,
          currency: currency,
          occurredAt: a.at.toUtc(),
          occurredOn: localYyyymmdd(a.at),
          createdAt: at,
          updatedAt: at,
        ),
      );
    }
    batch.prefs.setBool(doneFlag, true);
    await batch.commit();
  }
}
