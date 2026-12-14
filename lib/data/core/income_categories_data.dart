import '../../domain/models/category.dart';

class IncomeCategoriesData {
  static const List<ExpenseCategory> defaultCategories = [
    ExpenseCategory(
      id: 'inc_c1',
      name: 'Salary',
      iconKey: 'briefcase',
      colorHex: 0xFF42A5F5,
    ),
    ExpenseCategory(
      id: 'inc_c2',
      name: 'Professional Fee',
      iconKey: 'file-invoice',
      colorHex: 0xFF26C6DA,
    ),
    ExpenseCategory(
      id: 'inc_c3',
      name: 'Freelance',
      iconKey: 'device-laptop',
      colorHex: 0xFF66BB6A,
    ),
    ExpenseCategory(
      id: 'inc_c4',
      name: 'Business',
      iconKey: 'building-store',
      colorHex: 0xFFFF7043,
    ),
    ExpenseCategory(
      id: 'inc_c5',
      name: 'Investment',
      iconKey: 'chart-line',
      colorHex: 0xFFAB47BC,
    ),
    ExpenseCategory(
      id: 'inc_c6',
      name: 'Rental',
      iconKey: 'home',
      colorHex: 0xFFFFA726,
    ),
    ExpenseCategory(
      id: 'inc_c7',
      name: 'Gift',
      iconKey: 'gift',
      colorHex: 0xFFEC407A,
    ),
    ExpenseCategory(
      id: 'inc_c8',
      name: 'Other Income',
      iconKey: 'dots',
      colorHex: 0xFF78909C,
    ),
  ];

  static const List<Map<String, String>> availableIcons = [
    {'key': 'briefcase', 'label': 'Briefcase'},
    {'key': 'file-invoice', 'label': 'Invoice'},
    {'key': 'device-laptop', 'label': 'Laptop'},
    {'key': 'building-store', 'label': 'Business'},
    {'key': 'chart-line', 'label': 'Chart'},
    {'key': 'home', 'label': 'Rental'},
    {'key': 'gift', 'label': 'Gift'},
    {'key': 'coin', 'label': 'Coin'},
    {'key': 'cash', 'label': 'Cash'},
    {'key': 'building-bank', 'label': 'Bank'},
    {'key': 'award', 'label': 'Award'},
    {'key': 'star', 'label': 'Star'},
    {'key': 'heart', 'label': 'Heart'},
    {'key': 'camera', 'label': 'Camera'},
    {'key': 'music', 'label': 'Music'},
    {'key': 'dots', 'label': 'Other'},
  ];
}
