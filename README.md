# Halia

Halia is a personal finance app for desktop and mobile, built with Flutter.
It tracks where your money comes from and where it goes, what you owe, what
you own and how your PSE stocks are doing. It also checks your bank accounts
against their statements, keeps your ipon challenge, and charts PSE stocks and
crypto. Your records stay on your device.

[![Donate with PayPal](https://img.shields.io/badge/Donate-PayPal-00457C?logo=paypal&logoColor=white)](https://www.paypal.com/paypalme/dreitoledana)

![Analytics, spending](docs/screenshots/desktop-analytics-spending.png)

## Download

**Windows:** get the latest version from the
[Releases page](https://github.com/adrian-cytrix/halia/releases/latest).
Download `Halia-…-setup.exe` and run it. The app isn't code-signed, so if
Windows shows "Windows protected your PC", click **More info → Run anyway**.
If you'd rather not install anything, the portable `.zip` works too: unzip it
and open `halia.exe`.

The release also has `halia-mcp-…-windows-x64.exe`. It's optional: you only
need it to ask an AI app about your money while Halia is closed (see
*Ask an AI about your money* below).

If Halia 2.5.0 to 2.6.1 closed straight away without opening a window,
install 2.6.2 or later: those versions crashed on start-up on Windows. Your
data was not affected.

**Android 12 or later** (3.5.0): download `Halia-…-android.apk` from the
[Releases page](https://github.com/adrian-cytrix/halia/releases/latest) on
your phone and open it. The first time, Android asks you to allow installs
from your browser or file app. To update, install the newer APK over the old
one; don't uninstall first, because that deletes your records. There is no
sync, so your computer and your phone each keep their own records.

**Move your records to another device** (3.6.0): on the old one, open Settings
> **Back up my data** and save the file. Copy it to the new one, then open
Settings > **Restore a backup** there and pick it. This replaces everything in
Halia on that device. The file holds all your records, receipts and payslips
and isn't encrypted, so keep it private. API keys are not in it.

Other platforms can be built from source (see *Getting started* below).

## Features

- **Expenses, income and transfers** across your bank, e-wallet and cash
  accounts, with editable categories and a searchable history. Pick a
  wallet on History or Analytics to see only that account (2.7.7).
- **Bank ledger and reconciliation**: open a bank account for its ledger with
  a running balance, then check it against your statement. Tick records by
  hand, or let Halia match them from a CSV, PDF (locked ones too), photo or
  pasted text, read on your device (3.2.0). With an Ask AI key saved, your AI
  service can read a PDF or photo instead. The ledger lists every month as
  reconciled, in progress or not done, and Reconcile starts at the oldest
  one left (3.3.0).
- **Receipts and payslips**: attach photos or PDFs to any expense or income
  (or take a photo on a phone), open them from the record, and spot them in
  History by the paperclip.
- **Read a receipt** (new in 2.5.0): pick or snap a receipt or payslip and
  Halia fills in the amount (the total, or net pay on a payslip), the date and
  the shop as the note. It uses your device's own text recognition (Windows
  OCR, ML Kit on Android, Vision on Apple), so it works offline and nothing
  leaves your device. If you've saved an Ask AI key, **Read with Claude**,
  ChatGPT or Gemini reads harder receipts too and also picks one of your
  categories. Either way you check the fields before saving.
- **Budgets** by category over a date range, with what's spent and what's left.
- **Ipon challenge** (3.4.0, Wallet > Ipon challenge): put a little aside
  and tick it off on the month's calendar. ₱1 to ₱365 over a year comes to
  ₱66,795.
  - **Your own plan**: every day, every week, every 2 weeks, twice a month or
    every month, for any year or dates up to five years. Set the smallest
    amount and the difference between amounts.
  - **Order**: going up, going down, small and big (₱1, ₱365, ₱2, ₱364),
    drawn, amounts you pick, or the same amount each time.
  - **Connected to Wallet**: choose where the money comes from and where you
    keep it, and each tick is a transfer; clearing it moves the money back. A
    transfer you make to that account yourself ticks the box of the same
    amount, or the oldest open boxes that add up to it. Unconnected, it only
    keeps count.
- **Loans** you owe: borrowing and repayments move your account balances
  without counting as income or expenses. A loan can have a monthly payment,
  a due day and a first payment date. Bills a lender pays directly are added
  to the loan.
- **Personal assets** (a laptop, a phone) with straight-line depreciation:
  cost, accumulated depreciation and net value. Assets can be sold or
  disposed of.
- **PSE stock portfolio**: buys and sells, average cost, unrealized and
  realized gains, and cash dividends. Holdings and symbol look-up use
  today's prices while the market is open, the same ones as the Market
  heatmap (3.6.1). They load when you open Halia or come back to it, and
  with the refresh button. If today's prices can't be reached, Halia uses
  the last ones it has and tells you.
- **Stock charts**: each stock has a chart with a full-screen mode (square
  corners since 2.8.5). On Windows it is drawn by TradingView Lightweight
  Charts (2.7.0): pan, zoom and scroll back through the whole price
  history. Android shows a simpler candlestick chart, without the drawing
  tools. Today's candle can be missing while the market is open.
  - **Timeframes** (2.8.3): daily, weekly, monthly or 3-month candles,
    over the last 1M, 3M, 6M, 1Y, 3Y, 5Y or all years.
  - **TPO profiles** over their own candles, one per week, month, quarter
    or year (2.7.8; a letter is a day, a week in a quarter, a month in a
    year), for as many as you choose. You set the value area %, ticks per
    row, style (blocks, letters or bars), colours and opacity.
  - **Indicators** from a searchable Study menu (2.8.0), grouped as
    Favourites, Overlay, Momentum, Oscillators, Volume, Candle Patterns and
    Orderflow. Star a study to keep it in Favourites.
    - Overlays: MA, EMA, WMA, Hull MA, Bollinger Bands, Keltner and Donchian
      channels, Ichimoku, Parabolic SAR and SuperTrend.
    - Oscillators, each in its own pane: MACD, RSI (with its MA and the
      70 to 30 band), Stochastic, Stochastic RSI, RAVI, RAVI TK/KL (2.8.7),
      BB %B, Squeeze Momentum, ROC, Momentum, ADX/DMI, Williams %R, CCI and
      the Awesome Oscillator.
    - **RAVI** (2.8.8) is signed: 100 × (fast SMA − slow SMA) ÷ |slow SMA|,
      below zero while the fast SMA is under the slow one. **RAVI TK/KL**
      does the same on the Ichimoku lines: 100 × (Tenkan − Kijun) ÷
      |Kijun|. Both draw columns in the Squeeze Momentum colours (green
      above zero, red below, bright while moving away from zero), ±1 trend
      lines (±3 before 3.0.3), and Squeeze Pro dots on zero: yellow, red or orange
      for a tight, normal or loose squeeze, green once it fires, blue
      otherwise.
    - Volume, OBV, MFI and CMF; 13 candlestick patterns marked on the
      candles; and **Ichimoku Impulse**: five rows of blocks under the
      volume (Tenkan, Kijun, Chikou, Kumo, TK Mom), lime for up, red for
      down and blue for neither.
  - **Volume Footprint** and **Cumulative Volume Delta** (3.3.1, under
    Orderflow): the footprint shows selling and buying at each price inside
    every candle, its most traded price, imbalances, delta and volume; zoom
    in to read it. The candle beside the numbers is white when it closed
    up and black when it closed down, with black wicks (3.3.2). Cumulative
    delta adds up buying less selling, and can
    start over each day, week or month. They show on a coin's 1-hour chart
    and a stock's weekly chart. Both are estimates read from shorter
    candles (5-minute ones for coins, unless you pick others, and daily
    ones for stocks): one that closed up counts as buying, one that closed
    down as selling. They go back as far as those candles do.
  - **Values on hover** (2.8.0): the legend shows the open, high, low and
    close of the bar under the pointer, with each indicator's values beside
    its name, as on TradingView, in the colours their lines are drawn in
    (2.8.4). The up arrow under the list folds the indicators away so they
    don't cover the candles (2.8.10). A small button with their count
    brings them back, and the prices stay in view.
  - **Indicator settings like TradingView's** (2.8.1): Inputs, Style and
    Visibility tabs. On Style, each line, band and fill can be shown or
    hidden, recoloured, made thicker or dashed, drawn as a line, step,
    area, histogram, columns or circles, and given a price line. You also
    set the precision and the labels on the price scale. Visibility picks
    the timeframes it shows on (daily, weekly, monthly, 3-month; 2.8.3, and
    crypto's intervals under a day; 3.0.0).
    Band levels and thresholds, such as RSI's 70 and 30 or RAVI's ±1, can
    be changed on Style (3.0.3).
    Defaults, Cancel and Ok work as you'd expect. RAVI draws as columns by
    default (2.8.2).
  - **Drawing tools** (2.7.0): trend lines, horizontal lines, rectangles,
    Fibonacci retracements and trend-based Fibonacci extensions (2.8.5),
    saved for each stock. Drag a drawing to move it, or its handles to
    reshape it (2.7.5). Right-click a drawing (2.8.5) to extend a trend
    line, show a rectangle's 50% line with or without its label (3.2.3),
    draw Fibonacci levels in one colour, change its colour or delete it.
    Double-click a drawing, or pick Settings in that menu, for
    TradingView-style settings (2.8.5): Style (colour, width, line style,
    extend, background, Fibonacci levels with their own values and
    colours), Text, Coordinates and Visibility per timeframe. Lock one from its right-click menu, or all of them with the
    padlock button, and they can't be moved, reshaped or deleted by
    accident (3.2.2). The eye button hides all drawings and brings them
    back, and Hide in the right-click menu hides just one (3.3.3);
    right-click the chart to show them again. Undo and redo changes with
    the arrows, Ctrl+Z and Ctrl+Y, and copy a drawing within the chart with
    Copy, Paste and Duplicate in the right-click menus, or Ctrl+C and
    Ctrl+V (3.3.4).
  - **Measure tools** (3.2.2): the ruler button has Measure, a quick look
    that the next click puts away (Shift and click starts it too), and
    price, date, and date and price ranges that are saved like the other
    drawings. They show the price change and percent, the bars and time,
    and the volume. The magnet button (2.8.6) snaps points to a bar's open,
    high, low or close (weak or strong).
  - **Navigation buttons** (2.8.11): move the mouse near the bottom of the
    price pane for scroll left, zoom out, reset, zoom in and scroll right.
    Hold one to keep scrolling or zooming.
  - **Snapshot** (2.8.9): the camera button in the drawing toolbar has
    **Copy image** and **Download image** (a PNG). The picture has
    every pane, the TPO and your drawings, under a header with the stock,
    timeframe, the latest prices and the overlays.
- **Market heatmap** (2.8.12, Invest > Heatmap): every PSE stock that
  traded today, sized by pesos traded, coloured by price change and grouped
  by sector, with the advance, decline and unchanged counts. Filter it to the PSEi or
  one sector, and click a stock to open its chart.
- **Crypto** (2.8.13, Invest > Crypto): every coin with a USDT pair on Bitget, with
  its price and 24-hour change. Sort by most traded, gainers or losers, or
  search, and click a coin to open it in the same chart as the stocks, with
  the same studies, TPO and drawings. Its chart has every interval
  Bitget's does (3.2.1): a price line (Time), 1 second, 1 to 30 minutes, 1
  to 12 hours, 1 and 3 days, 1 week, 1 month and 3 months, in your local
  time. Your favourites sit above the chart; **More** opens the rest, and
  **Edit** there picks the favourites. Intervals under a day go back about
  3,000 candles, or 15 minutes on 1-second ones. A weekly or monthly TPO
  there has a letter per candle, or per half hour when they are shorter
  (3.1.1). While a coin's chart is open its price and last candle are live,
  and the studies catch up every 30 seconds (3.0.0), or 5 on 1-second
  candles. Switch from List to Heatmap (3.1.0) to see the 100 most traded
  coins as tiles, sized by USDT traded and coloured by the 24-hour change,
  with or without BTC and ETH. Prices only: it needs no Bitget account and
  places no trades.
- **Analytics**:
  - A Spending tab with daily or monthly bars, top categories, a category
    donut, weeks by category and the weekday you spend most.
  - An Income & expenses tab with monthly in/out/left-over, running totals,
    money in your accounts and plain-language commentary.
  - Any month or year can be picked. On a desktop window everything fits on
    one screen without scrolling.
- **Ask AI** about your money: chat with Claude, ChatGPT or Gemini inside
  the app using your own API key, or turn on **Connect AI apps** so Claude
  Desktop, ChatGPT desktop, Codex, Claude Code or Gemini CLI can read your
  data with no API key. Either way the AI can only read, never change, your
  records.
- **Hide amounts** with the eye button. Every figure, chart and note shows
  `₱*****` instead, which is handy in public or for screenshots.
- **Themes**: Standard, Graphite, Ember, Cobalt, Lagoon, Midnight, Olive and
  Sunset, each in light and dark, with readable colours for money in and out.
- **Adaptive layout**: a collapsible sidebar on wide windows, a rail on
  tablets and a bottom bar on phones. On tablets and desktops (new in 2.5.1),
  the expense, income, trade and cash dividend forms open in a panel on the
  right, so the page you came from stays in view; Esc or a click outside
  closes it. Phones show the form full screen.

| Income & expenses | Cobalt theme, dark |
| --- | --- |
| ![Income and expenses](docs/screenshots/desktop-analytics-income-expenses.png) | ![Cobalt dark](docs/screenshots/analytics-cobalt-dark.png) |

**Reconciling a bank account** (3.2.0): a PDF statement set against the
records in Halia, with what matches, what is missing and the difference left
to explain (sample data).

<img src="docs/screenshots/bank-reconcile.png" alt="Reconcile page with a PDF statement matched to records" width="620">

**Ipon challenge** (3.4.0): a weekly challenge that starts at ₱50 and adds
₱50 each week, with missed days in red, and the form where you set up your own
(sample data).

| Challenge | New challenge |
| --- | --- |
| <img src="docs/screenshots/ipon-challenge.png" alt="Weekly ipon challenge with its calendar and monthly totals" width="620"> | <img src="docs/screenshots/ipon-choices.png" alt="New ipon challenge form: how often, order, amounts and dates" width="240"> |

**Heatmaps**: the PSE by sector (2.8.12) and the most traded coins on Bitget
(3.1.0).

| PSE | Crypto |
| --- | --- |
| ![PSE market heatmap](docs/screenshots/market-heatmap.png) | ![Crypto heatmap](docs/screenshots/crypto-heatmap.png) |

**Stock chart** (2.7.2): NIKL's last three monthly TPO profiles at 0.30
opacity, a Fibonacci retracement and a trend line, with volume and the
Ichimoku Impulse below.

![Stock chart with TPO, drawings and Ichimoku Impulse](docs/screenshots/stock-chart-tradingview.png)

**Indicators and their settings** (2.8.1): Bollinger Bands with a dotted
upper and lower band and an orange basis, volume, RSI with its MA and the
shaded 70 to 30 band, and MACD with its line drawn as steps. On the right,
RSI's Style tab.

| Chart | Style tab |
| --- | --- |
| <img src="docs/screenshots/stock-chart-indicators.png" alt="Stock chart with Bollinger Bands, volume, RSI and MACD" width="620"> | <img src="docs/screenshots/indicator-settings-style.png" alt="RSI settings, Style tab" width="240"> |

**Volume Footprint and Cumulative Volume Delta** (3.3.2): estimated selling
and buying at each price beside black and white 1-hour candles.

![Volume footprint with cumulative delta below](docs/screenshots/footprint.png)

**Drawing settings** (2.8.5): a Fibonacci retracement's Style tab, with
each level switched on or off, given its own value and colour.

![Fib retracement settings](docs/screenshots/drawing-settings.png)

**RAVI and RAVI TK/KL** (2.8.8): signed columns in the Squeeze Momentum
colours, with Squeeze Pro dots on the zero line (sample data).

![RAVI and RAVI TK/KL panes](docs/screenshots/ravi-squeeze-pro.png)

**Chart snapshot** (2.8.9): the picture that Copy image and Download image
make (sample data).

![Chart snapshot with Bollinger Bands, EMA, a trend line, volume and RAVI](docs/screenshots/chart-snapshot.png)

**Side panel forms** (2.5.1): a new expense opens on the right while History
stays visible behind it.

![New expense in the side panel](docs/screenshots/side-sheet-desktop.png)

**Read a receipt:** after reading a Jollibee receipt, the amount (₱243.00),
the date and the shop are already filled in. Pick the account, check the
fields and save. With an AI key saved, **Read with Claude** sits right below.

| Desktop | Phone |
| --- | --- |
| <img src="docs/screenshots/read-receipt-desktop.png" alt="Read a receipt on desktop: a new expense filled in from a receipt" width="560"> | <img src="docs/screenshots/read-receipt.png" alt="Read a receipt on a phone: a new expense filled in from a receipt" width="220"> |

## Privacy

There is no account and no sign-in, and Halia uses no Firebase or other cloud
service. All data lives in one local database file (`halia.cocoon`), with
attached receipts and payslips in a `halia-attachments` folder next to it.
Market prices, for PSE stocks and for crypto (from Bitget), are the only thing
fetched from the internet, unless you use the AI features (below) or have your
AI service read a receipt or bank statement, which sends that one file to the
service with your key. The ordinary **Read a receipt** and statement matching
run on your device. A locked statement's password is never saved.

## Ask an AI about your money

**In the app:** tap **Ask AI** on Home (or Settings > AI assistant), pick
Claude, ChatGPT or Gemini, paste your own API key from that service and ask
things like "Where could I cut back?". The AI looks up what it needs with
read-only tools (overview, transaction search, spending summaries, cash flow,
budgets, loans, stocks, assets) and can't change anything. Your key stays in
the system keychain on your device, the app talks to the AI service directly
(no Halia server), you pay that service for what you use, and chats aren't
saved. The figures the AI looks up are sent to that service with your
questions.

**From your AI app, no API key:** turn on Settings > **Connect AI apps**.
While Halia is open it serves the same read-only tools to AI apps on your
computer (Claude Desktop, ChatGPT desktop, Codex, Claude Code, Gemini CLI) at
`http://127.0.0.1:47811/mcp`, protected by a token, so you can ask in the app
and plan you already pay for. The screen shows a copy-ready setup for each
app.

**Without Halia open:** [`tools/halia-mcp`](tools/halia-mcp) is a read-only
[MCP](https://modelcontextprotocol.io) server that lets Claude (Desktop or
Code), Codex CLI or Gemini CLI read your Halia data and answer questions such
as "Where did my money go last month?" or "How much do I still owe?". It runs
on your computer and can't change your data. Windows releases include a
ready-to-use `halia-mcp-…-windows-x64.exe`; setup steps are in its
[README](tools/halia-mcp/README.md). What the assistant reads is sent to that
assistant's AI provider, like anything else you share in a chat.

## Tech

- Flutter (Android, iOS, macOS, Windows and Linux; no web build)
- [Cocoon](https://pub.dev/packages/cocoon): an on-device database built on
  SQLite, with generated adapters and a versioned schema (`cocoon.lock`)
- BLoC and flutter_hooks for state, go_router for navigation, get_it and
  injectable for dependency injection
- [minimal_ui](https://pub.dev/packages/minimal_ui) components, Lucide icons
  and fl_chart charts; the stock and crypto chart on Windows is
  TradingView Lightweight Charts in a WebView2
- On-device OCR through [flutter_ocr_native](https://pub.dev/packages/flutter_ocr_native)
  (Windows.Media.Ocr, ML Kit, Apple Vision, Tesseract on Linux)
- Money is stored as integer minor units and handled with `Decimal`. Stock
  prices keep up to 12 decimal places.

## Getting started

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter test
flutter run -d windows   # or macos, linux, an Android or iOS device
```

Building for Linux needs Tesseract for receipt reading:
`sudo apt install libtesseract-dev libleptonica-dev tesseract-ocr-eng`.

After changing a Cocoon `*Doc` model, run `dart run cocoon_generator:migrate`
and commit the updated `cocoon.lock`. A schema change means an older build
can't open newer data, so rebuild before opening the app.

## Project layout

```
lib/
  domain/        models, money, analytics, repository interfaces
  data/          Cocoon docs, mappers and repositories
  presentation/  blocs, screens, widgets, router, theme
test/            domain, data and widget tests
tools/halia-mcp/ read-only MCP server for AI assistants (Node.js)
docs/            design notes (start with CLAUDE.md)
```

More detail is in [`CLAUDE.md`](CLAUDE.md) and in `docs/`:
- `docs/db-and-domain.md`: the schema, money rules and repositories
- `docs/minimal-ui-guide.md`: screens, theming, hooks and routing
- `docs/migration-zerosum-to-halia.md`: how the app moved from Firebase
  (zerosum) to local-only Halia

## Releases

Run the *Release* workflow with a version tag. It needs two repository
secrets for signing the Android app: `HALIA_KEYSTORE_BASE64` (a `.pfx` file in
base64) and `HALIA_KEYSTORE_PASSWORD`. Keep a copy of the key somewhere safe:
without it, phones can't update to a new version without uninstalling.

## License

Halia is released under the [MIT License](LICENSE).

## Credits

The stock and crypto chart on Windows is drawn with
[TradingView Lightweight Charts™](https://www.tradingview.com/lightweight-charts/)
(Apache 2.0), Copyright (c) 2025 TradingView, Inc.
<https://www.tradingview.com/>. Its licence and notice are in
`assets/stock_chart/`. The TPO profile drawn on it is Halia's own.

## Support Halia

Halia is free. If it helps you, you can support its development with a
donation through [PayPal](https://www.paypal.com/paypalme/dreitoledana).
