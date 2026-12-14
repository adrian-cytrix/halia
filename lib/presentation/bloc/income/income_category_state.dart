part of 'income_category_bloc.dart';

sealed class IncomeCategoryState extends Equatable {
  const IncomeCategoryState();

  @override
  List<Object?> get props => [];
}

final class IncomeCategoryLoading extends IncomeCategoryState {
  const IncomeCategoryLoading();
}

final class IncomeCategoryLoaded extends IncomeCategoryState {
  const IncomeCategoryLoaded(this.categories);

  final List<ExpenseCategory> categories;

  @override
  List<Object?> get props => [categories];
}

final class IncomeCategoryError extends IncomeCategoryState {
  const IncomeCategoryError(this.failure);

  final Failure failure;

  String get message => failure.userMessage;

  @override
  List<Object?> get props => [failure];
}
