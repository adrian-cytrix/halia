part of 'expense_bloc.dart';

sealed class ExpenseEvent extends Equatable {
  const ExpenseEvent();

  @override
  List<Object?> get props => [];
}

final class LoadAllExpenses extends ExpenseEvent {
  const LoadAllExpenses();
}

/// Saves the expense and debits its account (one transaction).
final class AddExpense extends ExpenseEvent {
  const AddExpense(this.expense);

  final Expense expense;

  @override
  List<Object?> get props => [expense];
}

/// Saves the edited expense; the repository refunds the stored version and
/// charges the new one (one transaction).
final class UpdateExpense extends ExpenseEvent {
  const UpdateExpense(this.expense);

  final Expense expense;

  @override
  List<Object?> get props => [expense];
}

/// Deletes the expense and refunds its account (one transaction).
final class DeleteExpense extends ExpenseEvent {
  const DeleteExpense(this.id);

  final String id;

  @override
  List<Object?> get props => [id];
}
