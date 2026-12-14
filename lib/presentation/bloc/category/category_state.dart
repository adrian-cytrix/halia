import 'package:equatable/equatable.dart';

import '../../../domain/failures.dart';
import '../../../domain/models/category.dart';

sealed class CategoryState extends Equatable {
  const CategoryState();

  @override
  List<Object?> get props => [];
}

final class CategoryLoading extends CategoryState {
  const CategoryLoading();
}

final class CategoryLoaded extends CategoryState {
  const CategoryLoaded(this.categories);

  final List<ExpenseCategory> categories;

  @override
  List<Object?> get props => [categories];
}

final class CategoryError extends CategoryState {
  const CategoryError(this.failure);

  final Failure failure;

  String get message => failure.userMessage;

  @override
  List<Object?> get props => [failure];
}
