part of 'income_category_bloc.dart';

sealed class IncomeCategoryEvent extends Equatable {
  const IncomeCategoryEvent();

  @override
  List<Object?> get props => [];
}

final class LoadIncomeCategories extends IncomeCategoryEvent {
  const LoadIncomeCategories();
}

/// Adds a category, or saves changes to one (built-in ones too).
final class AddCustomIncomeCategory extends IncomeCategoryEvent {
  const AddCustomIncomeCategory(this.category);

  final ExpenseCategory category;

  @override
  List<Object?> get props => [category];
}

/// Deletes a category of the user's; for a built-in one, drops the
/// user's changes so it is back to how it came.
final class DeleteCustomIncomeCategory extends IncomeCategoryEvent {
  const DeleteCustomIncomeCategory(this.id);

  final String id;

  @override
  List<Object?> get props => [id];
}
