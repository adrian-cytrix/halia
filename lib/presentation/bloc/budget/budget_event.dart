part of 'budget_bloc.dart';

sealed class BudgetEvent extends Equatable {
  const BudgetEvent();

  @override
  List<Object?> get props => [];
}

final class LoadBudgets extends BudgetEvent {
  const LoadBudgets();
}

final class AddBudget extends BudgetEvent {
  const AddBudget(this.budget);

  final BudgetGoal budget;

  @override
  List<Object?> get props => [budget];
}

final class UpdateBudget extends BudgetEvent {
  const UpdateBudget(this.budget);

  final BudgetGoal budget;

  @override
  List<Object?> get props => [budget];
}

final class DeleteBudget extends BudgetEvent {
  const DeleteBudget(this.id);

  final String id;

  @override
  List<Object?> get props => [id];
}
