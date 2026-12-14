part of 'account_bloc.dart';

sealed class AccountEvent extends Equatable {
  const AccountEvent();

  @override
  List<Object?> get props => [];
}

final class LoadAccounts extends AccountEvent {
  const LoadAccounts();
}

final class AddAccount extends AccountEvent {
  const AddAccount(this.account);

  final Account account;

  @override
  List<Object?> get props => [account];
}

/// Name, type, icon, colour, or a manual balance correction.
final class UpdateAccount extends AccountEvent {
  const UpdateAccount(this.account);

  final Account account;

  @override
  List<Object?> get props => [account];
}

final class DeleteAccount extends AccountEvent {
  const DeleteAccount(this.accountId);

  final String accountId;

  @override
  List<Object?> get props => [accountId];
}

final class TransferFunds extends AccountEvent {
  const TransferFunds({
    required this.fromAccountId,
    required this.toAccountId,
    required this.amount,
    this.date,
    this.note = '',
  });

  final String fromAccountId;
  final String toAccountId;
  final Money amount;

  /// When the money moved; null means now.
  final DateTime? date;
  final String note;

  @override
  List<Object?> get props => [fromAccountId, toAccountId, amount, date, note];
}
