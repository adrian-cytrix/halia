import 'package:cocoon/cocoon.dart';

import '../../domain/failures.dart';
import '../cocoon/docs/account_doc.dart';

/// Adds [deltaMinor] (in [currency]) to account [accountId] inside [tx].
///
/// With [required] false a missing account (or an empty id, as on some
/// legacy records) is skipped instead of failing the transaction.
Future<void> adjustBalance(
  Cocoon db,
  CocoonTransaction tx, {
  required String accountId,
  required int deltaMinor,
  required String currency,
  required DateTime now,
  bool required = true,
}) async {
  if (deltaMinor == 0 && !required) return;
  if (accountId.isEmpty) {
    if (required) throw const NotFoundFailure('account');
    return;
  }
  final ref = db.collection(accounts).doc(accountId);
  final snap = await tx.get(ref);
  if (snap == null) {
    if (required) throw const NotFoundFailure('account');
    return;
  }
  if (snap.data.currency != currency) {
    throw ValidationFailure(
      'This account uses ${snap.data.currency}, not $currency.',
    );
  }
  await tx.set(
    ref,
    snap.data.copyWith(
      balanceMinor: snap.data.balanceMinor + deltaMinor,
      updatedAt: now.toUtc(),
    ),
  );
}
