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
  #chart { position: absolute; top: 0; right: 0; bottom: 16px; left: 38px; }
  #tools { position: absolute; top: 0; bottom: 0; left: 0; width: 37px;
    border-right: 1px solid #eef0f3; display: flex; flex-direction: column;
    align-items: center; gap: 2px; padding-top: 6px; box-sizing: border-box; }
  #tools button { width: 30px; height: 30px; border: 0; border-radius: 6px;
    background: transparent; color: #374151; display: grid; place-items: center;
    cursor: pointer; padding: 0; }
  #tools button:hover { background: #f3f4f6; }
  #tools button.on { background: #e8eefe; color: #2962ff; }
  #tools button.armed { background: #fde8e8; color: #dc2626; }
  #tools hr { width: 20px; border: 0; border-top: 1px solid #e5e7eb; margin: 4px 0; }
  #credit { position: absolute; right: 8px; bottom: 2px; line-height: 12px;
    font: 10px Geist, "Segoe UI", system-ui, sans-serif; color: #9ca3af;
    text-decoration: none; }
  #credit:hover { color: #2962ff; text-decoration: underline; }
</style>
</head>
<body>
<div id="tools" role="toolbar" aria-label="Drawing tools"></div>
<div id="chart"></div>
<a id="credit" href="$creditUrl" title="TradingView Lightweight Charts">Charts by TradingView</a>
<script>${_safe(library)}</script>
<script>${_safe(app)}</script>
</body>
</html>
''';

  /// Keeps a script from closing its own tag early.
  static String _safe(String js) => js.replaceAll('</script', r'<\/script');
}
