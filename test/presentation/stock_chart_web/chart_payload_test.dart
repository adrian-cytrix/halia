import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/stocks/chart_indicator.dart';
import 'package:halia/domain/stocks/market_profile.dart';
import 'package:halia/domain/stocks/weekly_bars.dart';
import 'package:halia/presentation/stock_chart_web/chart_page.dart';
import 'package:halia/presentation/stock_chart_web/chart_payload.dart';

import '../../support/sample_bars.dart';

void main() {
  final daily = sampleBars(days: 300);

  test('bars, the opening range and the price decimals', () {
    final p = ChartPayload.build(
      history: daily,
      start: daily.length - 60,
      weekly: false,
      daily: daily,
      indicators: const [],
      key: 'NIKL-1',
    );
    final bars = p['bars']! as List;
    expect(bars, hasLength(daily.length));
    expect(bars.last, {
      't': '2026-12-17',
      'o': daily.last.open.toDouble(),
      'h': daily.last.high.toDouble(),
      'l': daily.last.low.toDouble(),
      'c': daily.last.close.toDouble(),
      'v': daily.last.volume,
    });
    expect(p['from'], ChartPayload.day(daily[daily.length - 60].day));
    expect(p['decimals'], 2);
    expect(p['key'], 'NIKL-1');
    expect(p['profiles'], isEmpty);
  });

  test(
    'moving averages skip unsettled bars; Ichimoku runs ahead on weekdays',
    () {
      final p = ChartPayload.build(
        history: daily,
        start: 0,
        weekly: false,
        daily: daily,
        indicators: const [
          IndicatorConfig(id: 1, kind: IndicatorKind.sma, length: 20),
          IndicatorConfig(id: 2, kind: IndicatorKind.ichimoku),
        ],
        key: '',
      );
      final lines = (p['lines']! as List).cast<Map<String, Object?>>();
      final ma = (lines.first['points']! as List).cast<Map<String, Object?>>();
      expect(ma, hasLength(daily.length - 19));
      expect(ma.first['t'], ChartPayload.day(daily[19].day));

      // The cloud's leading spans reach 26 business days past the last bar.
      final band = ((p['bands']! as List).single as Map)['upper']! as List;
      final lastTime = DateTime.parse((band.last as Map)['t']! as String);
      expect(lastTime.isAfter(daily.last.day), isTrue);
      expect(lastTime.weekday, lessThanOrEqualTo(DateTime.friday));
    },
  );

  test('TPO profiles follow the settings and line up with weekly bars', () {
    const tpo = IndicatorConfig(
      id: 1,
      kind: IndicatorKind.tpo,
      months: 2,
      tpoStyle: TpoStyle.letters,
      showLevels: false,
    );
    final p = ChartPayload.build(
      history: daily,
      start: 0,
      weekly: false,
      daily: daily,
      indicators: const [tpo],
      key: '',
    );
    final profiles = (p['profiles']! as List).cast<Map<String, Object?>>();
    expect(profiles, hasLength(2));
    expect(profiles.last['from'], '2026-12-01');
    expect(profiles.last['to'], '2026-12-17');
    expect(p['tpo'], containsPair('mode', 'letters'));
    expect(p['tpo'], containsPair('showVa', false));
    // The default opacity is 0.30, over opaque colours.
    expect(p['tpo'], containsPair('opacity', 0.3));
    expect((p['tpo'] as Map)['pocColor'], endsWith(',1.000)'));

    // Weekly bars are dated on each week's first trading day.
    final weeks = weeklyBars(daily);
    final w = ChartPayload.build(
      history: weeks,
      start: 0,
      weekly: true,
      daily: daily,
      indicators: [tpo.copyWith(tpoPeriod: TpoPeriod.week, months: 1)],
      key: '',
    );
    final last = (w['profiles']! as List).single as Map;
    expect(last['from'], ChartPayload.day(weeks.last.day));
    expect(last['to'], ChartPayload.day(weeks.last.day));
  });

  test('colours and the page', () {
    expect(ChartPayload.css(0xFF2563EB), 'rgba(37,99,235,1.000)');
    expect(ChartPayload.css(0xFF2563EB, alpha: 0.08), 'rgba(37,99,235,0.080)');
    final html = ChartPage.html(library: 'var a = "</script>";', app: 'b()');
    expect(html, contains(r'<\/script>'));
    expect(html, contains("default-src 'none'"));
    // TradingView's credit is in the footer, since its logo is off.
    expect(html, contains('href="${ChartPage.creditUrl}"'));
    expect(html, contains('Charts by TradingView'));
    expect(
      File(ChartPage.appAsset).readAsStringSync(),
      contains('attributionLogo: false'),
    );
  });

  test('Ichimoku Impulse sends five rows for each bar', () {
    final p = ChartPayload.build(
      history: daily,
      start: 0,
      weekly: false,
      daily: daily,
      indicators: const [IndicatorConfig(id: 1, kind: IndicatorKind.impulse)],
      key: '',
    );
    final impulse = p['impulse']! as Map<String, Object?>;
    final rows = (impulse['rows']! as List).cast<Map<String, Object?>>();
    expect(rows, hasLength(daily.length));
    expect(rows.first['r'], [null, null, null, null, null]);
    expect(rows.last['r'], everyElement(isIn([-1, 0, 1])));
    expect(impulse['labels'], ['Tenkan', 'Kijun', 'Chikou', 'Kumo', 'TK Mom']);
    expect(impulse['showLabels'], isFalse);
    expect(p['volume'], isNull);
  });

  test('each oscillator gets its own pane, in the order added', () {
    IndicatorConfig d(IndicatorKind k, int id) =>
        IndicatorConfig.defaults(k, id, 0xFF2563EB);
    final p = ChartPayload.build(
      history: daily,
      start: 0,
      weekly: false,
      daily: daily,
      indicators: [
        d(IndicatorKind.macd, 1),
        d(IndicatorKind.rsi, 2),
        d(IndicatorKind.stoch, 3),
        d(IndicatorKind.ravi, 4),
        d(IndicatorKind.bbPercent, 5),
        d(IndicatorKind.squeeze, 6),
      ],
      key: '',
    );
    final panes = (p['panes']! as List).cast<Map<String, Object?>>();
    expect(
      [for (final x in panes) x['title']],
      [
        'MACD 12 26 9',
        'RSI 14',
        'Stoch 14 3 3',
        'RAVI 7 65',
        'BB %B 20 2',
        'Squeeze 20 2 1.5',
      ],
    );
    List<Map<String, Object?>> series(int i) =>
        (panes[i]['series']! as List).cast<Map<String, Object?>>();
    List<Map<String, Object?>> pts(Map<String, Object?> s) =>
        (s['points']! as List).cast<Map<String, Object?>>();

    // MACD: coloured histogram, the MACD line and the signal line.
    expect(
      [for (final s in series(0)) s['type']],
      ['histogram', 'line', 'line'],
    );
    expect(
      pts(series(0)[0]).last['color'],
      isIn([
        OscillatorInk.upStrong,
        OscillatorInk.upWeak,
        OscillatorInk.downWeak,
        OscillatorInk.downStrong,
      ]),
    );
    expect(pts(series(0)[1]), hasLength(daily.length - 25));
    expect(series(0)[2]['color'], OscillatorInk.signal);
    expect(panes[0]['decimals'], 3);

    // RSI: fixed 0-100 scale with 70/50/30 guides.
    expect(panes[1]['min'], 0);
    expect(panes[1]['max'], 100);
    expect(
      [for (final l in panes[1]['levels']! as List) (l as Map)['v']],
      [70, 50, 30],
    );
    expect(pts(series(1).single), hasLength(daily.length - 14));
    for (final x in pts(series(1).single)) {
      expect(x['v'], inInclusiveRange(0, 100));
    }

    // Squeeze: momentum bars plus a dot for each bar's state on zero.
    expect([for (final s in series(5)) s['type']], ['histogram', 'dots']);
    final dots = pts(series(5)[1]);
    expect(dots, hasLength(daily.length - 19));
    expect(dots.first['v'], 0);
    expect(
      dots.first['color'],
      isIn([
        OscillatorInk.squeezeOn,
        OscillatorInk.squeezeOff,
        OscillatorInk.squeezeNone,
      ]),
    );
    // Nothing runs past the last bar.
    expect(pts(series(5)[0]).last['t'], ChartPayload.day(daily.last.day));
    // The page draws a pane per oscillator.
    expect(
      File(ChartPage.appAsset).readAsStringSync(),
      contains('addOscillator(p, paneIndex'),
    );
  });

  test('overlays, more panes and candlestick pattern marks', () {
    IndicatorConfig d(IndicatorKind k, int id) =>
        IndicatorConfig.defaults(k, id, 0xFF2563EB);
    final p = ChartPayload.build(
      history: daily,
      start: 0,
      weekly: false,
      daily: daily,
      indicators: [
        for (final (i, k) in [
          IndicatorKind.wma,
          IndicatorKind.hma,
          IndicatorKind.keltner,
          IndicatorKind.donchian,
          IndicatorKind.psar,
          IndicatorKind.supertrend,
          IndicatorKind.roc,
          IndicatorKind.momentum,
          IndicatorKind.adx,
          IndicatorKind.williamsR,
          IndicatorKind.cci,
          IndicatorKind.awesome,
          IndicatorKind.stochRsi,
          IndicatorKind.obv,
          IndicatorKind.mfi,
          IndicatorKind.cmf,
          IndicatorKind.patterns,
        ].indexed)
          d(k, i + 1),
      ],
      key: '',
    );
    final lines = (p['lines']! as List).cast<Map<String, Object?>>();
    // WMA, HMA, 3 + 3 channel lines, SAR, SuperTrend.
    expect(lines, hasLength(10));
    expect((p['bands']! as List), hasLength(2));
    final sar = lines[8];
    expect(sar['dots'], isTrue);
    expect(
      ((sar['points']! as List).last as Map)['color'],
      isIn([OscillatorInk.upStrong, OscillatorInk.downStrong]),
    );
    final panes = (p['panes']! as List).cast<Map<String, Object?>>();
    expect(
      [for (final x in panes) x['title']],
      [
        'ROC 9',
        'Mom 10',
        'ADX 14',
        '%R 14',
        'CCI 20',
        'AO 5 34',
        'Stoch RSI 14 14 3 3',
        'OBV',
        'MFI 14',
        'CMF 20',
      ],
    );
    for (final m in (p['markers']! as List).cast<Map<String, Object?>>()) {
      expect(m['position'], isIn(['aboveBar', 'belowBar']));
      expect(m['shape'], isIn(['arrowUp', 'arrowDown', 'circle']));
      expect(m['text'], '');
    }
    expect(
      File(ChartPage.appAsset).readAsStringSync(),
      contains('LWC.createSeriesMarkers(candles, marks)'),
    );
  });
}
