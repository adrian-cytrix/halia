import '../ledger/account_ledger.dart';
import '../models/reconciliation.dart';
import '../money/money.dart';

/// Which of an account's records were found on which bank statement. Every
/// method may throw a `Failure`.
abstract class ReconciliationRepository {
  /// An account's reconciliations, newest statement first.
  Stream<List<Reconciliation>> watchReconciliations(String accountId);

  /// Everything ticked off on an account, finished or not.
  Stream<List<ClearedEntry>> watchCleared(String accountId);

  /// Opens a reconciliation against a statement. Fails when the account
  /// already has one open, or one finished for the same day or later.
  Future<void> start({
    required String accountId,
    required DateTime statementDate,
    required Money endingBalance,
  });

  /// Corrects the open statement's date or ending balance.
  Future<void> updateStatement(
    String id, {
    required DateTime statementDate,
    required Money endingBalance,
  });

  /// Ticks or unticks [entries] on the open reconciliation [id].
  Future<void> setCleared(
    String id,
    List<LedgerEntry> entries, {
    required bool cleared,
  });

  /// Closes the reconciliation, keeping what each of [ticked] is worth now.
  /// A non-zero [adjustment] is added to the account's balance in the same
  /// transaction and shows in the ledger on the statement's date.
  Future<void> finish(
    String id, {
    required List<LedgerEntry> ticked,
    required Money adjustment,
  });

  /// Throws the open reconciliation away with its ticks. Records and
  /// balances stay.
  Future<void> discard(String id);

  /// Opens the account's latest finished reconciliation again, ticks and
  /// all, and takes its adjustment back out of the balance.
  Future<void> reopen(String id);
}
