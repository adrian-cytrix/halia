import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/stocks/chart_indicator.dart';
import 'package:halia/domain/stocks/indicators.dart';
import 'package:halia/presentation/stock_chart_web/chart_page.dart';
import 'package:halia/presentation/stock_chart_web/chart_payload.dart';
import 'package:halia/presentation/stock_chart_web/chart_readout.dart';
import 'package:halia/presentation/widgets/indicator_sheets.dart';

import '../../support/sample_bars.dart';

void main() {
  final bars = sampleBars(days: 120);
  final closes = [for (final b in bars) b.close.toDouble()];

  test('the hovered bar, or the latest one', () {
    final r = ChartReadout.build(bars, const []);
    expect(r.indexAt(null), bars.length - 1);
    expect(r.indexAt('1999-01-01'), bars.length - 1);
    expect(r.indexAt(ChartPayload.day(bars[40].day)), 40);
    expect(ChartReadout.build(const [], const []).indexAt(null), isNull);
  });

  test("overlay values at a bar, in the legend's order", () {
    const ma = IndicatorConfig(id: 1, kind: IndicatorKind.sma, length: 20);
    const bb = IndicatorConfig(id: 2, kind: IndicatorKind.bb);
    const vol = IndicatorConfig(id: 3, kind: IndicatorKind.volume);
    const ichi = IndicatorConfig(id: 4, kind: IndicatorKind.ichimoku);
    const rsi = IndicatorConfig(id: 5, kind: IndicatorKind.rsi, length: 14);
    final r = ChartReadout.build(bars, const [ma, bb, vol, ichi, rsi]);
    expect(r.valuesOf(1, 10), [null]);
    expect(r.valuesOf(1, 50), [sma(closes, 20)[50]]);
    final b = bollinger(closes);
    expect(r.valuesOf(2, 60), [b.middle[60], b.upper[60], b.lower[60]]);
    expect(r.valuesOf(3, 70).first, bars[70].volume.toDouble());
    expect(r.valuesOf(4, 100), hasLength(5));
    // Oscillators show their values in their own pane.
    expect(r.valuesOf(5, 100), isEmpty);
    expect(r.valuesOf(99, 100), isEmpty);
  });

  test('volumes are shown short', () {
    expect(ChartIndicatorLegend.compact(1250000), '1.25M');
    expect(ChartIndicatorLegend.compact(830500), '830.50K');
    expect(ChartIndicatorLegend.compact(2100000000), '2.10B');
    expect(ChartIndicatorLegend.compact(950), '950');
  });

  test('the page reports the hovered bar and shows pane values', () {
    final js = File(ChartPage.appAsset).readAsStringSync();
    expect(js, contains("post({ type: 'hover', t })"));
    expect(js, contains('new PaneTitle(pane, precision)'));
  });
}
