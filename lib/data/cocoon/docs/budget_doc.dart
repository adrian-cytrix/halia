import 'dart:typed_data';

import 'package:cocoon/cocoon.dart';

part 'budget_doc.cocoon.dart';

/// A budget goal. Spent is not stored: it is a `sum(amountMinor)` aggregate
/// over the budget's expenses.
@Collection('budgets')
@Index(['-startDate'])
class BudgetDoc {
  const BudgetDoc({
    required this.name,
    required this.targetAmountMinor,
    required this.currency,
    required this.startDate,
    required this.endDate,
    required this.createdAt,
    required this.updatedAt,
  });

  final String name;

  /// Minor units of [currency].
  final int targetAmountMinor;

  /// ISO 4217.
  final String currency;
  final DateTime startDate;
  final DateTime endDate;
  final DateTime createdAt;
  final DateTime updatedAt;

  BudgetDoc copyWith({
    String? name,
    int? targetAmountMinor,
    String? currency,
    DateTime? startDate,
    DateTime? endDate,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => BudgetDoc(
    name: name ?? this.name,
    targetAmountMinor: targetAmountMinor ?? this.targetAmountMinor,
    currency: currency ?? this.currency,
    startDate: startDate ?? this.startDate,
    endDate: endDate ?? this.endDate,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
}
