import 'dart:typed_data';

import 'package:cocoon/cocoon.dart';

part 'category_docs.cocoon.dart';

/// A user-created expense category, or the user's changes to a built-in
/// one (same id as the built-in). Built-ins live in code
/// (`CategoriesData.defaultCategories`).
@Collection('expense_categories')
class ExpenseCategoryDoc {
  const ExpenseCategoryDoc({
    required this.name,
    this.iconKey = 'dots',
    this.colorHex = 0xFF90A4AE,
    this.builtIn = false,
    this.hidden = false,
  });

  @Indexed()
  final String name;
  final String iconKey;
  final int colorHex;
  final bool builtIn;

  /// Left out of the pickers; records already in it keep it.
  final bool hidden;
}

/// A user-created income category, or the user's changes to a built-in
/// one (same id as the built-in). Built-ins live in code
/// (`IncomeCategoriesData.defaultCategories`).
@Collection('income_categories')
class IncomeCategoryDoc {
  const IncomeCategoryDoc({
    required this.name,
    this.iconKey = 'dots',
    this.colorHex = 0xFF78909C,
    this.builtIn = false,
    this.hidden = false,
  });

  @Indexed()
  final String name;
  final String iconKey;
  final int colorHex;
  final bool builtIn;

  /// Left out of the pickers; records already in it keep it.
  final bool hidden;
}
