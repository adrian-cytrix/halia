# minimal_ui guide

How Halia screens are built with [`minimal_ui`](https://github.com/wenkaifan0720/flutter_design_systems/tree/main/packages/minimal_ui) (0.4.x), `flutter_bloc`, `flutter_hooks` and `go_router`.

`minimal_ui` describes itself as "a precise, quiet design system: hairlines, dense rows, mono tabular figures and one primary colour, in three presets by day and by night". It requires **Flutter ≥ 3.47 / Dart ≥ 3.13** and depends on `material_ui`, `cupertino_ui`, `ui_core` and `lucide_icons_flutter`. It bundles the Geist and Geist Mono fonts.

It replaces the current neo-brutalist look: the cream `0xFFFFF4E0` background, yellow `0xFFFFE347` accent, 2.5 px black borders, `NeoContainer`, the `_appTheme` in `main.dart`, Tabler icons and Syncfusion charts. Don't mix the two looks on one screen. Migrate a screen fully or not at all.

## 1. App setup

```dart
// lib/main.dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await minimalLoadFonts();          // bundled Geist faces, before the first frame
  await configureInjection();        // async once Cocoon uses @preResolve
  runApp(const HaliaApp());
}
```

```dart
// lib/presentation/app/halia_app.dart
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

class HaliaApp extends StatelessWidget {
  const HaliaApp({super.key});

  @override
  Widget build(BuildContext context) => MultiBlocProvider(
        providers: [
          BlocProvider(create: (_) => getIt<AuthBloc>()..add(AuthCheckRequested())),
          BlocProvider(create: (_) => getIt<SettingsBloc>()..add(LoadSettings())),
        ],
        child: Builder(
          builder: (context) => MaterialApp.router(
            title: 'Halia',
            debugShowCheckedModeBanner: false,
            routerConfig: getIt<AppRouter>().router,
            theme: ThemeData(
              pageTransitionsTheme: const PageTransitionsTheme(builders: minimalPageTransitions),
            ),
            localizationsDelegates: [
              DesignLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates, // from material_ui
            ],
            supportedLocales: DesignLocalizations.supportedLocales,
            builder: (context, child) => BlocBuilder<SettingsBloc, SettingsState>(
              buildWhen: (a, b) => a.themePreset != b.themePreset || a.themeMode != b.themeMode,
              builder: (context, s) => MinimalTheme(
                data: MinimalThemeData.preset(s.themePreset, s.brightnessFor(MediaQuery.platformBrightnessOf(context))),
                child: MinimalToaster(child: child!),
              ),
            ),
          ),
        ),
      );
}
```

- **One `MaterialApp.router`.** Today there are two `MaterialApp`s swapped by auth state. With go_router, auth becomes a `redirect` (section 6) and the per-user data blocs move into a `ShellRoute` keyed by user id.
- `package:minimal_ui/minimal_host.dart` offers `MinimalHost`, which wires theme, transitions and toaster in one widget. Use it instead of the manual `builder` if you don't need the settings-driven preset.
- `MinimalTheme` applies the platform's Increase Contrast setting by itself.
- Use `AnimatedMinimalTheme` if the preset change should animate.

## 2. Presets, light and dark

- Presets: `'standard'`, `'graphite'`, `'ember'`. Each one has light and dark: `MinimalThemeData.preset(id, brightness)`, or `MinimalThemeData.standard()` / `.graphite()` / `.ember()`.
- Halia's default is `standard`, following the system brightness. Add `themePreset` (`String`) and `themeMode` (`system`/`light`/`dark`) to `SettingsState`, persisted by `LocalSettingsRepository` next to `default_currency`.
- **Brand colour:** if Halia needs its own accent, derive it once in `lib/presentation/theme/halia_theme.dart`:
  ```dart
  MinimalThemeData haliaTheme(Brightness b) => MinimalThemeData.from(primary: HaliaBrand.primary, neutral: HaliaBrand.neutral)
      .copyWith(shapes: const MinimalShapes(radius: 8));
  ```
  That file is the **only** place a `Color(0x…)` literal may appear.
- Density follows the platform by default (standard on phones, compact on desktop). Don't override it per screen.
- Every screen is checked in light and dark, at text scale 2.0, and in RTL (the gallery's Customize panel covers all three).

## 3. Tokens

Read theme values through `context.minimalTheme` and the static scales. Never use literals.

| Need | Use |
|---|---|
| Colours | `context.minimalTheme.colors.background`, `.card`, `.foreground`, `.mutedForeground`, `.border`, `.primary`, `.success`, `.destructive`, `.warning`, `.info` (plus `*Subtle` / `*Ink` variants) |
| Text | `context.minimalTheme.text.h1`, `.h2`, `.h3`, `.body`, `.bodySmall`, `.caption`, `.label`, `.mono`, `.figure`, `.giant` |
| Spacing | `MinimalSpacing.s4 … s64`; `MinimalInsets.all16`, `.horizontal8`, … |
| Corners | `MinimalCorners.r4 … r24`; prefer `theme.shapes` |
| Icons | `LucideIcons.*` with `MinimalIcon` / `MinimalIconSize.i16 … i32` |
| Motion | `MinimalMotion.fast` / `.base` / `.slow`, `MinimalMotion.out` |

`Colors.*`, `Color(0x…)`, `TextStyle(...)` literals, `EdgeInsets` with magic numbers, `BoxDecoration` borders and `NeoContainer` are not allowed in new or migrated screens.

### Icons and categories

Category `iconKey` strings map to Tabler icons today (`data/core/categories_data.dart`, `income_categories_data.dart`). Add one `iconForKey(String key) → IconData` lookup to Lucide in `lib/presentation/icons.dart`, keep the stored keys unchanged, and fall back to `LucideIcons.circle` for unknown keys. `colorHex` stays user data (a category colour), passed to `MinimalListTile(iconColor:)`. It is not a theme colour.

## 4. Money and figures: tabular numerals

Amounts must line up in columns and must not jitter while values change.

- `text.figure` (h3 size, Geist Mono, tabular figures) is for a figure that leads its line: a total, a balance.
- `text.giant` (Geist Mono) is for the largest KPI, for example the dashboard net worth.
- `text.mono` (12/16, Geist Mono, tabular) is for dense amounts, IDs, stock symbols and quantities.
- `MinimalListTile(meta: …)` already prints in mono. Put the formatted amount there.
- `MinimalStat(label:, value:, delta:, deltaUp:, deltaGood:)` is for KPI tiles.
- `minimal_ui` **does not format numbers**. Always pass a pre-formatted `String` from `MoneyFormatter` (see `db-and-domain.md`). Never pass `amount.toString()` or `toStringAsFixed`.
- Sign and colour: expenses `colors.destructive`, incomes `colors.success`, zero `colors.mutedForeground`. Use one `MoneyText` widget in `lib/presentation/widgets/money_text.dart`:

```dart
class MoneyText extends StatelessWidget {
  const MoneyText(this.money, {super.key, this.signed = false, this.lead = false});
  final Money money;
  final bool signed, lead;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    final color = money.isZero ? t.colors.mutedForeground
        : money.isNegative ? t.colors.destructive
        : signed ? t.colors.success : t.colors.foreground;
    return Text(
      MoneyFormatter.of(context).format(money, signed: signed),
      style: (lead ? t.text.figure : t.text.mono).copyWith(color: color),
      textAlign: TextAlign.end,
    );
  }
}
```

**Money input:** use `MinimalTextField(label:, controller:, keyboardType: const TextInputType.numberWithOptions(decimal: true), error: state.amountError)`. The bloc parses the string with `Money.parse`. `MinimalNumberField` is a bounded stepper (`value`/`min`/`max`), so use it for share counts, not for amounts.

## 5. Components to use

| Need | Component |
|---|---|
| Page | `MinimalScaffold(topBar: MinimalAppBar(title:, actions:), body:, footer:, floating:)` |
| Lists | `MinimalListSection(children: [MinimalListTile(title:, subtitle:, icon:, meta:, trailing:, onTap:)])`, `MinimalSectionHeader` |
| Loading / empty / error | `MinimalLoadingState(message:)`, `MinimalEmptyState(icon:, title:, body:, actionLabel:, onAction:)`, `MinimalErrorState(title:, message:, onRetry:)`, `MinimalSkeleton` |
| Buttons | `MinimalButton('Save', onPressed:)`, `variant: MinimalButtonVariant.secondary`, ghost, destructive; `MinimalIconButton` |
| Forms | `MinimalForm`, `MinimalFormSection`, `MinimalTextField`, `MinimalSelect` + `MinimalSelectOption`, `MinimalDatePicker`, `MinimalSwitch`, `MinimalSegmentedButton` |
| Feedback | `showMinimalSnackBar(context, 'Saved')`, `showMinimalDialog<bool>(context, builder: (_) => const MinimalDialog(title:, message:, confirmLabel:, cancelLabel:, destructive: true))` |
| Sheets and menus | `showMinimalBottomSheet`, `showMinimalActionSheet`, `showMinimalMenu` |
| Navigation shell | `MinimalNavigationBar(items: [MinimalNavItem(icon, label)], selectedIndex:, onDestinationSelected:)` on phones, `MinimalNavigationRail` on wide windows |
| KPIs and charts | `MinimalStat`, `MinimalStatRow`, `MinimalLineChart`, `MinimalBarChart`, `MinimalPieChart`, `MinimalAreaChart`, `MinimalSparkline`, `MinimalMeter` (budget progress) |
| Tables | `MinimalDataTable` / `MinimalTable` (stock portfolio, history on desktop) |

Need something that isn't there? Compose it from `minimal_ui` parts in `lib/presentation/widgets/`. Don't restyle Material widgets.

Per-component styling goes through `MinimalStyle` (widget-level `style:` or app-wide `theme.components`), not wrapper `Container`s.

## 6. Routing with go_router

```dart
// lib/presentation/router/app_router.dart
@lazySingleton
class AppRouter {
  AppRouter(this._auth);
  final AuthBloc _auth;   // registered as a lazySingleton so the router and the tree share it

  late final router = GoRouter(
    initialLocation: Routes.dashboard.path,
    refreshListenable: GoRouterRefreshStream(_auth.stream),
    redirect: (context, state) {
      final signedIn = _auth.state is AuthAuthenticated;
      final onAuth = state.matchedLocation.startsWith('/auth') || state.matchedLocation == '/';
      if (!signedIn) return onAuth ? null : Routes.landing.path;
      if (onAuth) return Routes.dashboard.path;
      return null;
    },
    routes: [
      GoRoute(path: '/', name: Routes.landing.name, builder: (_, __) => const LandingScreen()),
      GoRoute(path: '/auth/login', name: Routes.login.name, builder: (_, __) => const LoginScreen()),
      GoRoute(path: '/auth/signup', name: Routes.signup.name, builder: (_, __) => const SignupScreen()),
      ShellRoute(
        builder: (context, state, child) => UserScope(child: child), // provides per-user data blocs, keyed by user id
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (context, state, shell) => MainShell(shell: shell), // MinimalNavigationBar / Rail
            branches: [
              StatefulShellBranch(routes: [GoRoute(path: '/dashboard', name: Routes.dashboard.name, builder: (_, __) => const DashboardScreen())]),
              StatefulShellBranch(routes: [GoRoute(path: '/wallet', name: Routes.wallet.name, builder: (_, __) => const WalletScreen(), routes: [
                GoRoute(path: 'accounts/new', name: Routes.addAccount.name, builder: (_, __) => const AddAccountScreen()),
                GoRoute(path: 'accounts/:accountId/edit', name: Routes.editAccount.name,
                    builder: (_, s) => EditAccountScreen(accountId: s.pathParameters['accountId']!)),
                GoRoute(path: 'transfer', name: Routes.transfer.name, builder: (_, __) => const TransferScreen()),
              ])]),
              StatefulShellBranch(routes: [GoRoute(path: '/history', name: Routes.history.name, builder: (_, __) => const HistoryScreen())]),
              StatefulShellBranch(routes: [GoRoute(path: '/stocks', name: Routes.stocks.name, builder: (_, __) => const StocksScreen())]),
              StatefulShellBranch(routes: [GoRoute(path: '/settings', name: Routes.settings.name, builder: (_, __) => const SettingsScreen())]),
            ],
          ),
        ],
      ),
    ],
  );
}
```

Rules:
- Route names live in one `enum Routes { landing, login, …; String get path => … }`. Navigate with `context.goNamed(Routes.x.name)` / `context.pushNamed(...)`.
- Pass **IDs** in path parameters (`accountId`, `expenseId`, `budgetId`) and look the entity up from bloc state in the destination. Today `EditExpenseScreen` etc. receive whole objects through constructors. Change them to IDs so deep links and web refresh work. Don't use `extra` for entities.
- `context.pop(result)` replaces `Navigator.pop(context, result)`.
- `main_screen.dart` has five tabs (Home → `DashboardScreen`, Wallet, History, Invest → `StocksScreen`, Settings) and pushes `AddExpenseScreen` / `AddIncomeScreen` from the FAB. These map to the five `StatefulShellBranch`es above, plus `/expenses/new` and `/incomes/new` routes outside the shell (so they cover the tab bar).
- `GoRouterRefreshStream` is a small `ChangeNotifier` that listens to a stream. Add it to `lib/presentation/router/`.
- **Per-user state:** today `_AuthenticatedApp` is keyed by user id so that every data bloc is rebuilt on account switch. Keep that guarantee in `UserScope` (key it with `ValueKey(userId)`). It provides blocs from the get_it `'session'` scope, which holds that user's open Cocoon file.
- **Wait for the session:** "signed in" isn't enough to show data screens. The redirect also checks that `SessionCubit` is `SessionReady` (the user's Cocoon file is open and the one-time import is done), and shows a `MinimalLoadingState` route (`/session`) until then. Add `SessionCubit.stream` to `refreshListenable` (merge it with the auth stream).
- Migrate call sites one screen at a time. `Navigator.push` still works under `MaterialApp.router` in the meantime, but new code uses names.

## 7. flutter_hooks patterns

Halia already uses hooks (`useTextEditingController` about 20 times, `useState` about 24, `useMemoized` 11, `useListenable` 3, `useEffect` 1). The boundary:

| State | Where |
|---|---|
| Data from repositories, validation that business rules depend on, submit status, selected account/category for a transaction | Bloc state |
| `TextEditingController`, `FocusNode`, `ScrollController`, `AnimationController`, `TabController` | Hooks (`useTextEditingController`, `useFocusNode`, …) |
| Visual-only toggles (expanded card, obscured password, chart series visibility) | `useState` |
| Cheap derived values for rendering (sorted copy, grouped-by-day map) | `useMemoized(() => …, [items])` |
| Rebuild on a controller's changes | `useListenable(controller)` |
| Navigation and snackbars after a state change | `BlocListener` with `listenWhen` |
| Kicking off loading | `BlocProvider(create: (_) => …..add(Started()))` |

Don'ts:
- Don't keep amounts in `useState<double>`. Text goes in the controller, and the bloc parses it.
- Don't put `useEffect` with `context.read<…>().add(...)` on every build.
- Don't create a controller in `build` without a hook.
- Don't put a controller in bloc state.

Form pattern:

```dart
class AddExpenseView extends HookWidget {
  const AddExpenseView({super.key});

  @override
  Widget build(BuildContext context) {
    final amount = useTextEditingController();
    final note = useTextEditingController();
    final state = context.watch<AddExpenseBloc>().state;

    return BlocListener<AddExpenseBloc, AddExpenseState>(
      listenWhen: (a, b) => a.status != b.status,
      listener: (context, s) {
        if (s.status == FormStatus.success) { showMinimalSnackBar(context, context.l10n.expenseSaved); context.pop(); }
        if (s.status == FormStatus.failure) showMinimalSnackBar(context, s.failure!.message(context));
      },
      child: MinimalScaffold(
        topBar: MinimalAppBar(title: context.l10n.addExpense),
        body: MinimalForm(children: [
          MinimalTextField(
            label: context.l10n.amount,
            controller: amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            error: state.amountError?.message(context),
            onChanged: (v) => context.read<AddExpenseBloc>().add(AmountChanged(v)),
          ),
          MinimalTextField(label: context.l10n.note, controller: note,
              onChanged: (v) => context.read<AddExpenseBloc>().add(NoteChanged(v))),
        ]),
        footer: MinimalButton(
          context.l10n.save,
          onPressed: state.canSubmit ? () => context.read<AddExpenseBloc>().add(const Submitted()) : null,
        ),
      ),
    );
  }
}
```

## 8. Screen checklist

- [ ] Only `minimal_ui` components and tokens. No `Colors.*`, `Color(0x…)`, raw `TextStyle`, `NeoContainer`, Tabler or Syncfusion
- [ ] Loading, loaded, empty and error each render with the `Minimal*State` widgets
- [ ] Amounts shown via `MoneyText` / `meta:` in mono tabular figures, never `double`
- [ ] Light and dark for the chosen preset, text scale 2.0, RTL, screen reader labels on icon-only buttons
- [ ] Route registered by name, IDs in path params, deep link opens it
- [ ] Hooks only for ephemeral state; navigation and snackbars in `BlocListener`
- [ ] Bloc tests and one widget test per state
