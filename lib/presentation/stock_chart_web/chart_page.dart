/// The HTML page the TradingView chart runs in: Lightweight Charts and
/// Halia's drawing code inlined, so the page needs no network and no files
/// on disk. Built from the `assets/stock_chart/` scripts.
abstract final class ChartPage {
  static const libraryAsset =
      'assets/stock_chart/lightweight-charts.standalone.production.js';
  static const appAsset = 'assets/stock_chart/halia_chart.js';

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
  #chart { position: absolute; inset: 0; }
</style>
</head>
<body>
<div id="chart"></div>
<script>${_safe(library)}</script>
<script>${_safe(app)}</script>
</body>
</html>
''';

  /// Keeps a script from closing its own tag early.
  static String _safe(String js) => js.replaceAll('</script', r'<\/script');
}
