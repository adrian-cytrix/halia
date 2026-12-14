import 'dart:typed_data';

import 'package:cocoon/cocoon.dart';

part 'transfer_doc.cocoon.dart';

/// A move of money between two of the user's accounts, kept so History can
/// show it. Balances change in the same transaction that writes this.
@Collection('transfers')
@Index(['-occurredAt'])
@Index(['fromAccountId', '-occurredAt'])
@Index(['toAccountId', '-occurredAt'])
class TransferDoc {
  const TransferDoc({
    required this.fromAccountId,
    required this.toAccountId,
    required this.amountMinor,
    required this.currency,
    required this.occurredAt,
    required this.occurredOn,
    this.note = '',
    required this.createdAt,
    required this.updatedAt,
  });

  final String fromAccountId;
  final String toAccountId;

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

  TransferDoc copyWith({
    DateTime? occurredAt,
    int? occurredOn,
    String? note,
    DateTime? updatedAt,
  }) => TransferDoc(
    fromAccountId: fromAccountId,
    toAccountId: toAccountId,
    amountMinor: amountMinor,
    currency: currency,
    occurredAt: occurredAt ?? this.occurredAt,
    occurredOn: occurredOn ?? this.occurredOn,
    note: note ?? this.note,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
}
