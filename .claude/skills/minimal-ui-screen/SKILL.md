---
name: minimal-ui-screen
description: Build or migrate a Halia screen to minimal_ui (tokens, presets, tabular money figures) with a BLoC, flutter_hooks for ephemeral state, and a named go_router route. Use when creating a screen or form, or when replacing NeoContainer, the old theme, Navigator.push, Tabler icons or Syncfusion charts on a screen.
---

# Build or migrate a minimal_ui screen

Reference: `docs/minimal-ui-guide.md`. Check component names and parameters against the installed `minimal_ui` version (`MinimalListTile`, `MinimalScaffold`, `MinimalTextField`, …) before using them.

## Rules

- Only `minimal_ui` components and tokens: `context.minimalTheme.colors/text`, `MinimalSpacing`, `MinimalInsets`, `LucideIcons`. No `Colors.*`, `Color(0x…)`, raw `TextStyle`, magic `EdgeInsets`, `NeoContainer`, Tabler or Syncfusion.
- Imports come from `package:material_ui/material_ui.dart`, not `package:flutter/material.dart`.
- Business state lives in the bloc. Hooks hold only controllers, focus nodes and visual toggles. Navigation and snackbars go in `BlocListener`.
- Render loading / loaded / empty / error with `MinimalLoadingState`, the content, `MinimalEmptyState` and `MinimalErrorState`.
- Amounts are pre-formatted with `MoneyFormatter` and shown in mono tabular figures (`MoneyText`, `meta:`, `MinimalStat`). Money input is a `String` parsed by the bloc with `Money.parse`.
- Routes use names from `Routes`, with IDs in path parameters. No `Navigator.push` in the migrated screen.
- Migrate the whole screen. Don't leave a half-old, half-new look.

## Steps

1. **Read the existing screen** (if migrating): list its blocs, the state it reads, the events it adds, every `Navigator` call, every hook, every theme literal, and its money display and input code. That list is your checklist.
2. **Bloc:** make sure the screen's bloc exposes what it needs, in `Money`, with explicit loading/empty/error states. For forms, add field-changed events, a `Submitted` event, `FormStatus`, and per-field errors (amount parse errors included). If the bloc changes, run `bloc-verify-and-test`.
3. **Route:** add or confirm the `GoRoute` in `lib/presentation/router/app_router.dart` with a `Routes` name and path params for IDs. Change callers to `context.goNamed` / `pushNamed`. Screens that took whole entities in constructors now take IDs and read the entity from bloc state.
4. **Layout:** `MinimalScaffold(topBar: MinimalAppBar(...), body: ..., footer: ...)`. Inside it, a `BlocBuilder` with an exhaustive `switch` over states, and lists as `MinimalListSection` + `MinimalListTile(icon: iconForKey(..), iconColor: Color(category.colorHex), meta: formattedAmount)`.
5. **Hooks:** `useTextEditingController` / `useFocusNode` / `useScrollController` for inputs and scrolling, `useState` only for visual toggles, `useMemoized` for render-only derived lists. Remove any `useState` that holds domain data or parsed amounts.
6. **Feedback:** `showMinimalSnackBar`, `showMinimalDialog` (destructive confirms), `showMinimalBottomSheet`, all called from `BlocListener` or `onPressed`.
7. **Charts and icons:** replace Syncfusion with `MinimalLineChart` / `MinimalBarChart` / `MinimalPieChart` / `MinimalSparkline`, and Tabler with `LucideIcons` through `iconForKey`. Chart geometry may use `double`, converted from `Decimal` at the chart boundary only.
8. **Strings:** put user-facing text in l10n (if ARB files exist yet; otherwise collect them in one `strings.dart` and note it).
9. **Tests:** widget tests that pump the view with a `MockBloc` in each state inside `MinimalTheme` (use `MinimalThemeData.preset('standard', Brightness.light)` and `.dark`), assert the right `Minimal*State` widget or content, tap the primary action and verify the event. Add one test at `textScaler: TextScaler.linear(2)` to catch overflow.
10. **Verify:** `dart format --output=none --set-exit-if-changed . && dart analyze --fatal-infos && flutter test`. Then grep the touched files for `Colors\.|Color\(0x|TextStyle\(|NeoContainer|Navigator\.|MaterialPageRoute|tabler|syncfusion|double .*amount|package:flutter/material.dart`. All must be empty, apart from `Color(category.colorHex)` (user data) and chart geometry.

## Report

What was migrated, the routes added or changed, hooks removed or kept, tests added and their results, and any `minimal_ui` gap you had to compose around.
