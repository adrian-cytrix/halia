/// The HTML page the TradingView chart runs in, with TradingView's credit
/// in a footer: Lightweight Charts and
/// Halia's drawing code inlined, so the page needs no network and no files
/// on disk. Built from the `assets/stock_chart/` scripts.
abstract final class ChartPage {
  static const libraryAsset =
      'assets/stock_chart/lightweight-charts.standalone.production.js';
  static const appAsset = 'assets/stock_chart/halia_chart.js';

  /// Where the "Charts by TradingView" credit in the footer goes (the
  /// attribution Lightweight Charts' licence asks for, in place of its logo).
  static const creditUrl = 'https://www.tradingview.com/';

  static String html({required String library, required String app}) =>
      '''
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data:">
<style>
  html, body { margin: 0; height: 100%; background: #ffffff; overflow: hidden; }
  /* Its own layer, so the handles between its panes stay under the menus and
     the settings dialog. */
  #chart { position: absolute; top: 0; right: 0; bottom: 16px; left: 38px; isolation: isolate; }
  #tools { position: absolute; top: 0; bottom: 0; left: 0; width: 37px;
    border-right: 1px solid #eef0f3; display: flex; flex-direction: column;
    align-items: center; gap: 2px; padding-top: 6px; box-sizing: border-box;
    overflow-y: auto; scrollbar-width: none; }
  /* The buttons shrink on a short chart, so none is cut off. */
  #tools > button, #tools .pair { flex: 0 1 30px; min-height: 19px; }
  #tools .pair { display: flex; width: 34px; }
  #tools .pair button { width: 17px; height: 100%; }
  #tools .pair svg { width: 15px; height: 15px; }
  #tools button { width: 30px; border: 0; border-radius: 6px;
    background: transparent; color: #374151; display: grid; place-items: center;
    cursor: pointer; padding: 0; }
  #tools button:hover { background: #f3f4f6; }
  #tools button.on { background: #e8eefe; color: #2962ff; }
  #tools button:disabled { color: #d1d5db; cursor: default; background: transparent; }
  #tools button.strong { background: #2962ff; color: #ffffff; }
  #tools button.armed { background: #fde8e8; color: #dc2626; }
  #tools hr { flex: none; width: 20px; border: 0; border-top: 1px solid #e5e7eb; margin: 4px 0; }
  @media (max-height: 440px) {
    #tools { gap: 0; padding-top: 2px; }
    #tools hr { margin: 2px 0; }
  }
  #credit { position: absolute; right: 8px; bottom: 2px; line-height: 12px;
    font: 10px Geist, "Segoe UI", system-ui, sans-serif; color: #9ca3af;
    text-decoration: none; }
  #credit:hover { color: #2962ff; text-decoration: underline; }
  #nav { position: fixed; z-index: 5; transform: translateX(-50%); display: flex;
    gap: 8px; pointer-events: none; opacity: 0; visibility: hidden;
    transition: opacity 0.15s, visibility 0.15s; }
  #nav.show { opacity: 1; visibility: visible; }
  #nav button { width: 32px; height: 32px; border: 0; border-radius: 50%; padding: 0;
    display: grid; place-items: center; cursor: pointer; color: #111827;
    background: rgba(255,255,255,0.92); box-shadow: 0 1px 5px rgba(17,24,39,0.28); }
  #nav.show button { pointer-events: auto; }
  #nav button:hover { background: #f3f4f6; }
  #nav button:active { background: #e5e7eb; }
  .menu { position: fixed; z-index: 10; min-width: 190px; padding: 4px;
    max-height: calc(100% - 8px); overflow-y: auto; box-sizing: border-box;
    background: #ffffff; border: 1px solid #e5e7eb; border-radius: 8px;
    box-shadow: 0 6px 20px rgba(17,24,39,0.12);
    font: 13px Geist, "Segoe UI", system-ui, sans-serif; color: #111827; }
  .menu > button { display: flex; align-items: center; width: 100%; border: 0;
    background: transparent; padding: 6px 8px; border-radius: 5px; font: inherit;
    color: inherit; text-align: left; cursor: pointer; }
  .menu > button:hover { background: #f3f4f6; }
  .menu > button.danger { color: #dc2626; }
  .menu > button:disabled { color: #9ca3af; cursor: default; background: transparent; }
  .menu .tick { display: inline-block; width: 18px; color: #2962ff; }
  .menu .swatches { display: flex; gap: 6px; padding: 6px 8px;
    border-top: 1px solid #f0f1f3; border-bottom: 1px solid #f0f1f3; margin: 4px 0; }
  .menu .swatches button { width: 18px; height: 18px; border-radius: 4px; padding: 0;
    border: 1px solid rgba(0,0,0,0.15); cursor: pointer; }
  .menu .swatches button.on { outline: 2px solid #2962ff; outline-offset: 1px; }
  .scrim { position: fixed; inset: 0; z-index: 20; background: rgba(17,24,39,0.18);
    display: grid; place-items: center; }
  .dlg { width: 380px; max-width: calc(100% - 16px); max-height: calc(100vh - 16px);
    display: flex; flex-direction: column; background: #ffffff; border-radius: 10px;
    box-shadow: 0 12px 40px rgba(17,24,39,0.25); color: #111827;
    font: 13px Geist, "Segoe UI", system-ui, sans-serif; }
  .dlg header { display: flex; align-items: center; padding: 14px 16px 6px; }
  .dlg h2 { flex: 1; margin: 0; font-size: 17px; font-weight: 600; }
  .dlg button { font: inherit; color: inherit; cursor: pointer; }
  .dlg .x { border: 0; background: transparent; font-size: 22px; line-height: 1;
    width: 28px; height: 28px; border-radius: 6px; color: #6b7280; }
  .dlg .x:hover { background: #f3f4f6; }
  .dlg .tabs { display: flex; gap: 18px; padding: 0 16px; border-bottom: 1px solid #e5e7eb; }
  .dlg .tabs button { border: 0; background: transparent; padding: 8px 0; font-weight: 600;
    color: #6b7280; border-bottom: 2px solid transparent; margin-bottom: -1px; }
  .dlg .tabs button.on { color: #111827; border-bottom-color: #111827; }
  .dlg .body { overflow: auto; padding: 12px 16px; display: flex; flex-direction: column; gap: 10px; }
  .dlg .row { display: flex; align-items: center; gap: 10px; min-height: 30px; }
  .dlg .lbl { width: 96px; flex: none; color: #374151; }
  .dlg .lbl:empty { display: none; }
  .dlg .ctl { display: flex; align-items: center; gap: 8px; flex-wrap: wrap; }
  .dlg select, .dlg input[type=number], .dlg input[type=date], .dlg textarea {
    font: inherit; color: inherit; border: 1px solid #d1d5db; border-radius: 6px;
    padding: 4px 6px; background: #ffffff; }
  .dlg input[type=number] { width: 84px; }
  .dlg textarea { resize: vertical; min-height: 64px; }
  .dlg .colour { width: 30px; height: 30px; padding: 2px; border: 1px solid #d1d5db;
    border-radius: 6px; background: #ffffff; cursor: pointer; }
  .dlg .colour:disabled, .dlg input:disabled { opacity: 0.45; }
  .dlg .check { display: inline-flex; align-items: center; gap: 8px; cursor: pointer; }
  .dlg .check input { width: 16px; height: 16px; margin: 0; accent-color: #111827; }
  .dlg .flag { width: 30px; height: 30px; border: 1px solid #d1d5db; border-radius: 6px;
    background: #ffffff; }
  .dlg .flag.b { font-weight: 700; }
  .dlg .flag.i { font-style: italic; font-family: Georgia, serif; }
  .dlg .flag[aria-pressed=true] { background: #111827; color: #ffffff; border-color: #111827; }
  .dlg input[type=range] { width: 90px; accent-color: #111827; }
  .dlg .pct { width: 36px; color: #6b7280; }
  .dlg .levels { display: grid; grid-template-columns: 1fr 1fr; gap: 8px 16px; }
  .dlg .level { display: flex; align-items: center; gap: 6px; }
  .dlg .level input[type=checkbox] { width: 16px; height: 16px; margin: 0; accent-color: #111827; }
  .dlg .level input[type=number] { width: 70px; }
  .dlg footer { display: flex; align-items: center; gap: 8px; padding: 10px 16px 14px;
    border-top: 1px solid #f0f1f3; }
  .dlg footer .note { flex: 1; color: #dc2626; font-size: 12px; }
  .dlg footer button { border: 1px solid #d1d5db; background: #ffffff; border-radius: 6px;
    padding: 6px 14px; }
  .dlg footer .ghost { border-color: transparent; color: #374151; }
  .dlg footer .primary { background: #111827; color: #ffffff; border-color: #111827; }
  .dlg footer .primary:disabled { opacity: 0.4; cursor: default; }
</style>
</head>
<body>
<div id="tools" role="toolbar" aria-label="Drawing tools"></div>
<div id="chart"></div>
<div id="nav" role="toolbar" aria-label="Chart navigation"></div>
<a id="credit" href="$creditUrl" title="TradingView Lightweight Charts">Charts by TradingView</a>
<script>${_safe(library)}</script>
<script>${_safe(app)}</script>
</body>
</html>
''';

  /// Keeps a script from closing its own tag early.
  static String _safe(String js) => js.replaceAll('</script', r'<\/script');
}
