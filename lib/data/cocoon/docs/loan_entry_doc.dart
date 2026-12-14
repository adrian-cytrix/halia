import 'dart:typed_data';

import 'package:cocoon/cocoon.dart';

part 'loan_entry_doc.cocoon.dart';

/// Money moving between a loan and one of the user's accounts.
///
/// Borrowing puts money into [accountId]; a repayment takes it out. Neither
/// is income or spending: the loan is a liability, so these work like
/// transfers. The account balance changes in the same transaction.
@Collection('loan_entries')
@Index(['-occurredAt'])
@Index(['loanId', '-occurredAt'])
@Index(['loanId'])
@Index(['accountId', '-occurredAt'])
class LoanEntryDoc {
  const LoanEntryDoc({
    required this.loanId,
    required this.kind,
    required this.accountId,
    required this.amountMinor,
    required this.currency,
    required this.occurredAt,
    required this.occurredOn,
    this.note = '',
    required this.createdAt,
    required this.updatedAt,
  });

  final String loanId;

  /// `borrow` or `repay`.
  @Mirrored()
  final String kind;
  final String accountId;

  /// Minor units of [currency]; always positive.
  @Mirrored()
  final int amountMinor;

  /// ISO 4217.
  @Mirrored()
  final String currency;

  /// UTC instant.
  final DateTime occurredAt;

  /// Local yyyymmdd, for month and day buckets.
  @Mirrored()
  final int occurredOn;
  final String note;
  final DateTime createdAt;
  final DateTime updatedAt;
}
