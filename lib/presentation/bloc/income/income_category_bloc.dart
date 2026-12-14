import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../data/core/income_categories_data.dart';
import '../../../domain/failures.dart';
import '../../../domain/models/category.dart';
import '../../../domain/repositories/category_repository.dart';

part 'income_category_event.dart';
part 'income_category_state.dart';

@Scope('session')
@injectable
class IncomeCategoryBloc
    extends Bloc<IncomeCategoryEvent, IncomeCategoryState> {
  IncomeCategoryBloc(this._repository) : super(const IncomeCategoryLoading()) {
    on<LoadIncomeCategories>(_onLoad, transformer: restartable());
    on<AddCustomIncomeCategory>(_onAdd, transformer: sequential());
    on<DeleteCustomIncomeCategory>(_onDelete, transformer: sequential());
  }

  final IncomeCategoryRepository _repository;

  Future<void> _onLoad(
    LoadIncomeCategories event,
    Emitter<IncomeCategoryState> emit,
  ) async {
    emit(const IncomeCategoryLoading());
    await emit.forEach<List<ExpenseCategory>>(
      _repository.watchCustomCategories(),
      onData: (custom) => IncomeCategoryLoaded(
        List.unmodifiable(
          mergeCategories(IncomeCategoriesData.defaultCategories, custom),
        ),
      ),
      onError: (e, _) => IncomeCategoryError(toFailure(e)),
    );
  }

  Future<void> _onAdd(
    AddCustomIncomeCategory event,
    Emitter<IncomeCategoryState> emit,
  ) async {
    try {
      await _repository.addCustomCategory(event.category);
    } catch (e) {
      emit(IncomeCategoryError(toFailure(e)));
    }
  }

  Future<void> _onDelete(
    DeleteCustomIncomeCategory event,
    Emitter<IncomeCategoryState> emit,
  ) async {
    try {
      await _repository.deleteCustomCategory(event.id);
    } catch (e) {
      emit(IncomeCategoryError(toFailure(e)));
    }
  }
}
