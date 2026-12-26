import '../models/account.dart';
import '../models/transfer.dart';
import '../money/money.dart';

/// The signed-in user's accounts. Every method may throw a `Failure`.
abstract class AccountRepository {
  /// All accounts, ordered by name.
  Stream<List<Account>> watchAccounts();

  Future<void> addAccount(Account account);

  /// Saves name, type, icon and colour, and the balance as a manual edit.
  /// Balance changes caused by expenses, incomes, transfers and trades go
  /// through their own atomic repository methods instead.
  Future<void> updateAccount(Account account);

  Future<void> deleteAccount(String accountId);

  /// Moves [amount] from [fromId] to [toId] and records the [Transfer],
  /// in one transaction. [date] defaults to now.
  Future<void> transfer({
    required String fromId,
    required String toId,
    required Money amount,
    DateTime? date,
    String note = '',
  });

  /// Recorded transfers, newest first.
  Stream<List<Transfer>> watchTransfers();

  /// Changes a transfer's date and note. Amount and accounts stay fixed.
  Future<void> updateTransferDetails(
    String transferId, {
    required DateTime date,
    required String note,
  });

  /// Deletes a recorded transfer and moves its amount back, in one
  /// transaction. Fails if the receiving account no longer has the money.
  /// A transfer recovered from before transfers were recorded
  /// ([Transfer.isRecovered]) is only removed: its money was never part of
  /// what this app moved, so no balance changes. Deleting one made by an
  /// ipon challenge also clears its box there.
  Future<void> deleteTransfer(String transferId);
}
