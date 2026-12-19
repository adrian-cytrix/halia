import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter_windows/webview_flutter_windows.dart';

import '../widgets/stock_charts.dart';
import 'chart_page.dart';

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
    this.onEscape,
  });

  final Map<String, Object?> payload;
  final WidgetBuilder fallback;

  /// Esc pressed while the chart has the keyboard.
  final VoidCallback? onEscape;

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
        unawaited(_render());
      case 'escape':
        widget.onEscape?.call();
    }
  }

  Future<void> _render() async {
    final controller = _controller;
    if (controller == null || !_ready) return;
    final data = jsonEncode(widget.payload);
    await controller.executeScript('window.haliaChart.render($data)');
  }

  @override
  void didUpdateWidget(TradingViewChart old) {
    super.didUpdateWidget(old);
    if (!identical(old.payload, widget.payload)) unawaited(_render());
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
      borderRadius: BorderRadius.circular(12),
      child: ColoredBox(
        color: CandleInk.paper,
        child: controller == null
            ? const SizedBox.expand()
            : Webview(controller),
      ),
    );
  }
}
