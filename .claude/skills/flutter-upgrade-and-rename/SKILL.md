---
name: flutter-upgrade-and-rename
description: Upgrade Halia to the latest stable Flutter SDK (standalone material_ui/cupertino_ui, UIScene, Swift Package Manager, Android Gradle/Kotlin, desktop Impeller) and rename zerosum to halia. Use for SDK or dependency upgrades, platform build changes, or anything containing "zerosum".
---

> **Update 2026-11-22:** Firebase has been removed entirely (Auth, Firestore, config, import). Halia has no sign-in and one on-device database, `halia.cocoon`. Sections below about sign-in, uids, `AuthRepository`, `FirebaseAuth` or the Firestore import are historical; see `CLAUDE.md` for the current state.

# Flutter upgrade and zerosum → halia rename

Reference: `docs/migration-zerosum-to-halia.md` (Parts 1 and 2). This skill is the procedure. Do the **upgrade** and the **rename** as two separate change sets, upgrade first.

## Guardrails

- Change only what each step names. No backend, money or UI-redesign changes here.
- Android's `applicationId` is `io.github.adrian_cytrix.halia` (since 3.5.2); don't change it. **Keep** `namespace`, `PRODUCT_BUNDLE_IDENTIFIER` and Linux `APPLICATION_ID` as `com.example.zerosum` (decided: not publishing; Firebase Auth's app registrations depend on them).
- Don't touch Firebase files (`firebase_options.dart`, `google-services.json`, `firebase.json`). Auth keeps them. `tool/migrate_to_user.dart` is removed later, in the backend migration.
- Use `git mv` for renamed files and directories.
- If a step's official guide (UIScene, built-in Kotlin, standalone UI) disagrees with the doc, follow the guide and update the doc in the same change.

## A. Upgrade

1. **Baseline:** run `flutter --version` and `dart analyze` and save the output, then `flutter test`. Record existing failures so you don't blame the upgrade for them. The stock counter test in `test/widget_test.dart` is known broken; note it and move on.
2. **SDK:** run `flutter channel stable && flutter upgrade`. Set `environment: sdk:` to the bundled Dart version (≥ 3.13) and add `flutter: ">=3.47.0"`.
3. **Packages:** `flutter pub outdated`, then `flutter pub upgrade --major-versions`. Add `material_ui`, `cupertino_ui` (if Cupertino is used), `decimal`, `go_router`, `minimal_ui`. Add `bloc_test` and `mocktail` as dev deps. List every major bump with a one-line changelog note in the report.
4. **Standalone UI:**
   ```bash
   dart fix --apply --code=migrate_design_widgets
   dart fix --apply
   ```
   Then check that `grep -rn "package:flutter/material.dart\|package:flutter/cupertino.dart" lib test` is empty. Switch localizations to `GlobalMaterialLocalizations.delegates` from `material_ui`. If `syncfusion_flutter_charts` or `tabler_icons_next` breaks on in-SDK types, add `MaterialUiCompatibilityBridge` in `MaterialApp.builder`. If types still mismatch, report it. Replacing those packages is UI work, not this skill.
5. **Breaking-change sweep:** `dart fix --dry-run`, then grep for `describeEnum`, `onReorder`, `cacheExtent`, `extends IconData`, `DropdownButtonFormField`, and `ListTile` inside coloured containers. Fix each one or list it.
6. **iOS:**
   - Raise `IPHONEOS_DEPLOYMENT_TARGET` to `15.0` in all configurations.
   - UIScene is already adopted. Verify that `AppDelegate.swift` registers plugins only in `didInitializeImplicitFlutterEngine`, that `SceneDelegate.swift` and `UIApplicationSceneManifest` exist, and that there are no `keyWindow`/`UIScreen.main`/`delegate?.window` reads.
   - Run `flutter config --enable-swift-package-manager`, build, and commit the Xcode project changes Flutter makes.
7. **macOS:** set `MACOSX_DEPLOYMENT_TARGET` to `12.0` and build with Impeller (the default). Don't commit an `FLTEnableImpeller=false` opt-out.
8. **Android:**
   - AGP → 9.1.0, KGP → 2.4.0 (or what the installed SDK's release notes list), Gradle wrapper → 9.3.1, Java 17.
   - Apply the official built-in Kotlin migration to `app/build.gradle.kts` (replaces `kotlin-android` and `kotlinOptions`).
   - Keep the `flutter.*SdkVersion` values.
   - Leave the `google-services` plugin in place for now.
9. **Windows/Linux:** build with Impeller (the default). Note any device or VM where it fails to start.
10. **Verify** (all must pass, or every failure must be explained):
    ```bash
    dart format --output=none --set-exit-if-changed .
    dart analyze --fatal-infos
    flutter test
    flutter build apk --debug
    flutter build ios --debug --no-codesign     # macOS host
    flutter build macos --debug                 # macOS host
    flutter build windows --debug               # Windows host
    flutter build linux --debug                 # Linux host
    flutter build web
    ```
    Skip builds the current host can't run, and say which ones were skipped.

## B. Rename

1. **Inventory:**
   ```bash
   grep -rniI "zerosum\|zero_sum\|zero-sum\|ZeroSum" --exclude-dir={build,.dart_tool,.git,.idea} . | sort
   find . -iname "*zerosum*" -not -path "./build/*" -not -path "./.dart_tool/*"
   ```
   Compare against the table in migration doc section 2.1 and add anything new to it.
2. **Dart:** set `name: halia` in `pubspec.yaml`, change `package:zerosum/` to `package:halia/`, rename `ZeroSumApp` to `HaliaApp`, and change the app titles to `'Halia'`.
3. **Android:** set only `android:label="Halia"`. `namespace`, `applicationId` and the `MainActivity.kt` package path stay.
4. **iOS/macOS:** `CFBundleDisplayName` = `Halia`, `CFBundleName` = `halia`, `AppInfo.xcconfig` `PRODUCT_NAME = halia`. Bundle IDs stay.
5. **Windows/Linux/Web:** `project()`/`BINARY_NAME` in CMake (keep Linux `APPLICATION_ID`), window titles in `main.cpp`/`my_application.cc`, `Runner.rc` version strings, `web/index.html`, `web/manifest.json` (web is dropped later with Cocoon, but rename it while it exists).
6. **README** title and description.
7. **Regenerate:** `flutter pub get && dart run build_runner build --delete-conflicting-outputs`.
8. **Verify:** run the block from A.10, plus `grep -rniI zerosum --exclude-dir={build,.dart_tool,.git} .`. The only remaining hits may be the kept `com.example.zerosum` IDs (and the `MainActivity.kt` path), the Firebase project id `zerosum-f2a3a`, and docs.

## Report

- SDK before and after, and package major bumps.
- Each checklist step: done / not needed / blocked (why).
- Verify results with the exact commands, and which builds were skipped.
- Remaining `zerosum` hits with reasons.
- Decisions the user still needs to make (release signing, replacing Syncfusion/Tabler).
