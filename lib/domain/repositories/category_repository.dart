import '../models/category.dart';

/// User-created expense categories (built-ins live in code).
abstract class CategoryRepository {
  Stream<List<ExpenseCategory>> watchCustomCategories();
  Future<void> addCustomCategory(ExpenseCategory category);
  Future<void> deleteCustomCategory(String id);
}

/// User-created income categories (built-ins live in code).
abstract class IncomeCategoryRepository {
  Stream<List<ExpenseCategory>> watchCustomCategories();
  Future<void> addCustomCategory(ExpenseCategory category);
  Future<void> deleteCustomCategory(String id);
}
