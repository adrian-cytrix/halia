import 'package:flutter/widgets.dart' show Size, ValueKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/models/savings_challenge.dart';
import 'package:halia/domain/money/money.dart';
import 'package:halia/presentation/bloc/savings/savings_bloc.dart';
import 'package:halia/presentation/router/routes.dart';
import 'package:halia/presentation/screens/ipon_form_screen.dart';
import 'package:minimal_ui/minimal_ui.dart';
import 'package:mocktail/mocktail.dart';

import 'harness.dart';

void main() {
  setUpAll(Harness.registerFallbacks);

  final year = today.year + 1;
  SavingsChallenge challenge({
    SavingsMethod method = SavingsMethod.pairs,
    Map<int, SavingsTick>? ticks,
    bool connected = true,
  }) => SavingsChallenge(
    id: 'c1',
    name: 'Ipon $year',
    method: method,
    currency: Currency.php,
    startOn: DateTime(year),
    endOn: DateTime(year, 12, 31),
    fromAccountId: connected ? 'a1' : '',
    toAccountId: connected ? 'a2' : '',
    ticks: ticks ?? {1: SavingsTick(amount: php('1'), moved: true)},
  );

  Future<Harness> open(
    WidgetTester tester,
    SavingsChallenge c, {
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    final h = Harness();
    when(() => h.ipon.state).thenReturn(SavingsLoaded([c]));
    await h.pump(tester, size: size, textScale: textScale);
    await h.push(
      tester,
      Routes.iponChallenge.name,
      pathParameters: {'challengeId': 'c1'},
    );
    return h;
  }

  test('a challenge started in December is for the coming year', () {
    expect(defaultIponStart(DateTime(2026, 12, 26)), DateTime(2027));
    expect(defaultIponStart(DateTime(2027, 6, 5, 9)), DateTime(2027, 6, 5));
  });

  testWidgets('Wallet leads to the challenge', (tester) async {
    final h = Harness();
    when(() => h.ipon.state).thenReturn(SavingsLoaded([challenge()]));
    await h.pump(tester, location: '/wallet');
    await tester.ensureVisible(find.text('Ipon $year'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ipon $year'));
    await tester.pumpAndSettle();
    expect(find.text('Wallet to Savings'), findsOneWidget);
    expect(find.text('Jan $year'), findsWidgets);
  });

  testWidgets('Wallet starts the first one, and tells when loading failed', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester, location: '/wallet');
    await tester.ensureVisible(find.text('Start an ipon challenge'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start an ipon challenge'));
    await tester.pumpAndSettle();
    expect(find.text('Start challenge'), findsOneWidget);

    final broken = Harness();
    when(() => broken.ipon.state)
        .thenReturn(const SavingsError(StorageFailure('watchChallenges')));
    await broken.pump(tester, location: '/wallet');
    final row = find.text("Couldn't load your challenges");
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    verify(() => broken.ipon.add(const LoadSavings()));
  });

  testWidgets('tapping a day ticks it, tapping a ticked day clears it', (
    tester,
  ) async {
    final h = await open(tester, challenge());
    await tester.ensureVisible(find.text('₱365'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('₱365'));
    await tester.tap(find.text('₱1'));
    verify(() => h.ipon.add(const TickSavings('c1', 2, ticked: true)));
    verify(() => h.ipon.add(const TickSavings('c1', 1, ticked: false)));
  });

  testWidgets('the arrows move between months', (tester) async {
    await open(tester, challenge());
    expect(find.text('₱16'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Next month'));
    await tester.pumpAndSettle();
    expect(find.text('₱16'), findsNothing);
    expect(find.text('₱17'), findsOneWidget);
  });

  testWidgets('"you pick" lists every amount instead of a calendar', (
    tester,
  ) async {
    final h = await open(tester, challenge(method: SavingsMethod.pick));
    expect(find.text('Every month'), findsNothing);
    await tester.ensureVisible(find.text('₱20'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('₱20'));
    verify(() => h.ipon.add(const TickSavings('c1', 20, ticked: true)));
  });

  testWidgets('fits a computer and large text', (tester) async {
    await open(tester, challenge(), size: const Size(1500, 735));
    expect(tester.takeException(), isNull);
    await open(tester, challenge(), textScale: 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an unconnected challenge offers to connect', (tester) async {
    await open(tester, challenge(connected: false));
    expect(find.text('Not connected to Wallet'), findsOneWidget);
  });

  testWidgets('a new challenge asks for both accounts', (tester) async {
    final h = Harness();
    await h.pump(tester);
    await h.push(tester, Routes.addIpon.name);
    await tester.tap(find.text('Start challenge'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Choose both accounts'), findsOneWidget);
    verifyNever(() => h.ipon.add(any()));

    for (final (key, account) in [
      (const ValueKey('ipon-from'), 'Wallet'),
      (const ValueKey('ipon-to-a1'), 'Savings'),
    ]) {
      await tester.ensureVisible(find.byKey(key));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
      await tester.tap(find.text(account).last);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Start challenge'));
    await tester.pumpAndSettle();
    final c =
        (verify(() => h.ipon.add(captureAny())).captured.single
                as SaveChallenge)
            .challenge;
    expect(c.method, SavingsMethod.up);
    expect((c.fromAccountId, c.toAccountId), ('a1', 'a2'));
    expect(c.endOn, DateTime(c.startOn.year, 12, 31));
  });

  testWidgets('amount, step and year are the user\'s own', (tester) async {
    final h = Harness();
    await h.pump(tester);
    await h.push(tester, Routes.addIpon.name);
    expect(find.text('Ipon challenge'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('ipon-amount')), '50');
    await tester.enterText(find.byKey(const ValueKey('ipon-step')), '25.50');
    await tester.pump();
    expect(find.text('₱50, ₱75.50, ₱101, ₱126.50…'), findsOneWidget);
    await tester.tap(find.text('${today.year + 2}'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(MinimalSwitch));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(MinimalSwitch));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start challenge'));
    await tester.pumpAndSettle();
    final c =
        (verify(() => h.ipon.add(captureAny())).captured.single
                as SaveChallenge)
            .challenge;
    expect(c.planned(2), php('75.50'));
    expect(c.startOn, DateTime(today.year + 2));
    expect(c.endOn, DateTime(today.year + 2, 12, 31));
  });

  testWidgets('a weekly challenge has boxes on its own days only', (
    tester,
  ) async {
    await open(
      tester,
      SavingsChallenge(
        id: 'c1',
        name: 'Weekly',
        method: SavingsMethod.up,
        currency: Currency.php,
        frequency: SavingsFrequency.weekly,
        amount: php('50'),
        step: php('50'),
        startOn: DateTime(year),
        endOn: DateTime(year, 12, 31),
      ),
    );
    for (final v in ['₱50', '₱100', '₱150', '₱200', '₱250']) {
      expect(find.text(v), findsOneWidget);
    }
    expect(find.text('₱300'), findsNothing);
    expect(find.text('0 of 53 times'), findsOneWidget);
  });

  testWidgets('without Wallet it only keeps count', (tester) async {
    final h = Harness();
    await h.pump(tester);
    await h.push(tester, Routes.addIpon.name);
    await tester.ensureVisible(find.byType(MinimalSwitch));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(MinimalSwitch));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start challenge'));
    await tester.pumpAndSettle();
    final c =
        (verify(() => h.ipon.add(captureAny())).captured.single
                as SaveChallenge)
            .challenge;
    expect(c.connected, isFalse);
  });

  testWidgets('a started challenge keeps its plan', (tester) async {
    final h = Harness();
    when(() => h.ipon.state).thenReturn(SavingsLoaded([challenge()]));
    await h.pump(tester);
    await h.push(
      tester,
      Routes.editIpon.name,
      pathParameters: {'challengeId': 'c1'},
    );
    expect(find.text('Order'), findsNothing);
    expect(find.text('How often'), findsNothing);
    expect(find.textContaining('fixed once a box is ticked'), findsOneWidget);
  });
}
