import 'dart:typed_data';

import 'package:cocoon/cocoon.dart';

part 'cleared_entry_doc.cocoon.dart';

/// A record ticked off against a bank statement. Kept apart from the record
/// because a transfer is cleared separately on each of its two accounts.
@Collection('cleared_entries')
@Index(['accountId'])
@Index(['reconciliationId'])
class ClearedEntryDoc {
  const ClearedEntryDoc({
    required this.accountId,
    required this.reconciliationId,
    required this.entryKind,
    required this.entryId,
    required this.amountMinor,
    required this.currency,
    required this.clearedAt,
  });

  final String accountId;
  final String reconciliationId;

  /// A `LedgerKind` name: which collection [entryId] is in.
  final String entryKind;
  final String entryId;

  /// The record's effect on the account when it was ticked (negative = money
  /// out), in minor units of [currency], to notice later edits.
  final int amountMinor;

  /// ISO 4217.
  final String currency;

  /// UTC instant.
  final DateTime clearedAt;
}
