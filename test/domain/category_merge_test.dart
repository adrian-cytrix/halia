import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/models/category.dart';

void main() {
  const food = ExpenseCategory(
    id: 'c1',
    name: 'Food',
    iconKey: 'pizza',
    colorHex: 1,
  );
  const bills = ExpenseCategory(
    id: 'c2',
    name: 'Bills',
    iconKey: 'bolt',
    colorHex: 2,
  );

  test('saved changes replace the built-in in place; own ones follow', () {
    final merged = mergeCategories(
      [food, bills],
      [
        food.copyWith(name: 'Meals', hidden: true),
        const ExpenseCategory(
          id: 'x',
          name: 'Pets',
          iconKey: 'dots',
          colorHex: 3,
        ),
      ],
    );
    expect(merged.map((c) => c.name), ['Meals', 'Bills', 'Pets']);
    expect(merged.first.hidden, isTrue);
    expect(merged.first.id, 'c1');
  });
}
