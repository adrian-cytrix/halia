import 'dart:typed_data';

import 'package:cocoon/cocoon.dart';

part 'income_doc.cocoon.dart';

@Collection('incomes')
@Index(['-occurredAt'])
@Index(['accountId', '-occurredAt'])
@Index(['loanId', '-occurredAt'])
@Index(['loanId'])
class IncomeDoc {
  const IncomeDoc({
    required this.amountMinor,
    required this.currency,
    required this.categoryId,
    this.accountId = '',
    this.loanId = '',
    this.stockSymbol = '',
    required this.occurredAt,
    required this.occurredOn,
    this.note = '',
    required this.createdAt,
    required this.updatedAt,
  });

  /// Minor units of [currency]; positive = money received.
  @Mirrored()
  final int amountMinor;

  /// ISO 4217.
  @Mirrored()
  final String currency;
  final String categoryId;
  final String accountId;

  /// The loan this pays off or adds to; empty when none.
  final String loanId;

  /// The stock a cash dividend came from (e.g. COL); empty otherwise.
  final String stockSymbol;

  /// UTC instant.
  final DateTime occurredAt;

  /// Local yyyymmdd, for month and day buckets.
  @Mirrored()
  final int occurredOn;
  final String note;
  final DateTime createdAt;
  final DateTime updatedAt;

  IncomeDoc copyWith({
    int? amountMinor,
    String? currency,
    String? categoryId,
    String? accountId,
    String? loanId,
    String? stockSymbol,
    DateTime? occurredAt,
    int? occurredOn,
    String? note,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => IncomeDoc(
    amountMinor: amountMinor ?? this.amountMinor,
    currency: currency ?? this.currency,
    categoryId: categoryId ?? this.categoryId,
    accountId: accountId ?? this.accountId,
    loanId: loanId ?? this.loanId,
    stockSymbol: stockSymbol ?? this.stockSymbol,
    occurredAt: occurredAt ?? this.occurredAt,
    occurredOn: occurredOn ?? this.occurredOn,
    note: note ?? this.note,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
}
