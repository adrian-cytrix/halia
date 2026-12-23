import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter_windows/webview_flutter_windows.dart';

import '../../domain/stocks/chart_drawing.dart';
import '../widgets/stock_charts.dart';
import 'chart_page.dart';
import 'chart_snapshot.dart';

/// The stock chart drawn by TradingView's Lightweight Charts in a WebView2
/// view (Windows), with Halia's TPO plugin: pan, zoom, crosshair and price
/// scale as on TradingView. [payload] comes from `ChartPayload.build`.
///
/// Where it can't run (another platform, tests, or no WebView2 runtime),
/// [fallback] is shown instead.
class TradingViewChart extends StatefulWidget {
  const TradingViewChart({
    super.key,
    required this.payload,
    required this.fallback,
    this.drawings,
    this.onDrawingsChanged,
    this.onEscape,
    this.onHover,
    this.square = false,
    this.covered = false,
    this.magnet = DrawingMagnet.off,
    this.onMagnetChanged,
    this.symbol = '',
    this.tick,
  });

  final Map<String, Object?> payload;
  final WidgetBuilder fallback;

  /// Square corners (full screen) instead of the card's rounded ones.
  final bool square;

  /// Under the full-screen chart: it is left as it is until it shows again.
  final bool covered;

  /// The stock's saved drawings; null until they're loaded. The page owns
  /// them once shown, and reports each change to [onDrawingsChanged].
  final List<ChartDrawing>? drawings;
  final ValueChanged<List<ChartDrawing>>? onDrawingsChanged;

  /// The drawing tools' magnet mode; the page's magnet button reports a
  /// new one to [onMagnetChanged].
  final DrawingMagnet magnet;
  final ValueChanged<DrawingMagnet>? onMagnetChanged;

  /// The stock shown, for the snapshot's file name.
  final String symbol;

  /// The last candle as it is now, and any after it, when newer than the one in [payload]:
  /// from `ChartPayload.tick`. It moves the candle without redrawing the
  /// rest.
  final List<Map<String, Object?>>? tick;

  /// Esc pressed while the chart has the keyboard.
  final VoidCallback? onEscape;

  /// The bar under the crosshair changed: its time ('YYYY-MM-DD'), or null
  /// when the pointer left the chart.
  final ValueChanged<String?>? onHover;

  /// Whether this platform has the WebView the chart needs.
  static bool get supported =>
      !kIsWeb &&
      Platform.isWindows &&
      !Platform.environment.containsKey('FLUTTER_TEST');

  @override
  State<TradingViewChart> createState() => _TradingViewChartState();
}

class _TradingViewChartState extends State<TradingViewChart> {
  WebviewController? _controller;
  StreamSubscription<dynamic>? _messages;
  var _ready = false;

  /// The drawings the page has: what was sent to it or last reported by it.
  List<ChartDrawing>? _pageDrawings;
  var _failed = false;

  @override
  void initState() {
    super.initState();
    if (TradingViewChart.supported) {
      unawaited(_start());
    } else {
      _failed = true;
    }
  }

  Future<void> _start() async {
    final controller = WebviewController();
    try {
      await controller.initialize();
      await controller.setBackgroundColor(CandleInk.paper);
      await controller.setPopupWindowPolicy(WebviewPopupWindowPolicy.deny);
      await controller.setDevToolsEnabled(kDebugMode);
      await controller.setZoomControlEnabled(false);
      _messages = controller.webMessage.listen(_onMessage, onError: (_) {});
      final html = ChartPage.html(
        library: await rootBundle.loadString(ChartPage.libraryAsset),
        app: await rootBundle.loadString(ChartPage.appAsset),
      );
      await controller.loadStringContent(html);
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _controller = controller);
    } catch (_) {
      // No WebView2 runtime, or it failed to start: draw the built-in chart.
      await controller.dispose();
      if (mounted) setState(() => _failed = true);
    }
  }

  void _onMessage(dynamic message) {
    if (message is! Map) return;
    switch (message['type']) {
      case 'ready':
        _ready = true;
        unawaited(
          _send().then((_) => _sendDrawings()).then((_) => _sendMagnet()),
        );
      case 'drawings':
        final raw = message['items'];
        if (raw is! List) return;
        final items = [for (final e in raw) ?ChartDrawing.fromJson(e)];
        _pageDrawings = items;
        widget.onDrawingsChanged?.call(items);
      case 'magnet':
        final mode = DrawingMagnet.values.asNameMap()[message['mode']];
        if (mode == null) return;
        _pageMagnet = mode;
        widget.onMagnetChanged?.call(mode);
      case 'snapshot':
        final png = ChartSnapshot.decode(message['png']);
        final action = SnapshotAction.values.asNameMap()[message['action']];
        if (png != null && action != null) unawaited(_snapshot(action, png));
      case 'escape':
        widget.onEscape?.call();
      case 'hover':
        final t = message['t'];
        widget.onHover?.call(t is String ? t : null);
      case 'open':
        // Only the TradingView credit link, in the user's browser.
        if (message['url'] case final String url
            when url == ChartPage.creditUrl) {
          unawaited(
            launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
          );
        }
    }
  }

  /// The page hasn't been sent the latest payload, or live candle.
  var _payloadDue = true;
  var _tickDue = false;
  var _sending = false;

  /// Sends what is due, one script at a time and always the latest: a page
  /// that is slower than the prices skips some instead of falling behind.
  Future<void> _send() async {
    final controller = _controller;
    if (controller == null || !_ready || _sending) return;
    _sending = true;
    try {
      while (mounted && !widget.covered && (_payloadDue || _tickDue)) {
        final String script;
        if (_payloadDue) {
          _payloadDue = false;
          _tickDue = widget.tick != null;
          script = 'render(${jsonEncode(widget.payload)})';
        } else {
          _tickDue = false;
          final tick = widget.tick;
          if (tick == null) continue;
          script = 'tick(${jsonEncode(tick)})';
        }
        await controller.executeScript('window.haliaChart.$script');
      }
    } finally {
      _sending = false;
    }
  }

  /// Sends the saved drawings once they're loaded, unless the page already
  /// has them.
  Future<void> _sendDrawings() async {
    final controller = _controller;
    final drawings = widget.drawings;
    if (controller == null || !_ready || drawings == null) return;
    if (_pageDrawings != null && listEquals(_pageDrawings, drawings)) return;
    _pageDrawings = drawings;
    final data = jsonEncode([for (final d in drawings) d.toJson()]);
    await controller.executeScript('window.haliaChart.setDrawings($data)');
  }

  DrawingMagnet? _pageMagnet;

  /// Copies or saves the chart picture the page made, and says how it went.
  Future<void> _snapshot(SnapshotAction action, Uint8List png) async {
    String message;
    try {
      switch (action) {
        case SnapshotAction.copy:
          await ChartSnapshot.copy(png);
          message = 'Chart image copied';
        case SnapshotAction.download:
          final name = ChartSnapshot.fileName(widget.symbol, DateTime.now());
          if (!await ChartSnapshot.download(png, name)) return;
          message = 'Chart image saved';
      }
    } catch (e) {
      message = action == SnapshotAction.copy
          ? "Couldn't copy the chart image"
          : "Couldn't save the chart image";
    }
    if (mounted) showMinimalSnackBar(context, message);
  }

  Future<void> _sendMagnet() async {
    final controller = _controller;
    if (controller == null || !_ready || _pageMagnet == widget.magnet) return;
    _pageMagnet = widget.magnet;
    await controller.executeScript(
      "window.haliaChart.setMagnet('${widget.magnet.name}')",
    );
  }

  /// Lets the page hide its navigation buttons.
  void _pointerLeft() {
    final controller = _controller;
    if (controller == null || !_ready) return;
    unawaited(controller.executeScript('window.haliaChart.pointerLeft()'));
  }

  @override
  void didUpdateWidget(TradingViewChart old) {
    super.didUpdateWidget(old);
    if (!identical(old.payload, widget.payload)) _payloadDue = true;
    if (!identical(old.tick, widget.tick)) _tickDue = true;
    unawaited(_send());
    if (!identical(old.drawings, widget.drawings)) unawaited(_sendDrawings());
    if (old.magnet != widget.magnet) unawaited(_sendMagnet());
  }

  @override
  void dispose() {
    unawaited(_messages?.cancel());
    unawaited(_controller?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return widget.fallback(context);
    final controller = _controller;
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.square ? 0 : 12),
      child: ColoredBox(
        color: CandleInk.paper,
        child: controller == null
            ? const SizedBox.expand()
            // The WebView isn't told when the mouse leaves it.
            : MouseRegion(
                onExit: (_) => _pointerLeft(),
                child: Webview(controller),
              ),
      ),
    );
  }
}
