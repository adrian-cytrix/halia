part of 'income_bloc.dart';

sealed class IncomeEvent extends Equatable {
  const IncomeEvent();

  @override
  List<Object?> get props => [];
}

final class LoadIncomes extends IncomeEvent {
  const LoadIncomes();
}

/// Saves the income and credits its account (one transaction).
final class AddIncome extends IncomeEvent {
  const AddIncome(this.income);

  final Income income;

  @override
  List<Object?> get props => [income];
}

/// Saves the edited income; the repository moves the balance difference
/// (one transaction).
final class UpdateIncome extends IncomeEvent {
  const UpdateIncome(this.income);

  final Income income;

  @override
  List<Object?> get props => [income];
}

/// Deletes the income and reverts its credit (one transaction).
final class DeleteIncome extends IncomeEvent {
  const DeleteIncome(this.id);

  final String id;

  @override
  List<Object?> get props => [id];
}
