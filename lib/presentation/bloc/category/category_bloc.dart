import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../data/core/categories_data.dart';
import '../../../domain/failures.dart';
import '../../../domain/models/category.dart';
import '../../../domain/repositories/category_repository.dart';
import 'category_event.dart';
import 'category_state.dart';

@Scope('session')
@injectable
class CategoryBloc extends Bloc<CategoryEvent, CategoryState> {
  CategoryBloc(this._repository) : super(const CategoryLoading()) {
    on<LoadCategories>(_onLoad, transformer: restartable());
    on<AddCustomCategory>(_onAdd, transformer: sequential());
    on<DeleteCustomCategory>(_onDelete, transformer: sequential());
  }

  final CategoryRepository _repository;

  Future<void> _onLoad(
    LoadCategories event,
    Emitter<CategoryState> emit,
  ) async {
    emit(const CategoryLoading());
    await emit.forEach<List<ExpenseCategory>>(
      _repository.watchCustomCategories(),
      onData: (custom) => CategoryLoaded(
        List.unmodifiable(
          mergeCategories(CategoriesData.defaultCategories, custom),
        ),
      ),
      onError: (err, _) => CategoryError(toFailure(err)),
    );
  }

  Future<void> _onAdd(
    AddCustomCategory event,
    Emitter<CategoryState> emit,
  ) async {
    try {
      await _repository.addCustomCategory(event.category);
    } catch (e) {
      emit(CategoryError(toFailure(e)));
    }
  }

  Future<void> _onDelete(
    DeleteCustomCategory event,
    Emitter<CategoryState> emit,
  ) async {
    try {
      await _repository.deleteCustomCategory(event.id);
    } catch (e) {
      emit(CategoryError(toFailure(e)));
    }
  }
}
