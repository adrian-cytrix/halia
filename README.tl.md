# Halia

[English](README.md) | **Tagalog**

Ang Halia ay isang personal finance app para sa desktop at mobile na gawa sa Flutter. Subaybayan ang iyong gastos, bank account, utang, ari-arian, ipon challenge, PSE stocks at crypto. Nasa device mo lang ang lahat ng talaan, at hindi kailangan ng account o cloud.

[![Mag-donate sa PayPal](https://img.shields.io/badge/Donate-PayPal-00457C?logo=paypal&logoColor=white)](https://www.paypal.com/paypalme/dreitoledana)

![Analytics, mga gastos](docs/screenshots/desktop-analytics-spending.png)

## Pag-download

Kunin ang pinakabagong bersyon sa [Releases page](https://github.com/adrian-cytrix/halia/releases/latest):

* **Windows:** I-download ang `Halia-…-setup.exe` (o ang portable na `.zip`). Kapag lumabas ang SmartScreen, i-click ang **More info → Run anyway**. Puwede mo ring i-download ang `halia-mcp-…-windows-x64.exe` para makapagtanong sa mga AI app tungkol sa iyong data kahit sarado ang Halia.
* **Android 12 pataas:** I-download at i-install ang `Halia-…-android.apk`. Para mag-update, i-install ang bago sa ibabaw ng dati. Huwag munang mag-uninstall, dahil mabubura ang iyong data.
* **Paglipat ng device:** Walang cloud sync. Gamitin ang **Settings > Back up my data** at **Restore a backup** para ilipat ang iyong mga talaan. Papalitan ng restore ang lahat ng laman ng Halia sa device na iyon. Hindi naka-encrypt ang backup at hindi kasama rito ang mga API key.

## Mga pangunahing feature

* **Pera at budget:** Itala ang gastos, kita, paglilipat at budget bawat kategorya sa iyong mga bangko, e-wallet at cash.
* **Bank reconciliation:** Ikumpara ang iyong talaan sa bank statement na CSV, PDF (pati ang may password), litrato o kinopyang text. Sa device mo ito binabasa, o sa AI kung gusto mo.
* **Resibo at payslip:** Mag-attach ng file, o ipabasa ang resibo para kusang mapunan ang halaga, petsa at tindahan kahit offline. Kung may AI key ka, puwede ring ipabasa sa AI ang mahihirap na resibo at ipapili ang kategorya.
* **Ipon Challenge:** Gumawa ng sariling ipon challenge na araw-araw, lingguhan, tuwing dalawang linggo, dalawang beses sa isang buwan o buwanan. Puwede itong ikonekta sa mga account mo sa Wallet.
* **Utang at ari-arian:** Subaybayan ang bayad sa utang at ang mga bill na direktang binayaran ng nagpautang, pati ang mga personal na gamit na may straight-line depreciation.
* **PSE stocks at crypto:**
  * Itala ang pagbili, pagbenta, average cost, tubo o lugi at dividend ng iyong PSE stocks gamit ang kasalukuyang presyo sa merkado.
  * Tingnan ang heatmap ng PSE ayon sa sektor o PSEi, at ang 100 pinakatine-trade na USDT pair sa Bitget na may live na presyo.
  * **Advanced na chart (Windows):** Gamit ang TradingView Lightweight Charts na may iba't ibang timeframe, TPO profile, Volume Footprint, CVD, mahigit 20 indicator (kasama ang Squeeze Pro, RAVI at Ichimoku Impulse), mga drawing at measure tool, undo/redo at chart snapshot.
* **Analytics at itsura:** Mga dashboard ng gastos at cash flow, pagtatago ng halaga (`₱*****`), 8 tema na may light at dark, at layout na umaangkop sa desktop, tablet at phone.

## Privacy at Ask AI

Nasa isang lokal na SQLite database (`halia.cocoon`) ang lahat ng talaan, katabi ng folder na `halia-attachments`. Ginagamit lang ang internet para kunin ang presyo ng PSE at crypto, maliban kung ikaw mismo ang gumamit ng mga AI feature.

May tatlong paraan para magtanong tungkol sa iyong pera gamit ang mga **read-only na tool** (nakakabasa lang, hindi makakapagbago):
1. **Sa loob ng app:** Ilagay ang sarili mong API key ng Claude, ChatGPT o Gemini (**Ask AI**).
2. **Habang bukas ang Halia sa computer:** I-on ang **Settings > Connect AI apps** para magbukas ng lokal na MCP server na protektado ng token (`http://127.0.0.1:47811/mcp`) para sa Claude Desktop, ChatGPT, Codex o Gemini CLI.
3. **Habang sarado ang Halia:** Patakbuhin ang [`tools/halia-mcp`](tools/halia-mcp) (o ang Windows executable sa release).

## Tech stack

* **Framework:** Flutter (Android, iOS, macOS, Windows, Linux)
* **Database:** [Cocoon](https://pub.dev/packages/cocoon) (SQLite), na may `Decimal` at integer minor units para sa pera
* **State at UI:** BLoC, `flutter_hooks`, `go_router`, `get_it`, `minimal_ui`, `fl_chart` at TradingView Lightweight Charts (WebView2 sa Windows)
* **OCR:** [flutter_ocr_native](https://pub.dev/packages/flutter_ocr_native) (Windows OCR, ML Kit, Apple Vision, Tesseract sa Linux)

## Pagsisimula

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter test
flutter run -d windows   # o macos, linux, android, ios
```

*(Kailangan ng Tesseract para sa Linux: `sudo apt install libtesseract-dev libleptonica-dev tesseract-ocr-eng`. Kapag binago ang isang Cocoon `*Doc` model, patakbuhin ang `dart run cocoon_generator:migrate` at i-commit ang `cocoon.lock`.)*

Tingnan ang [`CLAUDE.md`](CLAUDE.md) at ang folder na `docs/` para sa mga tala tungkol sa architecture, at ang [`tools/halia-mcp/README.md`](tools/halia-mcp/README.md) para sa pag-setup ng MCP. Nasa Ingles ang mga ito.

## Lisensya at suporta

Inilabas ang Halia sa ilalim ng [MIT License](LICENSE). Gumagamit ang mga stock at crypto chart sa Windows ng [TradingView Lightweight Charts™](https://www.tradingview.com/lightweight-charts/) (Apache 2.0).

Kung nakakatulong sa iyo ang Halia, puwede mong suportahan ang pag-develop nito sa [PayPal](https://www.paypal.com/paypalme/dreitoledana).
