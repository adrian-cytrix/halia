import 'package:cocoon/cocoon.dart';

import '../../domain/models/loan.dart';
import '../../domain/money/money.dart';
import '../cocoon/docs/loan_doc.dart';

extension LoanDocToDomain on DocSnapshot<LoanDoc> {
  /// [addedMinor] and [repaidMinor] come from the linked-records aggregate,
  /// in the loan's currency.
  Loan toDomain({int addedMinor = 0, int repaidMinor = 0}) {
    final c = Currency.of(data.currency);
    return Loan(
      id: id,
      name: data.name,
      opening: Money.fromMinor(data.openingMinor, c),
      openingDate: data.openingDate.toLocal(),
      monthlyPayment: data.monthlyPaymentMinor > 0
          ? Money.fromMinor(data.monthlyPaymentMinor, c)
          : null,
      dueDay: data.dueDay > 0 ? data.dueDay : null,
      firstDueDate: data.firstDueDate?.toLocal(),
      note: data.note,
      added: Money.fromMinor(addedMinor, c),
      repaid: Money.fromMinor(repaidMinor, c),
    );
  }
}

extension LoanToDoc on Loan {
  LoanDoc toDoc({required DateTime now, DateTime? createdAt}) => LoanDoc(
    name: name.trim(),
    currency: currency.code,
    openingMinor: opening.minor,
    openingDate: openingDate.toUtc(),
    monthlyPaymentMinor: monthlyPayment?.minor ?? 0,
    dueDay: dueDay ?? 0,
    firstDueDate: dueDay == null ? null : firstDueDate?.toUtc(),
    note: note.trim(),
    createdAt: (createdAt ?? now).toUtc(),
    updatedAt: now.toUtc(),
  );
}
