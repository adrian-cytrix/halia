import '../../domain/models/category.dart';

class CategoriesData {
  static const List<ExpenseCategory> defaultCategories = [
    ExpenseCategory(
      id: 'c1',
      name: 'Food',
      iconKey: 'tools-kitchen',
      colorHex: 0xFF81C784,
    ),
    ExpenseCategory(
      id: 'c2',
      name: 'Transport',
      iconKey: 'car',
      colorHex: 0xFF64B5F6,
    ),
    ExpenseCategory(
      id: 'c3',
      name: 'Shopping',
      iconKey: 'shopping-bag',
      colorHex: 0xFF81C784,
    ),
    ExpenseCategory(
      id: 'c4',
      name: 'Bills',
      iconKey: 'receipt',
      colorHex: 0xFFFFB74D,
    ),
    ExpenseCategory(
      id: 'c5',
      name: 'Entertainment',
      iconKey: 'movie',
      colorHex: 0xFFBA68C8,
    ),
    ExpenseCategory(
      id: 'c6',
      name: 'Health',
      iconKey: 'stethoscope',
      colorHex: 0xFF4DB6AC,
    ),
    ExpenseCategory(
      id: 'c7',
      name: 'Others',
      iconKey: 'dots',
      colorHex: 0xFF90A4AE,
    ),
  ];

  /// Icon keys offered by the category picker (see `iconForKey`).
  static const List<Map<String, String>> availableIcons = [
    {'key': 'tools-kitchen', 'label': 'Kitchen'},
    {'key': 'pizza', 'label': 'Food'},
    {'key': 'salad', 'label': 'Salad'},
    {'key': 'coffee', 'label': 'Coffee'},
    {'key': 'car', 'label': 'Car'},
    {'key': 'plane', 'label': 'Flight'},
    {'key': 'shopping-bag', 'label': 'Shopping'},
    {'key': 'shirt', 'label': 'Clothing'},
    {'key': 'receipt', 'label': 'Receipt'},
    {'key': 'building-bank', 'label': 'Finance'},
    {'key': 'coin', 'label': 'Savings'},
    {'key': 'gift', 'label': 'Gifts'},
    {'key': 'movie', 'label': 'Movie'},
    {'key': 'music', 'label': 'Music'},
    {'key': 'camera', 'label': 'Camera'},
    {'key': 'books', 'label': 'Books'},
    {'key': 'school', 'label': 'School'},
    {'key': 'stethoscope', 'label': 'Health'},
    {'key': 'heartbeat', 'label': 'Wellness'},
    {'key': 'barbell', 'label': 'Gym'},
    {'key': 'ball-football', 'label': 'Sports'},
    {'key': 'paw', 'label': 'Pets'},
    {'key': 'home', 'label': 'Home'},
    {'key': 'brush', 'label': 'Art'},
    {'key': 'device-laptop', 'label': 'Tech'},
    {'key': 'dots', 'label': 'Other'},
  ];
}
