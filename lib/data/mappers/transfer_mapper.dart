import 'package:cocoon/cocoon.dart';

import '../../domain/models/transfer.dart';
import '../../domain/money/money.dart';
import '../cocoon/docs/transfer_doc.dart';
import 'date_mapping.dart';

extension TransferDocToDomain on DocSnapshot<TransferDoc> {
  Transfer toDomain() => Transfer(
    id: id,
    fromAccountId: data.fromAccountId,
    toAccountId: data.toAccountId,
    amount: Money.fromMinor(data.amountMinor, Currency.of(data.currency)),
    date: data.occurredAt.toLocal(),
    note: data.note,
  );
}

extension TransferToDoc on Transfer {
  TransferDoc toDoc({required DateTime now}) => TransferDoc(
    fromAccountId: fromAccountId,
    toAccountId: toAccountId,
    amountMinor: amount.minor,
    currency: amount.currency.code,
    occurredAt: date.toUtc(),
    occurredOn: localYyyymmdd(date),
    note: note,
    createdAt: now.toUtc(),
    updatedAt: now.toUtc(),
  );
}
