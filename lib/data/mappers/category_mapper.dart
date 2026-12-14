import 'package:cocoon/cocoon.dart';

import '../../domain/models/category.dart';
import '../cocoon/docs/category_docs.dart';

extension ExpenseCategoryDocToDomain on DocSnapshot<ExpenseCategoryDoc> {
  ExpenseCategory toDomain() => ExpenseCategory(
    id: id,
    name: data.name,
    iconKey: data.iconKey,
    colorHex: data.colorHex,
    hidden: data.hidden,
  );
}

extension IncomeCategoryDocToDomain on DocSnapshot<IncomeCategoryDoc> {
  ExpenseCategory toDomain() => ExpenseCategory(
    id: id,
    name: data.name,
    iconKey: data.iconKey,
    colorHex: data.colorHex,
    hidden: data.hidden,
  );
}

extension CategoryToDocs on ExpenseCategory {
  ExpenseCategoryDoc toExpenseDoc() => ExpenseCategoryDoc(
    name: name,
    iconKey: iconKey,
    colorHex: colorHex,
    hidden: hidden,
  );

  IncomeCategoryDoc toIncomeDoc() => IncomeCategoryDoc(
    name: name,
    iconKey: iconKey,
    colorHex: colorHex,
    hidden: hidden,
  );
}
