# Halia

[English](README.md) | **Taglish**

Ang Halia ay isang personal finance app para sa desktop at mobile, gawa sa Flutter. I-track ang gastos, bank accounts, utang, assets, ipon challenge, PSE stocks at crypto mo sa iisang app. Naka-save lang lahat sa device mo. No account, no cloud.

[![Donate with PayPal](https://img.shields.io/badge/Donate-PayPal-00457C?logo=paypal&logoColor=white)](https://www.paypal.com/paypalme/dreitoledana)

![Analytics, spending](docs/screenshots/desktop-analytics-spending.png)

## Download

I-download ang latest version sa [Releases page](https://github.com/adrian-cytrix/halia/releases/latest):

* **Windows:** I-download ang `Halia-…-setup.exe` (o ang portable `.zip`). Kapag may lumabas na SmartScreen warning, i-click ang **More info → Run anyway**. Optional: i-download din ang `halia-mcp-…-windows-x64.exe` kung gusto mong magtanong sa AI apps tungkol sa pera mo kahit naka-close ang Halia.
* **Android 12 and up:** I-download at i-install ang `Halia-…-android.apk`. Kapag may update, i-install lang ang bagong version over the old one. Huwag i-uninstall ang luma, kasi mabubura ang data mo.
* **Lilipat ng device?** Walang cloud sync, pero pwede mong gamitin ang **Settings > Back up my data**, tapos **Restore a backup** sa bagong device. Papalitan nito ang lahat ng data sa Halia doon. Hindi encrypted ang backup file kaya itago mong mabuti. Hindi kasama ang API keys.

## Key Features

* **Money tracking at budgets:** I-record ang expenses, income at transfers mo sa bank, e-wallet at cash. Pwede ring mag-set ng budget per category.
* **Bank reconciliation:** I-check kung match ang records mo sa bank statement. Pwede ang CSV, PDF (kahit may password), photo o copy-paste na text. Sa device mo lang ito binabasa, o pwede ring gumamit ng AI kung gusto mo.
* **Receipts at payslips:** Mag-attach ng file, o i-scan ang resibo para automatic na ma-fill up ang amount, date at store. Works offline! Kung may AI key ka, pwede ring AI ang magbasa ng mahirap basahing resibo at pumili ng category.
* **Ipon Challenge:** Gumawa ng sarili mong ipon challenge: daily, weekly, every 2 weeks, twice a month o monthly. Pwede mo itong i-connect sa Wallet accounts mo.
* **Loans at assets:** I-track ang utang at mga bayad mo, pati ang bills na lender ang direktang nagbayad. Pwede ring ilista ang gamit mo, like laptop o phone, para makita kung magkano na lang ang value nito (straight-line depreciation).
* **PSE stocks at crypto:**
  * I-track ang buy, sell, average cost, gains at dividends ng PSE stocks mo, gamit ang live market prices.
  * May heatmap ng PSE per sector o PSEi, at top 100 USDT pairs sa Bitget na may live updates.
  * **Advanced charts (Windows):** Powered by TradingView Lightweight Charts. May multiple timeframes, TPO profiles, Volume Footprint, CVD, 20+ indicators (kasama ang Squeeze Pro, RAVI at Ichimoku Impulse), drawing at measure tools, undo/redo at chart snapshots.
* **Analytics at customization:** Makikita mo kung saan napupunta ang pera mo. Pwede mong i-hide ang amounts (`₱*****`), pumili sa 8 themes (light at dark), at gamitin ito sa desktop, tablet o phone.

## Privacy at Ask AI

Naka-save lang ang lahat ng records mo sa device mo, sa isang local SQLite database (`halia.cocoon`) at sa `halia-attachments` folder. Gagamit lang ang app ng internet para kunin ang PSE at crypto prices, unless ikaw mismo ang gumamit ng AI features.

May 3 ways para magtanong sa AI tungkol sa pera mo. **Read-only** lahat, kaya makakabasa lang ang AI at hindi nito mababago ang records mo:
1. **Sa loob ng app:** Ilagay ang sarili mong Claude, ChatGPT o Gemini API key (**Ask AI**).
2. **Habang naka-open ang Halia sa computer:** I-on ang **Settings > Connect AI apps**. Magbubukas ito ng local MCP server na may token (`http://127.0.0.1:47811/mcp`) para sa Claude Desktop, ChatGPT, Codex o Gemini CLI.
3. **Habang naka-close ang Halia:** I-run ang [`tools/halia-mcp`](tools/halia-mcp) (o ang Windows executable sa release).

## Tech Stack

* **Framework:** Flutter (Android, iOS, macOS, Windows, Linux)
* **Database:** [Cocoon](https://pub.dev/packages/cocoon) (SQLite), with `Decimal` at integer minor units para sa pera
* **State at UI:** BLoC, `flutter_hooks`, `go_router`, `get_it`, `minimal_ui`, `fl_chart` at TradingView Lightweight Charts (WebView2 sa Windows)
* **OCR:** [flutter_ocr_native](https://pub.dev/packages/flutter_ocr_native) (Windows OCR, ML Kit, Apple Vision, Tesseract sa Linux)

## Getting Started

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter test
flutter run -d windows   # o macos, linux, android, ios
```

*(Kung Linux ang gamit mo, kailangan ng Tesseract: `sudo apt install libtesseract-dev libleptonica-dev tesseract-ocr-eng`. Kapag may binago kang Cocoon `*Doc` model, i-run ang `dart run cocoon_generator:migrate` at i-commit ang `cocoon.lock`.)*

Para sa architecture notes, tingnan ang [`CLAUDE.md`](CLAUDE.md) at ang `docs/` folder. Para sa MCP setup, nandito ang [`tools/halia-mcp/README.md`](tools/halia-mcp/README.md). English ang mga ito.

## License at Support

Released under the [MIT License](LICENSE). Ang stock at crypto charts sa Windows ay gumagamit ng [TradingView Lightweight Charts™](https://www.tradingview.com/lightweight-charts/) (Apache 2.0).

Kung nakatulong sa 'yo ang Halia, pwede kang mag-support sa [PayPal](https://www.paypal.com/paypalme/dreitoledana). Salamat!
