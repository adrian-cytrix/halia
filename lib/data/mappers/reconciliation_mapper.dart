import 'package:cocoon/cocoon.dart';

import '../../domain/ledger/account_ledger.dart';
import '../../domain/models/reconciliation.dart';
import '../../domain/money/money.dart';
import '../cocoon/docs/cleared_entry_doc.dart';
import '../cocoon/docs/reconciliation_doc.dart';

extension ReconciliationDocToDomain on DocSnapshot<ReconciliationDoc> {
  Reconciliation toDomain() {
    final currency = Currency.of(data.currency);
    final on = data.statementOn;
    return Reconciliation(
      id: id,
      accountId: data.accountId,
      statementDate: DateTime(on ~/ 10000, on ~/ 100 % 100, on % 100),
      endingBalance: Money.fromMinor(data.endingMinor, currency),
      adjustment: Money.fromMinor(data.adjustmentMinor, currency),
      finishedAt: data.finishedAt?.toLocal(),
    );
  }
}

extension ClearedEntryDocToDomain on DocSnapshot<ClearedEntryDoc> {
  ClearedEntry toDomain() => ClearedEntry(
    reconciliationId: data.reconciliationId,
    entryKey: '${data.entryKind}:${data.entryId}',
    amount: Money.fromMinor(data.amountMinor, Currency.of(data.currency)),
  );
}

extension LedgerEntryToClearedDoc on LedgerEntry {
  ClearedEntryDoc toClearedDoc({
    required String accountId,
    required String reconciliationId,
    required DateTime now,
  }) => ClearedEntryDoc(
    accountId: accountId,
    reconciliationId: reconciliationId,
    entryKind: kind.name,
    entryId: id,
    amountMinor: amount.minor,
    currency: amount.currency.code,
    clearedAt: now.toUtc(),
  );
}
