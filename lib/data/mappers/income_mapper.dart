import 'package:cocoon/cocoon.dart';

import '../../domain/models/income.dart';
import '../../domain/money/money.dart';
import '../cocoon/docs/income_doc.dart';
import 'date_mapping.dart';

extension IncomeDocToDomain on DocSnapshot<IncomeDoc> {
  Income toDomain() => Income(
    id: id,
    amount: Money.fromMinor(data.amountMinor, Currency.of(data.currency)),
    categoryId: data.categoryId,
    date: data.occurredAt.toLocal(),
    note: data.note,
    accountId: data.accountId,
    loanId: data.loanId,
    stockSymbol: data.stockSymbol,
  );
}

extension IncomeToDoc on Income {
  IncomeDoc toDoc({required DateTime now, DateTime? createdAt}) => IncomeDoc(
    amountMinor: amount.minor,
    currency: amount.currency.code,
    categoryId: categoryId,
    accountId: accountId,
    loanId: loanId,
    stockSymbol: stockSymbol,
    occurredAt: date.toUtc(),
    occurredOn: localYyyymmdd(date),
    note: note,
    createdAt: (createdAt ?? now).toUtc(),
    updatedAt: now.toUtc(),
  );
}
