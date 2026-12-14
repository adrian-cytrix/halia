import 'package:flutter_test/flutter_test.dart';
import 'package:halia/data/core/categories_data.dart';
import 'package:halia/domain/models/category.dart';
import 'package:halia/presentation/bloc/category/category_event.dart';
import 'package:halia/presentation/bloc/category/category_state.dart';
import 'package:halia/presentation/bloc/expense/expense_bloc.dart';
import 'package:halia/presentation/router/routes.dart';
import 'package:minimal_ui/minimal_ui.dart';
import 'package:mocktail/mocktail.dart';

import 'harness.dart';

void main() {
  setUpAll(Harness.registerFallbacks);
  final builtIn = CategoriesData.defaultCategories;

  testWidgets('a built-in category can be renamed and keeps its id', (
    tester,
  ) async {
    final h = Harness();
    when(() => h.categories.state).thenReturn(CategoryLoaded(builtIn));
    await h.pump(tester);
    await h.push(tester, Routes.expenseCategories.name);
    await tester.tap(find.text(builtIn.first.name));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(MinimalTextField).first, 'Groceries');
    await tester.pump();
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    final c =
        (verify(() => h.categories.add(captureAny())).captured.last
                as AddCustomCategory)
            .category;
    expect(c.id, builtIn.first.id);
    expect(c.name, 'Groceries');
  });

  testWidgets('a category in use cannot be deleted', (tester) async {
    final h = Harness();
    final mine = ExpenseCategory(
      id: 'mine',
      name: 'Lunches',
      iconKey: 'dots',
      colorHex: 0xFF000000,
    );
    when(() => h.categories.state)
        .thenReturn(CategoryLoaded([...builtIn, mine]));
    when(() => h.expenses.state)
        .thenReturn(ExpenseLoaded([lunch.copyWith(categoryId: 'mine')]));
    await h.pump(tester);
    await h.push(tester, Routes.expenseCategories.name);
    expect(find.textContaining('1 record'), findsWidgets);
    await tester.tap(find.text('Lunches'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Delete category'));
    await tester.tap(find.text('Delete category'));
    await tester.pumpAndSettle();
    expect(find.text("Can't delete Lunches"), findsOneWidget);
    verifyNever(() => h.categories.add(any(that: isA<DeleteCustomCategory>())));
  });

  testWidgets('hidden categories are left out of the expense form', (
    tester,
  ) async {
    final h = Harness();
    when(() => h.categories.state).thenReturn(
      CategoryLoaded([
        builtIn.first.copyWith(hidden: true),
        ...builtIn.skip(1),
      ]),
    );
    await h.pump(tester);
    await h.push(tester, Routes.addExpense.name);
    await tester.tap(find.widgetWithText(MinimalSelect<String>, 'Category'));
    await tester.pumpAndSettle();
    expect(find.text(builtIn.first.name), findsNothing);
    expect(find.text(builtIn[1].name), findsWidgets);
  });
}
