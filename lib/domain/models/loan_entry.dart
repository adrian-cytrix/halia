import 'package:equatable/equatable.dart';

import '../money/money.dart';

enum LoanEntryKind {
  /// Borrowed money paid into an account.
  borrow,

  /// A repayment taken out of an account.
  repay,
}

/// Money moving between a loan and an account. Not income or spending.
class LoanEntry extends Equatable {
  const LoanEntry({
    required this.id,
    required this.loanId,
    required this.kind,
    required this.accountId,
    required this.amount,
    required this.date,
    this.note = '',
  });

  final String id;
  final String loanId;
  final LoanEntryKind kind;
  final String accountId;

  /// Always positive.
  final Money amount;
  final DateTime date;
  final String note;

  /// The effect on the account balance.
  Money get signed => kind == LoanEntryKind.borrow ? amount : -amount;

  LoanEntry copyWith({
    String? accountId,
    Money? amount,
    DateTime? date,
    String? note,
  }) => LoanEntry(
    id: id,
    loanId: loanId,
    kind: kind,
    accountId: accountId ?? this.accountId,
    amount: amount ?? this.amount,
    date: date ?? this.date,
    note: note ?? this.note,
  );

  @override
  List<Object?> get props => [id, loanId, kind, accountId, amount, date, note];
}
