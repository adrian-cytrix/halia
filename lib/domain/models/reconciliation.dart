import 'package:equatable/equatable.dart';

import '../money/money.dart';

/// An account checked against one bank statement.
class Reconciliation extends Equatable {
  const Reconciliation({
    required this.id,
    required this.accountId,
    required this.statementDate,
    required this.endingBalance,
    required this.adjustment,
    this.finishedAt,
  });

  final String id;
  final String accountId;

  /// The statement's last day, without a time.
  final DateTime statementDate;

  /// The balance the statement ends with.
  final Money endingBalance;

  /// What finishing added to the account's balance; zero when the records
  /// agreed by themselves.
  final Money adjustment;

  /// Null while it is still being worked on.
  final DateTime? finishedAt;

  bool get isOpen => finishedAt == null;

  @override
  List<Object?> get props => [
    id,
    accountId,
    statementDate,
    endingBalance,
    adjustment,
    finishedAt,
  ];
}

/// A ledger entry ticked off in [reconciliationId].
class ClearedEntry extends Equatable {
  const ClearedEntry({
    required this.reconciliationId,
    required this.entryKey,
    required this.amount,
  });

  final String reconciliationId;

  /// `LedgerEntry.key` of the record.
  final String entryKey;

  /// The entry's signed amount when it was ticked.
  final Money amount;

  @override
  List<Object?> get props => [reconciliationId, entryKey, amount];
}
