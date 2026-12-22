import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/stocks/chart_indicator.dart';
import 'package:halia/presentation/stock_chart_web/chart_payload.dart';
import 'package:halia/presentation/stock_chart_web/chart_snapshot.dart';

import '../../support/sample_bars.dart';

void main() {
  test('the file name is the stock and the time, safe for Windows', () {
    final at = DateTime(2026, 12, 22, 9, 5);
    expect(ChartSnapshot.fileName('nikl', at), 'NIKL-2026-12-22-0905.png');
    expect(ChartSnapshot.fileName('A/B:C', at), 'A_B_C-2026-12-22-0905.png');
    expect(ChartSnapshot.fileName(' ', at), 'chart-2026-12-22-0905.png');
  });

  test('only a PNG from the page is taken', () {
    final png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0];
    expect(ChartSnapshot.decode(base64Encode(png)), png);
    expect(ChartSnapshot.decode(base64Encode(utf8.encode('<svg>...'))), isNull);
    expect(ChartSnapshot.decode('not base64!'), isNull);
    expect(ChartSnapshot.decode(null), isNull);
    expect(ChartSnapshot.decode(''), isNull);
  });

  test('the payload carries the snapshot title and the overlay legend', () {
    final daily = sampleBars(days: 120);
    IndicatorConfig d(IndicatorKind k, int id, int color) =>
        IndicatorConfig.defaults(k, id, color);
    final p = ChartPayload.build(
      history: daily,
      start: 0,
      daily: daily,
      indicators: [
        d(IndicatorKind.ema, 1, 0xFFFF9800),
        d(IndicatorKind.rsi, 2, 0xFF7E57C2),
      ],
      key: 'k',
      title: 'NIKL · Daily',
    );
    expect(p['title'], 'NIKL · Daily');
    // Oscillators have their own pane titles, so only overlays are listed.
    expect(p['legend'], [
      {'text': 'EMA 9', 'color': ChartPayload.css(0xFFFF9800)},
    ]);
  });
}
