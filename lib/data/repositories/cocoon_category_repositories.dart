import 'package:cocoon/cocoon.dart';
import 'package:injectable/injectable.dart';

import '../../domain/models/category.dart';
import '../../domain/repositories/category_repository.dart';
import '../cocoon/docs/category_docs.dart';
import '../core/storage_guard.dart';
import '../mappers/category_mapper.dart';

@Scope('session')
@LazySingleton(as: CategoryRepository)
final class CocoonCategoryRepository implements CategoryRepository {
  CocoonCategoryRepository(this._db);

  final Cocoon _db;

  CollectionRef<ExpenseCategoryDoc> get _col =>
      _db.collection(expense_categories);

  @override
  Stream<List<ExpenseCategory>> watchCustomCategories() => _col
      .orderBy(ExpenseCategoryDoc$.name)
      .watch()
      .map((page) => [for (final s in page.docs) s.toDomain()])
      .guarded('watchCustomCategories');

  @override
  Future<void> addCustomCategory(ExpenseCategory category) => guardStorage(
    'addCustomCategory',
    () => _col.doc(category.id).set(category.toExpenseDoc()),
  );

  @override
  Future<void> deleteCustomCategory(String id) =>
      guardStorage('deleteCustomCategory', () => _col.doc(id).delete());
}

@Scope('session')
@LazySingleton(as: IncomeCategoryRepository)
final class CocoonIncomeCategoryRepository implements IncomeCategoryRepository {
  CocoonIncomeCategoryRepository(this._db);

  final Cocoon _db;

  CollectionRef<IncomeCategoryDoc> get _col =>
      _db.collection(income_categories);

  @override
  Stream<List<ExpenseCategory>> watchCustomCategories() => _col
      .orderBy(IncomeCategoryDoc$.name)
      .watch()
      .map((page) => [for (final s in page.docs) s.toDomain()])
      .guarded('watchCustomIncomeCategories');

  @override
  Future<void> addCustomCategory(ExpenseCategory category) => guardStorage(
    'addCustomIncomeCategory',
    () => _col.doc(category.id).set(category.toIncomeDoc()),
  );

  @override
  Future<void> deleteCustomCategory(String id) =>
      guardStorage('deleteCustomIncomeCategory', () => _col.doc(id).delete());
}
