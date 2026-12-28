# CLAUDE.md: Halia (formerly zerosum)

Halia is a personal finance Flutter app (expenses, incomes, budgets, accounts, PSE stock portfolio) that is moving through four migrations at once:

1. **Flutter SDK upgrade** to the latest stable (3.50 as of November 2026, and at least 3.47 because `minimal_ui` requires it). This includes the standalone `material_ui` / `cupertino_ui` packages.
2. **Rename** `zerosum` → `halia` (package, classes, display and binary names). The app IDs stay `com.example.zerosum` (not publishing).
3. **Backend** Firestore → **Cocoon DB** (`package:cocoon`), a local on-device document database. **Firebase is removed entirely** (decided 2026-11-22): no sign-in, no cloud data import, one database file `halia.cocoon` on the device. There is no cloud sync and no web build.
4. **UI and architecture**: `minimal_ui` replaces the hand-rolled neo-brutalist theme, `go_router` replaces `Navigator.push`, and money moves from `double` to `int` minor units ↔ `Decimal`.

Read the doc for the area you touch before changing anything:

| Area | Doc | Skill |
|---|---|---|
| SDK upgrade, rename, platform builds, Firestore → Cocoon mapping (historical) | `docs/migration-zerosum-to-halia.md` | `flutter-upgrade-and-rename` |
| Cocoon `*Doc` models, indexes, transactions, repositories, money | `docs/db-and-domain.md` | `cocoon-db-schema` |
| Screens, theming, hooks, routing | `docs/minimal-ui-guide.md` | `minimal-ui-screen` |
| Any bloc change | this file + `docs/db-and-domain.md` | `bloc-verify-and-test` |

## Current state of the repo (after Phases 1–3, November 2026)

- Done: Flutter 3.50.1 / Dart 3.14 (`sdk: ^3.14.0`, `flutter: ">=3.47.0"`), standalone `material_ui`, Android/iOS/macOS build files updated; rename to `halia` (IDs kept); money as `Money`/`Decimal`; Cocoon is the only data store, one file on the device; Firebase (Auth, Firestore, config files, the `tool/` script) is gone.
- No Firestore data is imported: the owner chose to start fresh. Where the docs below mention sign-in, uids, `AuthRepository` or the legacy import, that part no longer applies.
- UI: every screen uses `minimal_ui` with Lucide icons and minimal_ui charts, and navigates with `go_router` by `Routes` name (`lib/presentation/router/`). Five tabs in a `StatefulShellRoute` (`MainShell`), forms and details as top-level routes. The expense, income, trade and cash dividend forms use `sheet(...)` routes (`SideSheetPage`, `lib/presentation/widgets/side_sheet.dart`): a right-side sheet from 640 px wide, a full page on phones; their `MinimalAppBar` takes `leading: sideSheetLeading(context)` for the close `x`. Theme preset (standard, graphite, ember) and light/dark/system mode are settings. Screen tests use the mock-bloc harness in `test/presentation/screens/harness.dart`. Form state lives in hooks inside the form widgets (`lib/presentation/widgets/*_form.dart`), not in per-form blocs.
- **Backup and restore** (Settings > Data): `BackupCubit` → `CocoonBackupRepository` zips a `db.backupTo` copy and `halia-attachments/` into one `.halia` file (`BackupArchive`), saved and opened through `BackupDialogs`. Opening one only unpacks and checks it in `halia-restore/`; after the user confirms, `SessionCubit.restoreBackup` closes the session and `UserDatabase.swapInBackup` moves it into place. The old data stays as `*.before-restore` until the new data opens; `halia-restore.pending` marks a restore under way, and `UserDatabase.undoUnfinishedRestore` (every start) puts the old data back if it is still there. Anything new that is stored outside `halia.cocoon` must be added to the backup.
- Settings also has "Delete my data on this device" (with confirmation).
- Layering is **layer-first**: `lib/domain/{models,repositories,money,stocks}`, `lib/data/{cocoon,mappers,core,repositories,legacy}`, `lib/presentation/{bloc,screens,core,format}`. Keep that layout.
- DI: `injectable` codegen into `lib/injection.config.dart`, locator `getIt` in `lib/injection.dart`. `openSession`/`closeSession` push and pop the `'session'` scope; `AppModule` provides `http.Client` and `Clock`.
- Totals across accounts (wallet, dashboard, history, analytics) cover the **default currency** only; a budget's spent counts only expenses in the budget's currency. Stock trades are PHP.
- Deleting an expense or income now refunds the account (the old app did not).
- Attachments (receipts, payslips): `AttachmentDoc` records in Cocoon, the files themselves in `halia-attachments/` beside `halia.cocoon` (Cocoon's advice for large binaries). `AttachmentBloc` applies a form's file changes on save, deletes an owner's files when the record is deleted, and tidies stray files at start-up. "Delete my data" removes the folder too.
- **Read a receipt** (OCR): on the expense and income forms, `ReceiptScanCubit` runs on-device OCR through `ReceiptTextReader` (`OcrReceiptTextReader`, `flutter_ocr_native`: Windows.Media.Ocr, ML Kit on Android, Vision on Apple, Tesseract on Linux, so `flutter build linux` needs `libtesseract-dev libleptonica-dev`) and `ReceiptParser` (pure, `lib/domain/receipts/`) picks out the total (net pay on payslips), date and merchant. The form fills the fields; the user checks and saves. Nothing leaves the device. When a key is saved under Ask AI, "Read with Claude/ChatGPT/Gemini" sends the file to that service instead (`AiReceiptReader` → `HttpAiReceiptReader`, one vision request reusing `sendProviderRequest`), and `ReceiptParser.parseAiAnswer` also takes a category from the user's list.
- **Ask AI** (`/assistant`): an in-app chat with Claude, OpenAI or Gemini using the user's own API key (bring-your-own-key, stored with `flutter_secure_storage`, never in `halia.cocoon`). `lib/domain/assistant/finance_tools.dart` is the Dart port of the MCP tools (minus `query_sql` and `get_attachment`) over a `FinanceSnapshot` read through the repositories; `AssistantAgent` runs the tool loop; `lib/data/assistant/*_format.dart` are the three wire formats over `http`. Read-only like the MCP server; chats live in memory only. Keep the tool list in step with `tools/halia-mcp` when either changes.
- **Connect AI apps** (`/settings/ai-apps`): when switched on, `LocalMcpServer` (`lib/data/assistant/`) serves `McpProtocol` (`lib/domain/assistant/mcp_protocol.dart`, both the `initialize` era and stateless 2026-07-28) over HTTP on 127.0.0.1:47811 while the app is open, with a bearer token from secure storage and an Origin check. Same `FinanceTools`, read-only. `McpServerCubit` starts it at launch when enabled.
- **Holdings prices**: `StocksBloc` takes today's prices from `StockRepository.getMarketBoard` (one request for all holdings). The daily bars can lack today's while the market is open, so `getLastClose` is only the fallback. `PriceRefreshOnReturn` refreshes them when the app comes back into view.
- **Market heatmap** (Invest > Heatmap): `MarketHeatmapCubit` loads a `MarketBoard` (every listed stock, one request, nothing stored) through `StockRepository.getMarketBoard` → `PhilstocksClient`. `MarketBreadth` counts advances and declines among stocks that traded; `MarketHeatmap` lays tiles out with `squarify` (`lib/presentation/widgets/treemap.dart`). `turnover` becomes a `double` only for tile areas.
- **Crypto** (Invest > Crypto): `CryptoMarketCubit` lists Bitget's USDT spot pairs (without its thousands of tokenized stocks, `symbolType: stock`) through `CryptoRepository` → `BitgetClient` (public API, no key, nothing stored). The tab's Heatmap view (`CryptoHeatmapView`) draws the same board with no extra request, using the PSE map's `HeatmapTile`; it leaves out stablecoins by a fixed list in `CryptoQuote`, because Bitget doesn't mark them. A coin opens `StockChartScreen` at `Routes.cryptoChart` with `ChartMarket.crypto` (`lib/domain/stocks/chart_market.dart`), which holds what differs from PSE charts: weekend bars, TPO tick size, price decimals and which `BarSize`s there are. Bars under a day are fetched on their own (`StockChartCubit.selectSize`), dated in UTC, and shown at one fixed local offset (`ChartPayload.time`); a size Bitget lacks (2 minutes, 2 and 8 hours) is folded from its `BarSize.source`, which is also what the cubit's `intraday` and `ticks` are keyed by; 1-second bars are made from recent trades, and new ones are added to the chart in `tick` between redraws; `BarSize.line` is 1-minute closes drawn as a line. The picker's favourites are `ChartIntervalsCubit` (a preference, no schema change). A week or month TPO there is built from those candles, a letter each (half hours when they are shorter), where they cover it from its start (`MarketProfile.latest`); every other TPO is built from daily bars. While a coin's chart is open, `BitgetStream` (public WebSocket; pings, reconnects, refetches the latest candles on every connect) feeds `StockChartCubit`: each push only moves the last candle (`ticks` → `haliaChart.tick`), and every 30 seconds, or on a new candle, it settles into the bars and the studies are redone. Everything the chart is built from is memoized in `StockChartScreen`, so a push must not change those keys (a getter that makes a new list does). PSE charts have no stream. USDT is not a `Currency`: show those prices with `MoneyFormatter.plainPrice`, and never add them to money totals.
- **Footprint and cumulative delta** (`IndicatorKind.usesLower`, `lib/domain/stocks/order_flow.dart`): estimated from candles shorter than the chart's, since neither feed's candles say who started a trade. They show only on a coin's 1-hour chart and a stock's weekly one (`flowSizeOf`, the owner's choice). `lowerSizeFor` gives the shorter candles (5-minute or the user's pick for coins, daily for stocks); the screen tells `StockChartCubit.selectLower`, which fetches and streams them beside the chart's own, and hands them to `ChartPayload`/`ChartReadout` as `lower`. The page's `FootprintPrimitive` only draws.
- **Bank ledger and reconciliation** (Wallet > a bank account): `LedgerBloc` (one per page) builds an `AccountLedger` from every record that moves the account (`lib/domain/ledger/`), with a running balance counted back from the current one; the "starting balance" is what no record explains. `ReconcileSheet` sets it against bank statements: `reconciliations` holds each statement (one open per account), `cleared_entries` the ticks, apart from the records because a transfer is ticked once on each account. Finishing with a difference is one `finish` transaction that adjusts the balance and shows as an `adjustment` entry; only the latest can be reopened. `statementMonths` lists the account's months (done, in progress, not done) up to the last statement that should be out, following the day the last one ended; Reconcile starts at the oldest one left. `StatementImportCubit` reads a statement on the device: CSV and text through the pure `StatementParser` (direction from signs, the running balance, then words), PDFs through PDFium (`pdfrx_engine`, opens locked files with their password, which is never stored), photos through the receipt OCR; or with the user's AI key. `StatementMatch` pairs lines with records of the same amount within five days. Read lines are not stored. A new kind of record that moves a balance must be added to `AccountLedger.build`.
- **Ipon challenge** (Wallet > Ipon challenge): `SavingsChallenge` (`lib/domain/models/`) works out each box's day and amount from the frequency, dates, method, smallest amount, step and seed; only ticks are stored. A box has a day (`dayOf`/`slotOn`; not every day has a box), except with `SavingsMethod.pick`, where it is an amount. On a connected challenge a tick is an ordinary transfer with id `ipon-<tick id>` (`recordTransfer`/`undoTransfer` in `lib/data/repositories/transfer_moves.dart`), so ledgers and History need nothing extra, and deleting that transfer clears the box. Any other transfer into the challenge's account ticks the boxes it covers (`coveredBy`, called by `CocoonAccountRepository.transfer`) and is kept as `transferId` on those ticks: deleting it clears them, clearing a box leaves it alone. Never change `_shuffled`: it would move the amounts of a drawn challenge under way.
- **Android** (3.5.0): `minSdk` 31, one ARM APK on GitHub Releases. The Release workflow signs it with the owner's key from repository secrets (`HALIA_KEYSTORE_BASE64`, `HALIA_KEYSTORE_PASSWORD`); never change or commit that key, and never publish a debug-signed APK, because phones couldn't update without losing their data. `versionCode` is the `+N` in `pubspec.yaml` and must go up every release. `allowBackup` is off. Stock charts use the fl_chart fallback there, and Connect AI apps is hidden. `android-check.yml` starts the app on API 31 and 36.
- `tools/halia-mcp/` is a read-only MCP server (Node.js, `node:sqlite`) for Claude, Codex and Gemini. It decodes `halia.cocoon` itself using `src/schema.generated.js`, generated from `cocoon.lock`: after any `*Doc` change run `npm run gen-schema` there (its test fails otherwise). It never writes to the database; keep it that way unless the owner asks.
- Tests: `test/domain/money/`, Cocoon repository tests on a temp file (`test/data/`), bloc tests (`test/presentation/bloc/`), and an app smoke test (`test/widget_test.dart`).

## Stack and boundaries

| Concern | Use | Never |
|---|---|---|
| Business state, async, data | `flutter_bloc` (`Bloc` for streams and multi-step flows, `Cubit` for simple toggles like settings) | `setState`/`useState` holding domain data |
| Ephemeral widget state | `flutter_hooks`: `useTextEditingController`, `useFocusNode`, `useScrollController`, `useAnimationController`, `useState` for purely visual toggles, `useMemoized` for cheap derived values | Hooks that fetch data, or `useEffect` that adds bloc events on every build |
| Navigation | `go_router`, one `GoRouter` in `lib/presentation/router/app_router.dart`, navigate by route **name** | `Navigator.push(MaterialPageRoute(...))` in new code; passing entities through `extra` |
| DI | `get_it` + `injectable`. Annotate (`@injectable`, `@LazySingleton(as: X)`, `@module`) and run `build_runner` | Calling `getIt<…>()` inside widgets except in `BlocProvider(create:)` and the router; calling it inside blocs |
| UI | `minimal_ui` components and tokens (`context.minimalTheme`, `MinimalSpacing`, `MinimalInsets`) | `Color(0x…)`, `Colors.*`, raw `TextStyle`, magic paddings, `NeoContainer` in new code |
| Money | `Money` / `MoneyCodec` (`lib/domain/money/`) with `Decimal` | `double` or `num` for any amount, price, balance or total |
| Backend | Repository interfaces in `lib/domain/repositories/`; Cocoon implementations in `lib/data/repositories/` in the get_it `'session'` scope | Any Firebase package; `package:cocoon` or `*Doc` types outside `lib/data/`; opening a Cocoon file anywhere but `UserDatabase` |

Blocs depend only on repository interfaces.

**Session lifecycle:** at start-up `SessionCubit.start()` opens the Cocoon file and pushes the get_it `'session'` scope (Cocoon instance, Cocoon repositories, data blocs). Popping the scope closes the file. The UI (and later the router) waits for the session to be ready. Only "Delete my data on this device" deletes the file.

**Balances are atomic:** any write that changes an account balance (expense, income, transfer, stock trade) is one repository method using `db.runTransaction`, and every access inside the body goes through `tx`. Screens and blocs never compute a new balance and send `UpdateAccount`. Budget *spent* and loan *paid/borrowed* are `sum(amountMinor)` aggregates, not stored fields.

## Money rules (summary; full rules in `docs/db-and-domain.md`)

1. Stored as `int` in fields named `*Minor` (`amountMinor`, `balanceMinor`, `targetAmountMinor`) with a `currency` ISO 4217 code.
2. Converted **only** in `MoneyCodec` (`int` ↔ `Decimal`), and called only from mappers in `lib/data/`.
3. Domain and UI use `Money` (a `Decimal` plus a `Currency`). Parse user input from `String` with `Money.parse`. Never go through `double.parse`.
4. Rounding is explicit (`MoneyRounding.halfEven` by default for computed values) and happens before encoding. Encoding an unrounded value throws.
5. `double` is allowed only for display-only ratios from external APIs (for example `MarketMover.changePercent`) and chart geometry. Never sum them into money.

## Commands

```bash
flutter --version                       # expect latest stable, ≥ 3.47
flutter pub get
dart run cocoon_generator:migrate       # after changing a Cocoon *Doc model (developer machine only, never CI)
dart run build_runner build --delete-conflicting-outputs   # Cocoon adapters + injectable config
dart fix --dry-run                      # review before applying
dart fix --apply
dart format .
dart analyze --fatal-infos
flutter test
```

Done means `dart format --output=none --set-exit-if-changed .`, `dart analyze --fatal-infos`, and `flutter test` all pass, `injection.config.dart` is regenerated (not hand-edited), and `cocoon.lock` is committed alongside any `*Doc` change. `*.cocoon.dart` and `cocoon_schema.g.dart` are build outputs and are not committed.

Platform smoke builds after SDK or platform changes: `flutter build apk --debug`, `flutter build ios --debug --no-codesign`, `flutter build macos --debug`, `flutter build windows --debug`, `flutter build linux --debug`. Run `flutter build web` only until Cocoon lands, because Cocoon is native-only.

Progress checks:

```bash
grep -rniI "zerosum" --exclude-dir={build,.dart_tool,.git} .                  # rename progress
grep -rniE "firebase|firestore" lib test android ios macos pubspec.yaml      # must stay empty
grep -rnE "double +(amount|balance|price|averageCost|total|target|current)" lib   # money progress
grep -rn "package:flutter/material.dart\|package:flutter/cupertino.dart" lib test # standalone UI progress
grep -rn "Navigator\.\|MaterialPageRoute" lib/presentation                   # go_router progress
```

## Working rules

- **One migration per PR.** SDK upgrade, rename, money, backend and UI are separate changes. A rename PR never changes behaviour.
- Keep Android `applicationId`/`namespace`, iOS/macOS `PRODUCT_BUNDLE_IDENTIFIER` and Linux `APPLICATION_ID` as `com.example.zerosum` (decided: not publishing).
- Don't add Firebase or any cloud backend back without the owner's go-ahead.
- Every bloc ships with `bloc_test` tests (success, failure, empty, loading). Empty `catch (e) {}` blocks are bugs: surface a failure state instead.
- Generated files (`injection.config.dart`, l10n output) are never edited by hand.

## Secrets

- Never commit credentials. The old zerosum `tool/migrate_to_user.dart` held a real password (now deleted with the script); treat it as compromised. The old zerosum git history still contains it, so don't push that history anywhere.
- Cocoon files hold the user's financial data unencrypted on the device. Don't log document contents. Backups (`db.backupTo`) go only where the user chooses.
