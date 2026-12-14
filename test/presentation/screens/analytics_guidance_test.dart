import 'package:halia/presentation/bloc/settings/settings_bloc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

void main() {
  setUpAll(Harness.registerFallbacks);

  testWidgets('analytics guides the month', (tester) async {
    final h = Harness();
    await h.pump(tester, location: '/analytics');
    // Salary 2,000 in, lunch 120.50 out, this month.
    expect(
      find.text("₱1,879.50 left from this month's income"),
      findsOneWidget,
    );
    expect(find.text('BIGGEST THIS MONTH'), findsOneWidget);
    expect(find.textContaining('this month'), findsWidgets);
  });

  incomeTab();
  oneScreen();
  hidden();
}

void incomeTab() {
  testWidgets('income & expenses tab comments on the month', (tester) async {
    final h = Harness();
    await h.pump(tester, location: '/analytics');
    await tester.tap(find.text('Income & expenses'));
    await tester.pumpAndSettle();
    expect(find.text('COMMENTARY'), findsOneWidget);
    expect(find.text('You kept ₱1,879.50, 94% of income'), findsOneWidget);
    await tester.tap(find.text('Year'));
    await tester.pumpAndSettle();
    expect(find.text('COMMENTARY'), findsOneWidget);
  });
}

void oneScreen() {
  testWidgets('a computer window shows analytics on one screen', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester, location: '/analytics', size: const Size(1500, 700));
    expect(find.text('WHAT STANDS OUT'), findsOneWidget);
    expect(find.text('BY CATEGORY'), findsOneWidget);
    // Nothing scrolls up and down.
    expect(
      find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      ),
      findsNothing,
    );
    await tester.tap(find.text('Income & expenses'));
    await tester.pumpAndSettle();
    expect(find.text('COMMENTARY'), findsOneWidget);
    expect(find.text('INCOME BY SOURCE'), findsOneWidget);
  });
}

void hidden() {
  testWidgets('hidden amounts stay hidden on analytics', (tester) async {
    final h = Harness();
    when(() => h.settings.state).thenReturn(
      const SettingsState(themeMode: 'light', hideAmounts: true, loaded: true),
    );
    for (final size in [const Size(390, 844), const Size(1500, 700)]) {
      await h.pump(tester, location: '/analytics', size: size);
      for (final tab in ['Spending', 'Income & expenses']) {
        await tester.tap(find.text(tab));
        await tester.pumpAndSettle();
        expect(find.textContaining('120.50'), findsNothing);
        expect(find.textContaining('2,000'), findsNothing);
        expect(find.textContaining('*****'), findsWidgets);
      }
    }
  });
}
