import 'package:cocoon/cocoon.dart';

import '../../../domain/money/money.dart';
import '../../repositories/cocoon_settings_repository.dart';
import '../docs/docs.dart';

/// One-time fix-up: relabels every account, expense, income and budget as
/// PHP, keeping the numbers the user typed. Records made while the default
/// was USD were meant as pesos.
///
/// Runs once per file (guarded by [doneFlag]) and in one batch, so it either
/// fully applies or not at all.
abstract final class RelabelToPhp {
  static const doneFlag = 'relabeled_to_php';

  static Future<void> runOnce(Cocoon db, {DateTime? now}) async {
    if (await db.prefs.getBool(doneFlag) ?? false) return;
    final at = (now ?? DateTime.now()).toUtc();
    const php = Currency.php;

    int convert(int minor, String code) {
      final from = Currency.values[code];
      if (from == null || from == php) return minor;
      // Same number, PHP scale. Scales only grow (JPY 0 → 2), so it's exact.
      return MoneyCodec.encode(
        MoneyCodec.decode(minor, scale: from.scale),
        scale: php.scale,
      );
    }

    final batch = db.batch();
    for (final s in (await db.collection(accounts).get()).docs) {
      if (s.data.currency == php.code) continue;
      batch.set(
        s.ref,
        s.data.copyWith(
          balanceMinor: convert(s.data.balanceMinor, s.data.currency),
          currency: php.code,
          updatedAt: at,
        ),
      );
    }
    for (final s in (await db.collection(expenses).get()).docs) {
      if (s.data.currency == php.code) continue;
      batch.set(
        s.ref,
        s.data.copyWith(
          amountMinor: convert(s.data.amountMinor, s.data.currency),
          currency: php.code,
          updatedAt: at,
        ),
      );
    }
    for (final s in (await db.collection(incomes).get()).docs) {
      if (s.data.currency == php.code) continue;
      batch.set(
        s.ref,
        s.data.copyWith(
          amountMinor: convert(s.data.amountMinor, s.data.currency),
          currency: php.code,
          updatedAt: at,
        ),
      );
    }
    for (final s in (await db.collection(budgets).get()).docs) {
      if (s.data.currency == php.code) continue;
      batch.set(
        s.ref,
        s.data.copyWith(
          targetAmountMinor: convert(s.data.targetAmountMinor, s.data.currency),
          currency: php.code,
          updatedAt: at,
        ),
      );
    }
    batch.prefs.setString(CocoonSettingsRepository.currencyKey, php.code);
    batch.prefs.setBool(doneFlag, true);
    await batch.commit();
  }
}
