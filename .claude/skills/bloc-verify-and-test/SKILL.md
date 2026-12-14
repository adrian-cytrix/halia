---
name: bloc-verify-and-test
description: Review a Halia Bloc or Cubit against the project's BLoC rules (repository interfaces only, Money not double, typed failures, no swallowed errors, atomic money operations) and write bloc_test and widget tests. Use after creating or changing any bloc, or when asked to test or verify state management.
---

> **Update 2026-11-22:** Firebase has been removed entirely (Auth, Firestore, config, import). Halia has no sign-in and one on-device database, `halia.cocoon`. Sections below about sign-in, uids, `AuthRepository`, `FirebaseAuth` or the Firestore import are historical; see `CLAUDE.md` for the current state.

# Verify and test a bloc

Uses `flutter_bloc`, `bloc_test`, `mocktail`, `equatable`, and `injectable` for DI.

## 1. Review checklist

Fix each failing item before writing tests:

- [ ] **Dependencies:** only repository interfaces from `lib/domain/repositories/`, injected through the constructor and annotated `@injectable`. No `FirebaseAuth`, `FirebaseFirestore`, `Cocoon`, `*Doc` types, `getIt` calls or Flutter widgets inside the bloc. (Today `AccountBloc` injects `FirebaseAuth` to read `currentUser.uid`. With per-user Cocoon files the repositories don't need a uid, so drop it. Only `AuthBloc`/`SessionCubit` talk to `AuthRepository`.)
- [ ] **No swallowed errors:** no empty `catch (e) {}`. Write failures become an error state or a one-shot `failure` field the UI shows. (Today `AccountBloc` add/update/delete/transfer swallow everything.)
- [ ] **Typed failures:** error states carry a `Failure` (or a stable code), not `err.toString()`. The UI maps failures to localized text.
- [ ] **Money:** state and events use `Money` (or `Decimal` at `kPriceScale` for prices). User input arrives as `String` and is parsed with `Money.parse`, and parse errors become field errors. No `double` arithmetic on balances.
- [ ] **Atomic money operations:** adding, editing or deleting an expense or income, transfers and stock trades each call **one** repository method that adjusts the balance inside `runTransaction`. No bloc or screen computes `balance ± amount` or sends `UpdateAccount` for it. (Today the add/edit expense and income screens, `TransferFunds` and `StocksBloc` all do.)
- [ ] **Streams:** subscriptions go through `emit.forEach` / `emit.onEach` (so they cancel on close and on restart). Remove unused `StreamSubscription` fields and the `close()` overrides that only cancel them.
- [ ] **Concurrency:** use `bloc_concurrency` transformers on purpose: `restartable()` for load/watch/search, `droppable()` for submit, `sequential()` where order matters.
- [ ] **State shape:** immutable `Equatable` states with correct `props`, `const` constructors, unmodifiable lists. A sealed/abstract base, or one class with a `status` enum, used consistently within the bloc.
- [ ] **Per-user lifetime:** data blocs are registered with `@Scope('session')` and provided under the user-keyed `UserScope`, so they are disposed when the session scope pops on sign-out or user switch. App-wide blocs (`AuthBloc`, `SessionCubit`, device settings) are the only ones outside it.
- [ ] No `BuildContext`, controllers or navigation in the bloc.

## 2. bloc_test

File: `test/presentation/bloc/<feature>/<name>_bloc_test.dart`, mirroring `lib/`.

```dart
class _MockAccountRepository extends Mock implements AccountRepository {}
class _MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  late _MockAccountRepository accounts;
  late _MockAuthRepository auth;

  final php = Currency.php;
  final wallet = Account(id: 'a1', name: 'Wallet', type: AccountType.wallet,
      balance: Money.fromMinor(150000, php), iconKey: 'wallet', colorHex: 0xFF000000);
  final bank = wallet.copyWith(id: 'a2', name: 'Bank', type: AccountType.bank, balance: Money.fromMinor(0, php));

  setUpAll(() {
    registerFallbackValue(wallet);
    registerFallbackValue(Money.zero(php));
  });

  setUp(() {
    accounts = _MockAccountRepository();
    auth = _MockAuthRepository(); // only if the bloc still needs it during the transition
  });

  AccountBloc build() => AccountBloc(accounts);

  blocTest<AccountBloc, AccountState>(
    'emits Loaded when accounts stream',
    setUp: () => when(() => accounts.watchAccounts()).thenAnswer((_) => Stream.value([wallet])),
    build: build,
    act: (b) => b.add(LoadAccounts()),
    expect: () => [isA<AccountLoading>(), AccountLoaded([wallet])],
  );

  blocTest<AccountBloc, AccountState>(
    'emits Error when the stream fails',
    setUp: () => when(() => accounts.watchAccounts()).thenAnswer((_) => Stream.error(const NetworkFailure())),
    build: build,
    act: (b) => b.add(LoadAccounts()),
    expect: () => [isA<AccountLoading>(), const AccountError(NetworkFailure())],
  );

  blocTest<AccountBloc, AccountState>(
    'transfer is one atomic repository call with exact amounts',
    setUp: () => when(() => accounts.transfer(from: any(named: 'from'), to: any(named: 'to'), amount: any(named: 'amount')))
        .thenAnswer((_) async {}),
    build: build,
    act: (b) => b.add(TransferFunds(fromAccount: wallet, toAccount: bank, amount: Money.parse('0.10', php))),
    verify: (_) => verify(() => accounts.transfer(from: 'a1', to: 'a2', amount: Money.fromMinor(10, php))).called(1),
  );
}
```

Event names and constructors above are illustrative. Match the real events in `lib/presentation/bloc/<feature>/`.

Cover at minimum:

- Initial state.
- Every event's happy path.
- Every repository failure, including writes that used to be swallowed.
- Empty data.
- Money exactness: `0.10 + 0.20` shows as `0.30`; amount input `'1.005'` (PHP) and `'abc'` become field errors, not exceptions; totals are computed with explicit rounding.
- Concurrency: double submit → one repository call (`droppable`), and reload while loading → latest wins (`restartable`).
- Close: with a `StreamController`, `await bloc.close()` leaves `hasListener == false`.

## 3. Widget tests

`class _MockAccountBloc extends MockBloc<AccountEvent, AccountState> implements AccountBloc {}`. Pump the view under a test harness: `MinimalTheme(data: MinimalThemeData.preset('standard', Brightness.light))`, `DesignLocalizations` + `GlobalMaterialLocalizations.delegates`, and a `GoRouter` if the view navigates (assert the location after a tap). Write one test per state, one per primary action (`verify(() => bloc.add(...))`), and one dark-preset test.

Also replace the stale `test/widget_test.dart` counter test with a smoke test that pumps `HaliaApp` (or `ZeroSumApp` before the rename) with a mocked `AuthRepository` and mocked session repositories registered in `getIt` (call `getIt.reset()` in `tearDown`).

For repository-level tests against real Cocoon, use the `cocoon-db-schema` skill, which opens a temp file. Bloc tests always mock repositories.

## 4. Verify

```bash
dart format --output=none --set-exit-if-changed .
dart analyze --fatal-infos
flutter test test/presentation/bloc/<feature>/
flutter test
```

While fixing a failure, re-run only that file. Report the checklist items that failed and how you fixed them, the tests you added, and the final `flutter test` summary line.
