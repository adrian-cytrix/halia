import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/models/price_bar.dart';
import 'package:halia/domain/stocks/chart_indicator.dart';
import 'package:halia/domain/stocks/chart_market.dart';
import 'package:halia/domain/stocks/indicator_plots.dart';
import 'package:halia/domain/stocks/plot_style.dart';
import 'package:halia/domain/stocks/market_profile.dart';
import 'package:halia/domain/stocks/weekly_bars.dart';
import 'package:halia/presentation/stock_chart_web/chart_page.dart';
import 'package:halia/presentation/stock_chart_web/chart_payload.dart';
import 'package:halia/presentation/stock_chart_web/chart_readout.dart';

import '../../support/sample_bars.dart';

void main() {
  final daily = sampleBars(days: 300);

  test('bars, the opening range and the price decimals', () {
    final p = ChartPayload.build(
      history: daily,
      start: daily.length - 60,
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

  test('monthly bars: the Ichimoku cloud runs ahead a month a bar', () {
    final months = barsOf(daily, BarSize.month);
    final p = ChartPayload.build(
      history: months,
      start: 0,
      size: BarSize.month,
      indicators: [
        IndicatorConfig.defaults(
          IndicatorKind.ichimoku,
          1,
          0xFF2563EB,
        ).copyWith(conversion: 2, base: 3, spanB: 4, displacement: 3),
      ],
      key: '',
    );
    expect(p['step'], 'month');
    final last = BarSize.month.startOf(months.last.day);
    final times = {
      for (final l in p['lines']! as List)
        for (final pt in (l as Map)['points']! as List) (pt as Map)['t'],
    };
    expect(times, contains(ChartPayload.day(BarSize.month.next(last))));
  });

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
      profiles: ChartPayload.profilesFor(daily, tpo),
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
      size: BarSize.week,
      profiles: ChartPayload.profilesFor(
        daily,
        tpo.copyWith(tpoPeriod: TpoPeriod.week, months: 1),
      ),
      indicators: [tpo.copyWith(tpoPeriod: TpoPeriod.week, months: 1)],
      key: '',
    );
    final last = (w['profiles']! as List).single as Map;
    expect(last['from'], ChartPayload.day(weeks.last.day));
    expect(last['to'], ChartPayload.day(weeks.last.day));
  });

  test('hourly bars: local times, the cloud ahead, TPO over its days', () {
    final hours = [
      // From 09:00 UTC on 9 December to 13:00 on the 17th.
      for (var i = 0; i <= 8 * 24 + 4; i++)
        PriceBar(
          day: DateTime.utc(2026, 12, 9, 9 + i),
          open: daily.last.open,
          high: daily.last.high,
          low: daily.last.low,
          close: daily.last.close,
          volume: 5,
        ),
    ];
    const tpo = IndicatorConfig(
      id: 1,
      kind: IndicatorKind.tpo,
      tpoPeriod: TpoPeriod.week,
      months: 3,
    );
    final p = ChartPayload.build(
      history: hours,
      start: 0,
      size: BarSize.hour,
      profiles: ChartPayload.profilesFor(
        daily,
        tpo,
        candles: hours,
        market: ChartMarket.crypto,
      ),
      indicators: const [
        tpo,
        IndicatorConfig(id: 2, kind: IndicatorKind.ichimoku),
      ],
      key: '',
      market: ChartMarket.crypto,
      utcOffset: const Duration(hours: 8),
    );
    final bars = (p['bars']! as List).cast<Map<String, Object?>>();
    expect(bars.first['t'], '2026-12-09T17:00');
    expect(bars.last['t'], '2026-12-17T21:00');
    expect((p['seconds'], p['utcOffset'], p['step']), (3600, 480, 'hour'));
    final cloud = ((p['bands']! as List).single as Map)['upper']! as List;
    expect((cloud.last as Map)['t'], '2026-12-18T23:00');
    // The week before the bars start is left out; the one they start in
    // is drawn from the first bar, the next from its Monday, 00:00 UTC.
    final profiles = (p['profiles']! as List).cast<Map<String, Object?>>();
    expect(
      [for (final f in profiles) (f['from'], f['to'])],
      [
        ('2026-12-09T17:00', '2026-12-12T07:00'),
        ('2026-12-14T08:00', '2026-12-17T21:00'),
      ],
    );
    // The week they cover has a letter per hour, the other one per day.
    int letters(Map<String, Object?> f) => (f['rows']! as List)
        .map((r) => ((r as List)[1] as String).length)
        .reduce((a, b) => a > b ? a : b);
    expect(letters(profiles.first), lessThanOrEqualTo(7));
    expect(letters(profiles.last), 3 * 24 + 14);
    final readout = ChartReadout.build(
      hours,
      const [],
      size: BarSize.hour,
      utcOffset: const Duration(hours: 8),
    );
    expect(readout.indexAt('2026-12-09T19:00'), 2);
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
      indicators: [
        d(IndicatorKind.macd, 1),
        d(IndicatorKind.rsi, 2),
        d(IndicatorKind.stoch, 3),
        d(IndicatorKind.ravi, 4),
        d(IndicatorKind.bbPercent, 5),
        d(IndicatorKind.squeeze, 6),
        d(IndicatorKind.raviTk, 7),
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
        'RAVI TK/KL 9 26',
      ],
    );
    // RAVI TK/KL: signed columns from the 26th bar, coloured like Squeeze
    // Momentum (green above zero, red below), with the squeeze dots.
    final tk = (panes[6]['series']! as List).cast<Map<String, Object?>>();
    expect([for (final x in tk) x['type']], ['columns', 'circles']);
    final tkPts = (tk[0]['points']! as List).cast<Map<String, Object?>>();
    expect(tkPts, hasLength(daily.length - 25));
    for (final q in tkPts) {
      expect(
        q['color'],
        (q['v']! as num) >= 0
            ? isIn([OscillatorInk.squeezeUpStrong, OscillatorInk.squeezeUpWeak])
            : isIn([
                OscillatorInk.squeezeDownStrong,
                OscillatorInk.squeezeDownWeak,
              ]),
      );
    }
    expect(panes[6]['min'], isNull);
    expect(
      {for (final q in tkPts) q['color']}.difference({
        OscillatorInk.squeezeUpStrong,
        OscillatorInk.squeezeUpWeak,
        OscillatorInk.squeezeDownStrong,
        OscillatorInk.squeezeDownWeak,
      }),
      isEmpty,
    );
    final tkDots = (tk[1]['points']! as List).cast<Map<String, Object?>>();
    expect(tkDots.every((q) => q['v'] == 0), isTrue);
    expect(
      {for (final q in tkDots) q['color']}.difference({
        OscillatorInk.squeezeNarrow,
        OscillatorInk.squeezeNormal,
        OscillatorInk.squeezeWide,
        OscillatorInk.squeezeFired,
        OscillatorInk.squeezeNone,
      }),
      isEmpty,
    );
    List<Map<String, Object?>> series(int i) =>
        (panes[i]['series']! as List).cast<Map<String, Object?>>();
    List<Map<String, Object?>> pts(Map<String, Object?> s) =>
        (s['points']! as List).cast<Map<String, Object?>>();

    // MACD: coloured histogram, the MACD line and the signal line.
    expect([for (final s in series(0)) s['type']], ['columns', 'line', 'line']);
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
    expect(series(0)[2]['color'], ChartPayload.css(IndicatorPlots.signal));
    expect(panes[0]['decimals'], 3);

    // RSI: fixed 0-100 scale with 70/50/30 guides.
    expect(panes[1]['min'], 0);
    expect(panes[1]['max'], 100);
    expect(panes[1]['levels'], [70, 50, 30]);
    expect(
      [for (final l in panes[1]['lines']! as List) (l as Map)['v']],
      [70, 50, 30],
    );
    // The RSI and its 14-bar MA, with the 70-30 band filled.
    expect(series(1), hasLength(2));
    expect(pts(series(1)[0]), hasLength(daily.length - 14));
    expect(pts(series(1)[1]), hasLength(daily.length - 27));
    expect(panes[1]['fill'], containsPair('upper', 70.0));
    for (final x in pts(series(1)[0])) {
      expect(x['v'], inInclusiveRange(0, 100));
    }

    // Squeeze: momentum bars plus a dot for each bar's state on zero.
    expect([for (final s in series(5)) s['type']], ['columns', 'circles']);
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
    expect(sar['type'], 'circles');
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

  group('plot styles', () {
    Map<String, Object?> build(List<IndicatorConfig> indicators) =>
        ChartPayload.build(
          history: daily,
          start: 0,
          indicators: indicators,
          key: '',
        );
    final rsiConfig = IndicatorConfig.defaults(
      IndicatorKind.rsi,
      1,
      0xFF7E57C2,
    );

    test('defaults: the colour, width and solid line of each plot', () {
      final pane = ((build([rsiConfig])['panes']! as List).single as Map)
          .cast<String, Object?>();
      final rsiLine = (pane['series']! as List).first as Map;
      expect(rsiLine['type'], 'line');
      expect(rsiLine['dash'], 'solid');
      expect(rsiLine['color'], ChartPayload.css(0xFF7E57C2));
      expect(rsiLine['priceLine'], isFalse);
      expect(rsiLine['labels'], isTrue);
      expect(pane['decimals'], 2);
      final upper = (pane['lines']! as List).first as Map;
      expect(upper['dash'], 'dashed');
    });

    test('hidden plots, levels and fills are left out', () {
      final c = rsiConfig
          .withStyle('ma', const PlotStyle(visible: false))
          .withStyle('middleBand', const PlotStyle(visible: false))
          .withStyle('background', const PlotStyle(visible: false));
      final pane = (build([c])['panes']! as List).single as Map;
      expect(pane['series'], hasLength(1));
      expect(
        [for (final l in pane['lines']! as List) (l as Map)['v']],
        [70, 30],
      );
      // The scale still covers every level.
      expect(pane['levels'], [70, 50, 30]);
      expect(pane['fill'], isNull);
    });

    test('type, dash, width, price line, precision and labels', () {
      final c = rsiConfig
          .withStyle(
            'main',
            const PlotStyle(
              type: PlotType.step,
              dash: LineDash.dotted,
              width: 3,
              priceLine: true,
              color: 0xFF000000,
            ),
          )
          .copyWith(precision: 4, scaleLabels: false);
      final pane = (build([c])['panes']! as List).single as Map;
      final s = (pane['series']! as List).first as Map;
      expect(s['type'], 'step');
      expect(s['dash'], 'dotted');
      expect(s['width'], 3);
      expect(s['priceLine'], isTrue);
      expect(s['color'], ChartPayload.css(0xFF000000));
      expect(s['labels'], isFalse);
      expect(pane['decimals'], 4);
      expect(pane['labels'], isFalse);
    });

    test('a colour the user picks replaces per-bar colours', () {
      final macdConfig = IndicatorConfig.defaults(
        IndicatorKind.macd,
        1,
        0xFF2962FF,
      );
      List<Object?> colours(IndicatorConfig c) {
        final pane = (build([c])['panes']! as List).single as Map;
        final h = (pane['series']! as List).first as Map;
        return [for (final p in h['points']! as List) (p as Map)['color']];
      }

      expect(colours(macdConfig).whereType<String>(), isNotEmpty);
      final picked = macdConfig.withStyle(
        'histogram',
        const PlotStyle(color: 0xFF000000),
      );
      expect(colours(picked).whereType<String>(), isEmpty);
    });

    test('overlay lines and fills follow the style too', () {
      final bb = IndicatorConfig.defaults(IndicatorKind.bb, 1, 0xFF2563EB)
          .withStyle('basis', const PlotStyle(visible: false))
          .withStyle('upper', const PlotStyle(type: PlotType.area))
          .copyWith(precision: 3);
      final p = build([bb]);
      final lines = (p['lines']! as List).cast<Map<String, Object?>>();
      expect([for (final l in lines) l['type']], ['area', 'line']);
      expect(lines.first['decimals'], 3);
      expect(p['bands'], hasLength(1));
      final hidden = build([
        bb.withStyle('background', const PlotStyle(visible: false)),
      ]);
      expect(hidden['bands'], isEmpty);
    });

    test('volume bars can be hidden or given one colour', () {
      final v = IndicatorConfig.defaults(IndicatorKind.volume, 1, 0xFF2563EB);
      expect(build([v])['volume'], containsPair('bars', true));
      final grey =
          build([
                v.withStyle('volume', const PlotStyle(color: 0xFF888888)),
              ])['volume']!
              as Map;
      expect(grey['color'], ChartPayload.css(0xFF888888));
      final off =
          build([
                v.withStyle('volume', const PlotStyle(visible: false)),
              ])['volume']!
              as Map;
      expect(off['bars'], isFalse);
      expect(off['ma'], isNotNull);
    });
  });
}
