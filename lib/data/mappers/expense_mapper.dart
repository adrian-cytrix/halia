import 'package:cocoon/cocoon.dart';

import '../../domain/models/expense.dart';
import '../../domain/money/money.dart';
import '../cocoon/docs/expense_doc.dart';
import 'date_mapping.dart';

extension ExpenseDocToDomain on DocSnapshot<ExpenseDoc> {
  Expense toDomain() => Expense(
    id: id,
    amount: Money.fromMinor(data.amountMinor, Currency.of(data.currency)),
    categoryId: data.categoryId,
    date: data.occurredAt.toLocal(),
    note: data.note,
    budgetId: data.budgetId,
    accountId: data.accountId,
    loanId: data.loanId,
    paidByLender: data.paidByLender,
  );
}

extension ExpenseToDoc on Expense {
  ExpenseDoc toDoc({required DateTime now, DateTime? createdAt}) => ExpenseDoc(
    amountMinor: amount.minor,
    currency: amount.currency.code,
    categoryId: categoryId,
    budgetId: budgetId,
    accountId: accountId,
    loanId: loanId,
    paidByLender: paidByLender,
    occurredAt: date.toUtc(),
    occurredOn: localYyyymmdd(date),
    note: note,
    createdAt: (createdAt ?? now).toUtc(),
    updatedAt: now.toUtc(),
  );
}
