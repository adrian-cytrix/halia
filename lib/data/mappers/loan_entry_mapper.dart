import 'package:cocoon/cocoon.dart';

import '../../domain/models/loan_entry.dart';
import '../../domain/money/money.dart';
import '../cocoon/docs/loan_entry_doc.dart';
import 'date_mapping.dart';

extension LoanEntryDocToDomain on DocSnapshot<LoanEntryDoc> {
  LoanEntry toDomain() => LoanEntry(
    id: id,
    loanId: data.loanId,
    kind: LoanEntryKind.values.byName(data.kind),
    accountId: data.accountId,
    amount: Money.fromMinor(data.amountMinor, Currency.of(data.currency)),
    date: data.occurredAt.toLocal(),
    note: data.note,
  );
}

extension LoanEntryToDoc on LoanEntry {
  LoanEntryDoc toDoc({required DateTime now, DateTime? createdAt}) =>
      LoanEntryDoc(
        loanId: loanId,
        kind: kind.name,
        accountId: accountId,
        amountMinor: amount.minor,
        currency: amount.currency.code,
        occurredAt: date.toUtc(),
        occurredOn: localYyyymmdd(date),
        note: note.trim(),
        createdAt: (createdAt ?? now).toUtc(),
        updatedAt: now.toUtc(),
      );
}
