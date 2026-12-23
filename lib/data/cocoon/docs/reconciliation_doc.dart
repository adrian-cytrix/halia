import 'dart:typed_data';

import 'package:cocoon/cocoon.dart';

part 'reconciliation_doc.cocoon.dart';

/// One bank statement an account was checked against. Without [finishedAt]
/// it is still being worked on; an account has at most one of those.
@Collection('reconciliations')
@Index(['accountId', '-statementOn'])
@Index(['accountId'])
class ReconciliationDoc {
  const ReconciliationDoc({
    required this.accountId,
    required this.statementOn,
    required this.endingMinor,
    required this.currency,
    this.adjustmentMinor = 0,
    this.finishedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String accountId;

  /// The statement's ending date, local yyyymmdd.
  final int statementOn;

  /// The statement's ending balance, in minor units of [currency].
  final int endingMinor;

  /// ISO 4217.
  final String currency;

  /// What finishing added to the account's balance to agree with the
  /// statement; 0 when it agreed by itself.
  final int adjustmentMinor;

  /// UTC instant; null while it is still open.
  final DateTime? finishedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  ReconciliationDoc copyWith({
    int? statementOn,
    int? endingMinor,
    int? adjustmentMinor,
    DateTime? Function()? finishedAt,
    DateTime? updatedAt,
  }) => ReconciliationDoc(
    accountId: accountId,
    statementOn: statementOn ?? this.statementOn,
    endingMinor: endingMinor ?? this.endingMinor,
    currency: currency,
    adjustmentMinor: adjustmentMinor ?? this.adjustmentMinor,
    finishedAt: finishedAt == null ? this.finishedAt : finishedAt(),
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
}
