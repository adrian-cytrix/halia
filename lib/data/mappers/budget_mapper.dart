import 'package:cocoon/cocoon.dart';

import '../../domain/models/budget_goal.dart';
import '../../domain/money/money.dart';
import '../cocoon/docs/budget_doc.dart';

extension BudgetDocToDomain on DocSnapshot<BudgetDoc> {
  /// [spentMinor] comes from the expenses aggregate, in the budget currency.
  BudgetGoal toDomain({int spentMinor = 0}) {
    final currency = Currency.of(data.currency);
    return BudgetGoal(
      id: id,
      name: data.name,
      targetAmount: Money.fromMinor(data.targetAmountMinor, currency),
      spent: Money.fromMinor(spentMinor, currency),
      startDate: data.startDate.toLocal(),
      endDate: data.endDate.toLocal(),
    );
  }
}

extension BudgetToDoc on BudgetGoal {
  BudgetDoc toDoc({required DateTime now, DateTime? createdAt}) => BudgetDoc(
    name: name,
    targetAmountMinor: targetAmount.minor,
    currency: targetAmount.currency.code,
    startDate: startDate.toUtc(),
    endDate: endDate.toUtc(),
    createdAt: (createdAt ?? now).toUtc(),
    updatedAt: now.toUtc(),
  );
}
