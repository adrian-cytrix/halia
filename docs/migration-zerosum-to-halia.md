# Migration: zerosum → Halia

> **Update 2026-11-22:** Firebase has been removed entirely (Auth, Firestore, config, import). Halia has no sign-in and one on-device database, `halia.cocoon`. Sections below about sign-in, uids, `AuthRepository`, `FirebaseAuth` or the Firestore import are historical; see `CLAUDE.md` for the current state.

This doc has three parts. Each part ships as its own PR (or series of PRs), in this order:

1. **Upgrade to the latest Flutter SDK.** Do this first, because `minimal_ui` needs Flutter ≥ 3.47.
2. **Rename `zerosum` → `halia`.**
3. **Map Firebase → Cocoon DB.** The schema and money detail are in `db-and-domain.md`.

The UI move to `minimal_ui` + `go_router` is covered in `minimal-ui-guide.md`. It can start once part 1 lands.

**Decisions so far (2026-11-22):** app IDs stay `com.example.zerosum` (not publishing); per-share stock prices use 4 decimals; Firebase Auth stays and each user's data lives in their own on-device Cocoon file; the web target goes away with Cocoon.

> Sources for the Flutter facts below: the official "What's new in Flutter 3.47" post (Aug 2026), the breaking-changes index on docs.flutter.dev, and the official guides for the standalone `material_ui`/`cupertino_ui` packages and for UIScene. Re-check version numbers against the release notes of the SDK you actually install. Where this doc says **verify**, the fact came from a secondary source or needs confirming on the live page.

---

## Part 1: Upgrade to the latest Flutter SDK

### 1.0 Where the repo starts

| Item | Current value | Target |
|---|---|---|
| Dart constraint (`pubspec.yaml`) | `sdk: ^3.11.3` | the Dart version bundled with the installed Flutter (≥ 3.13 for `minimal_ui`), plus `flutter: ">=3.47.0"` |
| Flutter in `pubspec.lock` | `>=3.35.0` | latest stable (3.50 as of Nov 2026) |
| iOS deployment target | `13.0` | **15.0** (Flutter 3.47+ minimum) |
| macOS deployment target | `10.15` | **12.0** (Flutter 3.47+ minimum) |
| iOS lifecycle | Already on UIScene (`FlutterImplicitEngineDelegate`, `SceneDelegate.swift`, scene manifest in `Info.plist`) | keep it and verify |
| iOS/macOS deps | No `Podfile` committed | Swift Package Manager |
| Android Gradle Plugin | 8.11.1 | 9.1.0 (3.47 matrix) |
| Kotlin Gradle Plugin | 2.2.20 | 2.4.0 (3.47 matrix) |
| Gradle wrapper | 8.14 | 9.3.1 (3.47 matrix) |
| Java | 17 | 17 (minimum) |
| Android Kotlin setup | `id("kotlin-android")` + `kotlinOptions` | built-in Kotlin (migration guide added in 3.44) |
| Desktop renderer | Skia | Impeller is the default on macOS, Windows and Linux since 3.47 |
| UI libraries | `package:flutter/material.dart` in 27 files | `package:material_ui/material_ui.dart` |

### 1.1 SDK and pub

```bash
flutter channel stable
flutter upgrade
flutter --version
flutter pub outdated
```

In `pubspec.yaml`:

```yaml
environment:
  sdk: ^3.13.0        # raise to the Dart version that `flutter --version` reports
  flutter: ">=3.47.0"
```

Then run `flutter pub upgrade --major-versions` and read every major bump's changelog. These packages need attention:

- `firebase_*` / `cloud_firestore`: they will be removed in Part 3. Upgrade only as far as needed to build.
- `syncfusion_flutter_charts` and `tabler_icons_next`: check that they work with the standalone UI packages (see 1.2). `minimal_ui` ships charts (`MinimalLineChart`, `MinimalBarChart`, `MinimalPieChart`, `MinimalAreaChart`, `MinimalSparkline`) and Lucide icons, so replacing both is the expected end state.
- Add `decimal`, `go_router`, `minimal_ui`, `material_ui`, `cupertino_ui` now, plus `bloc_test` and `mocktail` as dev deps.

### 1.2 Standalone `material_ui` / `cupertino_ui`

Material and Cupertino are now published as packages (1.0 shipped with Flutter 3.47). The in-SDK libraries are frozen and formally deprecated from Flutter 3.50. `minimal_ui` 0.4 already depends on `material_ui ^1.9.0` and `cupertino_ui ^1.0.0`.

```bash
flutter pub add material_ui
flutter pub add cupertino_ui          # only if any file imports cupertino.dart
dart fix --apply --code=migrate_design_widgets
dart fix --apply                      # second pass: remaining fixes and import sorting
```

- The fix rewrites `import 'package:flutter/material.dart';` → `import 'package:material_ui/material_ui.dart';` and the same for Cupertino. If it fails to update `pubspec.yaml`, add the packages by hand and run it again.
- **Localizations:** replace the three `Global*Localizations.delegate` entries with `localizationsDelegates: GlobalMaterialLocalizations.delegates`, imported from `material_ui`. Add `DesignLocalizations.delegate` for `minimal_ui`'s shared labels (see the UI guide).
- **Compatibility bridge:** if a dependency still uses in-SDK Material, wrap the app with `MaterialUiCompatibilityBridge(child: child!)` in `MaterialApp.router(builder: ...)`. It passes theme and localizations down, but it **does not** fix type mismatches when a package's public API exposes in-SDK types (`ColorScheme`, `TextTheme`, `FloatingActionButtonLocation`). Such packages must be upgraded or replaced. Check `syncfusion_flutter_charts` first.
- `cupertino_icons` is an icon font package and is unaffected.

### 1.3 Breaking changes between 3.35 and 3.50 to check

Run `dart fix --dry-run` first. Then grep for each item below and read its page in the breaking-changes index on docs.flutter.dev.

| Released | Change | What to check here |
|---|---|---|
| 3.44 | Page transition builders reorganised | `minimalPageTransitions` replaces the theme's builders anyway |
| 3.44 | `ListTile` reports a debug error when wrapped in a coloured widget | `NeoContainer` around `ListTile` in the screens. This goes away with `MinimalListTile` |
| 3.44 | `onReorder` deprecated, `cacheExtent`/`cacheExtentStyle` deprecated, `IconData` is `final` | `grep -rn "onReorder\|cacheExtent\|extends IconData" lib` |
| 3.44 | Migrating Android projects to built-in Kotlin | see 1.6 |
| 3.44 | Large-screen orientation/resizability restrictions ignored on Android 17 | test tablet/foldable layouts |
| 3.47 | `describeEnum` removed | `grep -rn describeEnum lib` → use `.name` |
| 3.47 | Semantics header / `headingLevel` behaviour on iOS and Android | screen-reader pass on headers |
| 3.50 | `DropdownButtonFormField` gains `enabled` and `onChanged` becomes optional (`material_ui` 1.8.0) | dropdowns in the add/edit screens |
| 3.50 | Stricter Android `Intent` verification for app entrypoints; engine flags restricted in release mode | `AndroidManifest.xml` intent filters; any `--dart-flags` in release |
| 3.50 | Web `viewport-fit=cover` `SafeArea` support | `web/index.html` viewport meta |

### 1.4 iOS

- **UIScene.** This is mandatory for builds made with Xcode 27 / the iOS 27 SDK: apps that haven't adopted it fail to launch. The repo is **already migrated**. `AppDelegate.swift` conforms to `FlutterImplicitEngineDelegate` and registers plugins in `didInitializeImplicitFlutterEngine`, `SceneDelegate.swift` exists, and `Info.plist` has `UIApplicationSceneManifest`. Verify the following and don't add anything back:
  - `GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)` is the only registration. There must be no `register(with: self)` in `didFinishLaunching`.
  - No code reads `UIApplication.shared.delegate?.window`, `keyWindow` or `UIScreen.main` (they are nil or deprecated under UIScene).
  - Any plugin added later supports the scene lifecycle.
- **Deployment target:** set `IPHONEOS_DEPLOYMENT_TARGET = 15.0` in every configuration of `ios/Runner.xcodeproj/project.pbxproj` (currently three places at `13.0`).
- **Swift Package Manager:** CocoaPods is in maintenance mode. Run `flutter config --enable-swift-package-manager` and build once. Flutter adds the `FlutterGeneratedPluginSwiftPackage` reference to the Xcode project. Commit that change. Removing Firebase removes the heaviest pods-era dependency.
- **Display name and bundle ID** are part of the rename (Part 2).

### 1.5 macOS

- `MACOSX_DEPLOYMENT_TARGET` `10.15` → `12.0` in `macos/Runner.xcodeproj/project.pbxproj`.
- Impeller (Metal) is the default. Wide-gamut colour is on by default. If you need a temporary opt-out while debugging rendering, set `FLTEnableImpeller` to `false` in `macos/Runner/Info.plist`. Remove it again, because the fallback is going away.
- Intel Macs are being phased out. The CLI warns on Intel hosts or dual-arch targets. Opt in early with `flutter config --enable-macos-arm64-only` if nobody builds on Intel.
- SPM applies here too (same flag as iOS).

### 1.6 Android

`android/settings.gradle.kts`:

```kotlin
plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "9.1.0" apply false
    id("org.jetbrains.kotlin.android") version "2.4.0" apply false   // drop after built-in Kotlin migration
    // id("com.google.gms.google-services") ... → remove in Part 3 with Firebase
}
```

`android/gradle/wrapper/gradle-wrapper.properties`: `distributionUrl=https\://services.gradle.org/distributions/gradle-9.3.1-all.zip`.

`android/app/build.gradle.kts`:
- Follow the official "Migrating Flutter Android projects to built-in Kotlin" guide. AGP 9 compiles Kotlin itself, so the `kotlin-android` plugin and the `kotlinOptions { jvmTarget }` block are replaced as that guide describes. **Verify** the exact replacement on the guide before editing.
- Keep `compileSdk = flutter.compileSdkVersion`, `minSdk = flutter.minSdkVersion`, `targetSdk = flutter.targetSdkVersion`. With 3.47 these resolve to API 36 / 24 / 36.
- `release { signingConfig = signingConfigs.getByName("debug") }` is the template default. Set up a real release signing config before any store upload. That is out of scope for these PRs, but flag it.

Then run `flutter build apk --debug` and `flutter build appbundle --release` (the release build catches R8 and intent-verification issues).

### 1.7 Windows and Linux

- Impeller (Vulkan) is the default. Temporary opt-outs, for debugging only:
  - Windows, `windows/runner/main.cpp`: `project.set_impeller_switch(flutter::ImpellerSwitch::Disabled);`
  - Linux, `linux/runner/my_application.cc`: `fl_dart_project_set_enable_impeller(project, FALSE);`
- Check on a machine without Vulkan drivers (some VMs) that the app still starts. Record the result.
- Desktop flavors are now supported (`flutter build windows --flavor <name>`). Only use them if Halia adds flavors.

### 1.8 Web

> The web target is dropped once Cocoon replaces Firestore (Cocoon is native-only, see 3.4). Until then, keep it building.

- `web/index.html` and `web/manifest.json` names belong to the rename (Part 2).
- Wasm is optional: `flutter build web --release --wasm`. It needs `package:web`, not `dart:html` (`grep -rn "dart:html" lib` should be empty).

### 1.9 Verify Part 1

```bash
dart fix --dry-run          # expect nothing left
dart format --output=none --set-exit-if-changed .
dart analyze --fatal-infos
flutter test
flutter build apk --debug
flutter build ios --debug --no-codesign
flutter build macos --debug
flutter build windows --debug   # on Windows
flutter build linux --debug     # on Linux
flutter build web
```

Launch on iOS (simulator with the newest SDK), Android and at least one desktop. Check startup, login, adding an expense, and charts.

---

## Part 2: Rename `zerosum` → `halia`

### 2.0 Decisions (fill in before starting)

| Item | Current | Proposed | Notes |
|---|---|---|---|
| Dart package | `zerosum` | `halia` | |
| Root widget | `ZeroSumApp` (+ `_UnauthenticatedApp`, `_AuthenticatedApp`) | `HaliaApp` | |
| App titles | `'ZeroSum'`, `'ZeroSum Expense Tracker'` | `'Halia'` | `main.dart` |
| Android `namespace` / `applicationId` | `com.example.zerosum` | **keep** `com.example.zerosum` (decided 2026-11-22: not publishing) | Changing it would also need a new Firebase Android app registration for Auth. Since 3.5.2 the `applicationId` is `io.github.adrian_cytrix.halia`; the `namespace` stays |
| iOS/macOS bundle ID | `com.example.zerosum` (+ `.RunnerTests`) | **keep** | same reason |
| Linux `APPLICATION_ID` | `com.example.zerosum` | **keep** | same reason |
| Cocoon file name | n/a | `halia-<uid>.cocoon` | Part 3 |

### 2.1 Inventory

```bash
grep -rniI "zerosum\|zero_sum\|zero-sum\|ZeroSum" --exclude-dir={build,.dart_tool,.git,.idea} . | sort
find . -iname "*zerosum*" -not -path "./build/*" -not -path "./.dart_tool/*"
```

Hits found in the snapshot:

| Location | What |
|---|---|
| `pubspec.yaml` | `name: zerosum` |
| `test/widget_test.dart` | `package:zerosum/main.dart`, `ZeroSumApp` |
| `lib/main.dart` | `ZeroSumApp`, titles |
| `android/app/build.gradle.kts` | `namespace`, `applicationId` |
| `android/app/src/main/kotlin/com/example/zerosum/MainActivity.kt` | package path and `package` line |
| `android/app/src/main/AndroidManifest.xml` | `android:label` |
| `ios/Runner/Info.plist` | `CFBundleDisplayName` = Zerosum, `CFBundleName` = zerosum |
| `ios/Runner.xcodeproj/project.pbxproj` | `PRODUCT_BUNDLE_IDENTIFIER` (Runner + RunnerTests) |
| `macos/Runner/Configs/AppInfo.xcconfig` | `PRODUCT_NAME`, `PRODUCT_BUNDLE_IDENTIFIER` |
| `macos/Runner.xcodeproj/...` | scheme and pbxproj references |
| `windows/CMakeLists.txt`, `windows/runner/Runner.rc`, `windows/runner/main.cpp` | `project(zerosum)`, `BINARY_NAME`, window title, version-info strings |
| `linux/CMakeLists.txt`, `linux/runner/my_application.cc` | `BINARY_NAME`, `APPLICATION_ID`, window title |
| `web/index.html`, `web/manifest.json` | title, `name`, `short_name` |
| `README.md` | title |
| `firebase.json`, `firebase_options.dart`, `google-services.json`, `tool/migrate_to_user.dart` | Firebase project `zerosum-f2a3a`. **Leave these alone.** Auth keeps the config files; only the tool is deleted in Part 3 |

### 2.2 Steps

1. `pubspec.yaml`: `name: halia`, and a real `description`.
2. Imports: replace `package:zerosum/` with `package:halia/` in `lib/`, `test/`, `tool/` (only `test/widget_test.dart` uses package imports today; `lib/` uses relative imports).
3. Dart identifiers: `ZeroSumApp` → `HaliaApp`. Titles → `'Halia'`.
4. Android: keep `namespace`, `applicationId` and the `MainActivity.kt` package path (see 2.0). Change only `android:label="Halia"`.
5. iOS: `CFBundleDisplayName` = `Halia`, `CFBundleName` = `halia`. Bundle IDs stay.
6. macOS: `AppInfo.xcconfig` `PRODUCT_NAME = halia` (keep `PRODUCT_BUNDLE_IDENTIFIER`). Open the project in Xcode once so the scheme and the product reference follow.
7. Windows: `project(halia ...)`, `BINARY_NAME "halia"`, window title in `main.cpp`, `CompanyName`/`FileDescription`/`ProductName`/`OriginalFilename` in `Runner.rc`.
8. Linux: `BINARY_NAME "halia"` and the window title in `my_application.cc` (keep `APPLICATION_ID`).
9. Web: `<title>`, `apple-mobile-web-app-title`, `manifest.json` `name`/`short_name`/`description`.
10. `README.md`: replace the template README with a short Halia README pointing at `CLAUDE.md` and `docs/`.
11. Replace the stale counter test with a smoke test that pumps `HaliaApp` with fake repositories (see `bloc-verify-and-test`).
12. `dart run build_runner build --delete-conflicting-outputs`. The generated config doesn't contain the package name today, but it must be regenerated after any class rename.

### 2.3 Verify Part 2

```bash
grep -rniI "zerosum" --exclude-dir={build,.dart_tool,.git} .
```

Allowed leftovers are the kept IDs `com.example.zerosum` (Android namespace and package path, Apple bundle IDs, Linux `APPLICATION_ID`), the Firebase project id `zerosum-f2a3a` in Firebase config (it stays for Auth), and this doc. Then run the full verify block from 1.9 and check the app name on each platform's launcher or window title.

---

## Part 3: Firebase → Cocoon DB mapping

Schema conventions, `MoneyCodec`, and record/mapper code are in `db-and-domain.md`. This part maps what exists today.

### 3.1 Current Firestore layout

Everything is under `users/{uid}/…`. The `tool/migrate_to_user.dart` script moved the older top-level `expenses`, `budgets` and `stock_transactions` collections there.

| Firestore path | Fields today (type) | Repository today |
|---|---|---|
| `users/{uid}/accounts/{id}` | `id`, `name`, `type` (enum name), `balance` (double), `iconKey`, `colorHex` (int) | `FirebaseAccountRepository` (takes `userId` arg) |
| `users/{uid}/expenses/{id}` | `amount` (double), `categoryId`, `date` (Timestamp), `note`, `budgetId`, `accountId` | `FirebaseExpenseRepository` (reads `FirebaseAuth.currentUser`) |
| `users/{uid}/budgets/{id}` | `name`, `targetAmount` (double), `currentAmount` (double, kept in sync with `FieldValue.increment` from expense writes), `startDate`, `endDate` (Timestamp), `currency` (default `'USD'`) | `FirebaseBudgetRepository` |
| `users/{uid}/incomes/{id}` | `amount` (double), `categoryId`, `date` (Timestamp), `note`, `accountId` | `FirebaseIncomeRepository` |
| `users/{uid}/custom_categories/{id}` | `name`, `iconKey`, `colorHex` | `FirebaseCategoryRepository` (built-ins in `data/core/categories_data.dart`) |
| `users/{uid}/income_categories/{id}` | `name`, `iconKey`, `colorHex` | `FirebaseIncomeCategoryRepository` (built-ins in `data/core/income_categories_data.dart`) |
| `users/{uid}/stock_transactions/{id}` | `id`, `symbol`, `shares` (int), `price`, `averageCost`, `totalWithFees` (double), `type` (`buy`/`sell`), `date` (written as Timestamp, but `StockTransaction.fromMap` parses an ISO string, so both may exist), `accountId` | `FirebaseStockRepository` (also calls the DragonFi market API over `http`) |
| Firebase Auth | email/password users, `uid` | `FirebaseAuthRepository` |
| SharedPreferences | `default_currency` (default `'USD'`) | `LocalSettingsRepository` (stays local) |

### 3.2 Target Cocoon collections

**Decided (2026-11-22):** Firebase Auth stays for sign-in. Each user's data lives in their own on-device Cocoon file, `halia-<uid>.cocoon`. There is no cloud sync, and Firestore is removed after an import window. Details are in `db-and-domain.md`.

| Firestore path | Cocoon collection (`*Doc`) | Key changes |
|---|---|---|
| `users/{uid}/accounts` | `accounts` (`AccountDoc`) | `balance` → `balanceMinor` + `currency`; `createdAt`/`updatedAt` |
| `users/{uid}/expenses` | `expenses` (`ExpenseDoc`) | `amount` → `amountMinor` + `currency`; `date` → `occurredAt` (DateTime) + `occurredOn` (yyyymmdd) |
| `users/{uid}/budgets` | `budgets` (`BudgetDoc`) | `targetAmount` → `targetAmountMinor`; **`currentAmount` dropped** and replaced by a `sum(amountMinor)` aggregate over the budget's expenses |
| `users/{uid}/incomes` | `incomes` (`IncomeDoc`) | as expenses |
| `users/{uid}/custom_categories` | `expense_categories` (`ExpenseCategoryDoc`) | + `builtIn` |
| `users/{uid}/income_categories` | `income_categories` (`IncomeCategoryDoc`) | + `builtIn` |
| `users/{uid}/stock_transactions` | `stock_transactions` (`StockTransactionDoc`) | `priceMinor`/`averageCostMinor` at scale 4, `totalWithFeesMinor` at currency scale, `currency = 'PHP'`, `occurredAt` normalised from Timestamp or ISO string |
| `users/{uid}` path segment | the file name | no `ownerId` field: the file is the owner |
| SharedPreferences `default_currency` | per-user `db.prefs` | theme settings stay device-wide in SharedPreferences |

Firestore document ids are kept as Cocoon document ids.

### 3.3 Auth

Firebase Auth is unchanged for users: same email/password accounts and same uids. What changes in code:

1. `AuthRepository` (implemented by the existing `FirebaseAuthRepository`) becomes the **only** place that touches `FirebaseAuth`. Add `String? get currentUserId` and `Stream<UserProfile?> watchUser()` if they're missing.
2. Remove `FirebaseAuth` from every bloc and data repository. Today `AccountBloc` and the Firestore repositories read `currentUser!.uid`. Cocoon repositories don't need the uid at all, because the session's database already belongs to the user.
3. A `SessionCubit` listens to `watchUser()`. It opens the user's Cocoon session (`openSession(uid)`) and runs the one-time import before it reports "ready". On sign-out it closes the session. The go_router redirect waits for "ready".
4. `FirebaseModule` keeps `FirebaseAuth` and loses `FirebaseFirestore` once the import window closes.

### 3.4 Platform impact

- **Web is dropped.** Cocoon is native-only (it needs 64-bit `int` and SQLite), so the Cocoon build can't run on web. After the backend switch, remove `web/`, or keep it only if a separate web build is planned on another backend. Until then the Part 1 and 2 checks for `web/` still apply.
- **Desktop:** Firebase Auth's desktop support is limited. Check sign-in on macOS, Windows and Linux with the upgraded `firebase_auth`. If a desktop platform isn't supported, record that platform as mobile-only in this doc.
- SQLite is bundled by `package:sqlite3`'s build hook, so there's nothing to add per platform.

### 3.5 Order of work

1. **Money first, still on Firestore:** introduce `Money`/`MoneyCodec`, change the models to `Money`, and have the Firestore mappers read legacy doubles via `MoneyCodec.fromLegacyMajor`. Ship. This is the riskiest behavioural change and is easiest to verify against the existing data.
2. **Atomic balance operations:** move balance updates out of the screens (`add_expense_screen.dart`, `add_income_screen.dart`, `edit_*_screen.dart`, `transfer_screen.dart` and `StocksBloc` all compute balances with `double` and send separate `UpdateAccount` events) into repository methods. On Firestore these use batches or transactions for now.
3. **Auth cleanup:** apply 3.3 steps 1, 2 and 4 (`FirebaseAuth` only inside `AuthRepository`).
4. **Cocoon:** add `*Doc` models, `cocoon.lock`, `build.yaml`, `UserDatabase`, the session scope, and the Cocoon repositories under an injectable `cocoon` environment, with tests.
5. **Import:** the in-app per-user Firestore → Cocoon import (see `db-and-domain.md`, "Data copy"), behind the `imported_from_firestore` prefs flag. Then switch the default environment to `cocoon`.
6. **Remove Firestore** after the import window: `cloud_firestore`, the Firestore repositories, Firestore from `FirebaseModule`, and `tool/migrate_to_user.dart`. **Keep** `firebase_core`, `firebase_auth`, `firebase_options.dart`, `google-services.json`, `firebase.json` and the `google-services` Gradle plugin. Set the Firestore rules to read-only before removal.

Switching the default to `cocoon` (step 5) and removing Firestore (step 6) both need Adrian's explicit go-ahead.
