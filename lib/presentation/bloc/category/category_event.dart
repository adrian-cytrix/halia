import 'package:equatable/equatable.dart';

import '../../../domain/models/category.dart';

sealed class CategoryEvent extends Equatable {
  const CategoryEvent();

  @override
  List<Object?> get props => [];
}

final class LoadCategories extends CategoryEvent {
  const LoadCategories();
}

/// Adds a category, or saves changes to one (built-in ones too).
final class AddCustomCategory extends CategoryEvent {
  const AddCustomCategory(this.category);

  final ExpenseCategory category;

  @override
  List<Object?> get props => [category];
}

/// Deletes a category of the user's; for a built-in one, drops the
/// user's changes so it is back to how it came.
final class DeleteCustomCategory extends CategoryEvent {
  const DeleteCustomCategory(this.id);

  final String id;

  @override
  List<Object?> get props => [id];
}
