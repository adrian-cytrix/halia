import 'package:cocoon/cocoon.dart';

import '../../domain/failures.dart';
import '../../domain/models/transfer.dart';
import '../cocoon/docs/account_doc.dart';
import '../cocoon/docs/transfer_doc.dart';
import '../mappers/transfer_mapper.dart';

/// Moves [t]'s amount between its accounts and records it, inside [tx].
Future<void> recordTransfer(
  Cocoon db,
  CocoonTransaction tx,
  Transfer t, {
  required DateTime now,
}) async {
  final fromRef = db.collection(accounts).doc(t.fromAccountId);
  final toRef = db.collection(accounts).doc(t.toAccountId);
  final snaps = await tx.getAll([fromRef, toRef]);
  final from = snaps[0];
  final to = snaps[1];
  if (from == null || to == null) throw const NotFoundFailure('account');
  final code = t.amount.currency.code;
  if (from.data.currency != code || to.data.currency != code) {
    throw const ValidationFailure(
      'Both accounts must use the same currency as the amount.',
    );
  }
  if (from.data.balanceMinor < t.amount.minor) {
    throw const ValidationFailure('Insufficient funds.');
  }
  await tx.set(
    fromRef,
    from.data.copyWith(
      balanceMinor: from.data.balanceMinor - t.amount.minor,
      updatedAt: now,
    ),
  );
  await tx.set(
    toRef,
    to.data.copyWith(
      balanceMinor: to.data.balanceMinor + t.amount.minor,
      updatedAt: now,
    ),
  );
  await tx.set(db.collection(transfers).doc(t.id), t.toDoc(now: now));
}

/// Deletes the transfer [snap] and moves its amount back, inside [tx].
Future<void> undoTransfer(
  Cocoon db,
  CocoonTransaction tx,
  DocSnapshot<TransferDoc> snap, {
  required DateTime now,
}) async {
  final amount = snap.data.amountMinor;
  final snaps = await tx.getAll([
    db.collection(accounts).doc(snap.data.fromAccountId),
    db.collection(accounts).doc(snap.data.toAccountId),
  ]);
  final from = snaps[0];
  final to = snaps[1];
  if (to != null) {
    if (to.data.balanceMinor < amount) {
      throw const ValidationFailure(
        'The receiving account no longer has enough to undo this transfer.',
      );
    }
    await tx.set(
      to.ref,
      to.data.copyWith(
        balanceMinor: to.data.balanceMinor - amount,
        updatedAt: now,
      ),
    );
  }
  if (from != null) {
    await tx.set(
      from.ref,
      from.data.copyWith(
        balanceMinor: from.data.balanceMinor + amount,
        updatedAt: now,
      ),
    );
  }
  await tx.delete(snap.ref);
}
