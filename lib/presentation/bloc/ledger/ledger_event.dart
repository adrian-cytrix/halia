part of 'ledger_bloc.dart';

sealed class LedgerEvent extends Equatable {
  const LedgerEvent();

  @override
  List<Object?> get props => [];
}

final class LoadLedger extends LedgerEvent {
  const LoadLedger(this.accountId);

  final String accountId;

  @override
  List<Object?> get props => [accountId];
}

/// Anything that changes the account's reconciliations.
sealed class LedgerWrite extends LedgerEvent {
  const LedgerWrite();
}

final class StartReconciling extends LedgerWrite {
  const StartReconciling({
    required this.statementDate,
    required this.endingBalance,
  });

  final DateTime statementDate;
  final Money endingBalance;

  @override
  List<Object?> get props => [statementDate, endingBalance];
}

/// Corrects the open statement's date or ending balance.
final class UpdateStatement extends LedgerWrite {
  const UpdateStatement({
    required this.statementDate,
    required this.endingBalance,
  });

  final DateTime statementDate;
  final Money endingBalance;

  @override
  List<Object?> get props => [statementDate, endingBalance];
}

/// Ticks or unticks the entries with [keys] (`LedgerEntry.key`).
final class TickEntries extends LedgerWrite {
  const TickEntries(this.keys, {required this.ticked});

  final Set<String> keys;
  final bool ticked;

  @override
  List<Object?> get props => [keys, ticked];
}

/// Finishes when the difference is zero, or with [adjust] adds what is left
/// to the account's balance.
final class FinishReconciling extends LedgerWrite {
  const FinishReconciling({this.adjust = false});

  final bool adjust;

  @override
  List<Object?> get props => [adjust];
}

final class DiscardReconciling extends LedgerWrite {
  const DiscardReconciling();
}

final class ReopenReconciliation extends LedgerWrite {
  const ReopenReconciliation(this.id);

  final String id;

  @override
  List<Object?> get props => [id];
}
