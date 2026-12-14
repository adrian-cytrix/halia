import 'package:flutter_test/flutter_test.dart';
import 'package:halia/data/repositories/cocoon_category_repositories.dart';
import 'package:halia/domain/models/category.dart';

import 'cocoon_test_db.dart';

void main() {
  late TestDb t;
  setUp(() async => t = await TestDb.open());
  tearDown(() => t.close());

  test('edits and hidden flags are kept, for expense and income', () async {
    const c = ExpenseCategory(
      id: 'c1',
      name: 'Meals',
      iconKey: 'pizza',
      colorHex: 0xFF112233,
      hidden: true,
    );
    final ex = CocoonCategoryRepository(t.db);
    final inc = CocoonIncomeCategoryRepository(t.db);
    await ex.addCustomCategory(c);
    await inc.addCustomCategory(c);
    expect(await ex.watchCustomCategories().first, [c]);
    expect(await inc.watchCustomCategories().first, [c]);
    await ex.addCustomCategory(c.copyWith(hidden: false));
    expect((await ex.watchCustomCategories().first).single.hidden, isFalse);
  });
}
