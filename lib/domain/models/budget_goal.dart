import 'package:equatable/equatable.dart';

import '../money/money.dart';

class BudgetGoal extends Equatable {
  const BudgetGoal({
    required this.id,
    required this.name,
    required this.targetAmount,
    required this.spent,
    required this.startDate,
    required this.endDate,
  });

  /// A new budget with nothing spent yet.
  factory BudgetGoal.create({
    required String id,
    required String name,
    required Money targetAmount,
    required DateTime startDate,
    required DateTime endDate,
  }) => BudgetGoal(
    id: id,
    name: name,
    targetAmount: targetAmount,
    spent: Money.zero(targetAmount.currency),
    startDate: startDate,
    endDate: endDate,
  );

  final String id;
  final String name;
  final Money targetAmount;

  /// Sum of the budget's expenses in [currency]. Computed by the repository
  /// (an aggregate), never stored.
  final Money spent;
  final DateTime startDate;
  final DateTime endDate;

  Currency get currency => targetAmount.currency;

  Money get remaining => targetAmount - spent;

  BudgetGoal copyWith({
    String? id,
    String? name,
    Money? targetAmount,
    Money? spent,
    DateTime? startDate,
    DateTime? endDate,
  }) {
    return BudgetGoal(
      id: id ?? this.id,
      name: name ?? this.name,
      targetAmount: targetAmount ?? this.targetAmount,
      spent: spent ?? this.spent,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
    );
  }

  @override
  List<Object?> get props => [
    id,
    name,
    targetAmount,
    spent,
    startDate,
    endDate,
  ];
}
