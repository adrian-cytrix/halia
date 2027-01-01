# Halia

**English** | [Taglish](README.tl.md)

Halia is a local-first personal finance app for desktop and mobile built with Flutter. Track your spending, bank accounts, loans, assets, ipon challenges, PSE stocks, and crypto—all stored privately on your device with no account or cloud required.

[![Donate with PayPal](https://img.shields.io/badge/Donate-PayPal-00457C?logo=paypal&logoColor=white)](https://www.paypal.com/paypalme/dreitoledana)

![Analytics, spending](docs/screenshots/desktop-analytics-spending.png)

## Download

Get the latest version from the [Releases page](https://github.com/adrian-cytrix/halia/releases/latest):

* **Windows:** Download `Halia-…-setup.exe` (or the portable `.zip`). If SmartScreen appears, click **More info → Run anyway**. Optionally download `halia-mcp-…-windows-x64.exe` to query your data from AI apps while Halia is closed.
* **Android 12+:** Download and install `Halia-…-android.apk`. Update by installing over the existing app (do not uninstall, or your data will be wiped).
* **Moving devices:** There is no cloud sync. Use **Settings > Back up my data** and **Restore a backup** to transfer records (note: backups are unencrypted and exclude API keys).

## Key Features

* **Money Tracking & Budgets:** Manage expenses, income, transfers, and category budgets across banks, e-wallets, and cash accounts.
* **Bank Reconciliation:** Check account ledgers against CSV, PDF (including locked files), photo, or pasted statements—processed locally on your device or optionally via AI.
* **Receipts & Payslips:** Attach files or use offline, on-device OCR to auto-fill amounts, dates, and merchants. Optionally use an AI key to categorize harder receipts.
* **Ipon Challenge:** Set up custom daily, weekly, bi-weekly, or monthly savings challenges, optionally linked directly to your Wallet accounts.
* **Loans & Assets:** Track loan repayments and direct lender bill payments, plus personal assets with straight-line depreciation.
* **PSE Stocks & Crypto:**
  * Track PSE buys, sells, average cost, gains, and dividends using live market prices.
  * View sector/PSEi heatmaps and top 100 Bitget USDT crypto pairs with live updates.
  * **Advanced Charting (Windows):** Powered by TradingView Lightweight Charts with multi-timeframe support, TPO profiles, Volume Footprint, CVD, 20+ indicators (including Squeeze Pro, RAVI, and Ichimoku Impulse), drawing/measure tools, undo/redo, and chart snapshots.
* **Analytics & Customization:** Interactive spending and cash-flow dashboards, privacy masking (`₱*****`), 8 light/dark themes, and adaptive desktop/tablet/mobile layouts.

## Privacy & Ask AI

All records stay in a local SQLite database (`halia.cocoon`) alongside a `halia-attachments` folder. Internet access is only used for fetching PSE/crypto prices unless you explicitly opt into AI features.

You can query your finances using **read-only tools** in three ways:
1. **In-app:** Add your own Claude, ChatGPT, or Gemini API key (**Ask AI**).
2. **While open:** Enable **Settings > Connect AI apps** to expose a local, token-protected MCP server (`http://127.0.0.1:47811/mcp`) for Claude Desktop, ChatGPT, Codex, or Gemini CLI.
3. **While closed:** Run [`tools/halia-mcp`](tools/halia-mcp) (or the Windows release executable).

## Tech Stack

* **Framework:** Flutter (Android, iOS, macOS, Windows, Linux)
* **Database:** [Cocoon](https://pub.dev/packages/cocoon) (SQLite) with `Decimal` / integer minor units for money
* **State & UI:** BLoC, `flutter_hooks`, `go_router`, `get_it`, `minimal_ui`, `fl_chart`, and TradingView Lightweight Charts (WebView2 on Windows)
* **OCR:** [flutter_ocr_native](https://pub.dev/packages/flutter_ocr_native) (Windows OCR, ML Kit, Apple Vision, Tesseract on Linux)

## Getting Started

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter test
flutter run -d windows   # or macos, linux, android, ios
```

*(Linux builds require Tesseract: `sudo apt install libtesseract-dev libleptonica-dev tesseract-ocr-eng`. After modifying a Cocoon `*Doc` model, run `dart run cocoon_generator:migrate` and commit `cocoon.lock`.)*

See [`CLAUDE.md`](CLAUDE.md) and the `docs/` directory for architecture notes, and [`tools/halia-mcp/README.md`](tools/halia-mcp/README.md) for MCP setup.

## License & Support

Released under the [MIT License](LICENSE). Stock and crypto charts on Windows use [TradingView Lightweight Charts™](https://www.tradingview.com/lightweight-charts/) (Apache 2.0).

If you find Halia helpful, consider supporting development via [PayPal](https://www.paypal.com/paypalme/dreitoledana).
