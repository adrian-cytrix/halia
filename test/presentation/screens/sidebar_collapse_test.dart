import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

void main() {
  setUpAll(Harness.registerFallbacks);

  testWidgets('the desktop sidebar collapses to icons and opens again', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester, location: '/wallet', size: const Size(1500, 735));
    expect(find.text('Halia'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Collapse sidebar'));
    await tester.pumpAndSettle();
    expect(find.text('Halia'), findsNothing);
    expect(find.bySemanticsLabel('Expand sidebar'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Expand sidebar'));
    await tester.pumpAndSettle();
    expect(find.text('Halia'), findsOneWidget);
  });
}
