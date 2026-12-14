import 'dart:typed_data';

import 'package:cocoon/cocoon.dart';

part 'expense_doc.cocoon.dart';

@Collection('expenses')
@Index(['-occurredAt'])
@Index(['budgetId', '-occurredAt'])
@Index(['budgetId'])
@Index(['accountId', '-occurredAt'])
@Index(['loanId', '-occurredAt'])
@Index(['loanId'])
class ExpenseDoc {
  const ExpenseDoc({
    required this.amountMinor,
    required this.currency,
    required this.categoryId,
    this.budgetId = '',
    this.accountId = '',
    this.loanId = '',
    this.paidByLender = false,
    required this.occurredAt,
    required this.occurredOn,
    this.note = '',
    required this.createdAt,
    required this.updatedAt,
  });

  /// Minor units of [currency]; positive = money spent.
  @Mirrored()
  final int amountMinor;

  /// ISO 4217.
  @Mirrored()
  final String currency;
  @Indexed()
  final String categoryId;
  final String budgetId;
  final String accountId;

  /// The loan this pays off or adds to; empty when none.
  final String loanId;

  /// The lender of [loanId] paid this directly: it adds to what is owed and
  /// moves no account balance ([accountId] is empty).
  @Mirrored()
  final bool paidByLender;

  /// UTC instant.
  final DateTime occurredAt;

  /// Local yyyymmdd, for month and day buckets.
  @Mirrored()
  final int occurredOn;
  final String note;
  final DateTime createdAt;
  final DateTime updatedAt;

  ExpenseDoc copyWith({
    int? amountMinor,
    String? currency,
    String? categoryId,
    String? budgetId,
    String? accountId,
    String? loanId,
    bool? paidByLender,
    DateTime? occurredAt,
    int? occurredOn,
    String? note,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => ExpenseDoc(
    amountMinor: amountMinor ?? this.amountMinor,
    currency: currency ?? this.currency,
    categoryId: categoryId ?? this.categoryId,
    budgetId: budgetId ?? this.budgetId,
    accountId: accountId ?? this.accountId,
    loanId: loanId ?? this.loanId,
    paidByLender: paidByLender ?? this.paidByLender,
    occurredAt: occurredAt ?? this.occurredAt,
    occurredOn: occurredOn ?? this.occurredOn,
    note: note ?? this.note,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
}
