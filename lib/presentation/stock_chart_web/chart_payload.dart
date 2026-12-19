import 'dart:math' as math;

import '../../domain/models/price_bar.dart';
import '../../domain/stocks/chart_indicator.dart';
import '../../domain/stocks/indicators.dart';
import '../../domain/stocks/market_profile.dart';

/// Ichimoku line colours on the white chart, as on TradingView.
abstract final class _Ichimoku {
  static const tenkan = '#2962FF';
  static const kijun = '#B71C1C';
  static const lagging = '#43A047';
  static const spanA = '#A5D6A7';
  static const spanB = '#EF9A9A';
  static const cloudUp = 'rgba(67,160,71,0.12)';
  static const cloudDown = 'rgba(244,67,54,0.12)';
}

/// What the TradingView (Lightweight Charts) page draws, as JSON for
/// `window.haliaChart.render` in `assets/stock_chart/halia_chart.js`.
///
/// Everything is computed here, in tested Dart: the bars, every indicator
/// line and the TPO profiles. The page only draws. Numbers are display-only
/// doubles; nothing here is money.
abstract final class ChartPayload {
  /// [history] is every bar at the chart's bar size (daily or weekly),
  /// oldest first, so the user can scroll back; the chart opens on the bars
  /// from `history[start]`. [daily] is the daily series the TPO profiles are
  /// built from. [key] changes when the chart should reset its zoom (a new
  /// range or bar size).
  static Map<String, Object?> build({
    required List<PriceBar> history,
    required int start,
    required bool weekly,
    required List<PriceBar> daily,
    required List<IndicatorConfig> indicators,
    required String key,
  }) {
    if (history.isEmpty) return {'bars': const <Object>[]};
    final times = [for (final b in history) day(b.day)];
    // Business days (or weeks) after the last bar, for the Ichimoku cloud.
    List<String> ahead(int n) {
      final out = <String>[];
      var d = history.last.day;
      while (out.length < n) {
        d = weekly
            ? DateTime(d.year, d.month, d.day + 7)
            : DateTime(d.year, d.month, d.day + 1);
        if (!weekly && d.weekday > DateTime.friday) continue;
        out.add(day(d));
      }
      return out;
    }

    var extra = 0;
    for (final c in indicators) {
      if (c.kind == IndicatorKind.ichimoku) {
        extra = math.max(extra, c.displacement);
      }
    }
    final allTimes = [...times, ...ahead(extra)];

    List<Map<String, Object>> points(List<double?> v) => [
      for (var i = 0; i < math.min(v.length, allTimes.length); i++)
        if (v[i] case final y? when y.isFinite) {'t': allTimes[i], 'v': y},
    ];

    var decimals = 2;
    for (final b in history.reversed.take(60)) {
      decimals = math.max(decimals, _decimals(b.close.toDouble()));
    }

    final lines = <Map<String, Object?>>[];
    final bands = <Map<String, Object?>>[];
    Map<String, Object?>? volume;
    Map<String, Object?>? tpo;
    Map<String, Object?>? impulse;
    var profiles = <Map<String, Object?>>[];
    final panes = <Map<String, Object?>>[];
    final markers = <Map<String, Object?>>[];
    final opens = [for (final b in history) b.open.toDouble()];
    final volumes = [for (final b in history) b.volume.toDouble()];
    final highs = [for (final b in history) b.high.toDouble()];
    final lows = [for (final b in history) b.low.toDouble()];
    final closes = [for (final b in history) b.close.toDouble()];

    // An oscillator's points on the bars (never ahead of the last bar),
    // each with its own colour when [colorOf] gives one.
    List<Map<String, Object>> barPoints(
      List<double?> v, [
      String? Function(int i)? colorOf,
    ]) => [
      for (var i = 0; i < math.min(v.length, times.length); i++)
        if (v[i] case final y? when y.isFinite)
          {'t': times[i], 'v': y, 'color': ?colorOf?.call(i)},
    ];
    Map<String, Object?> series(
      String type,
      List<Map<String, Object>> points, {
      String? color,
      double width = 1.2,
    }) => {'type': type, 'color': ?color, 'width': width, 'points': points};
    void pane(
      IndicatorConfig c,
      List<Map<String, Object?>> series, {
      List<double> levels = const [],
      double? min,
      double? max,
      int places = 2,
    }) => panes.add({
      'title': c.label,
      'decimals': places,
      'series': series,
      'levels': [
        for (final l in levels) {'v': l, 'color': OscillatorInk.level},
      ],
      'min': ?min,
      'max': ?max,
    });

    void line(
      List<double?> v,
      String color, {
      double width = 1.2,
      bool dashed = false,
      bool dots = false,
      String title = '',
      String? Function(int i)? colorOf,
    }) {
      final p = colorOf == null
          ? points(v)
          : [
              for (var i = 0; i < math.min(v.length, times.length); i++)
                if (v[i] case final y? when y.isFinite)
                  {'t': times[i], 'v': y, 'color': ?colorOf(i)},
            ];
      if (p.isEmpty) return;
      lines.add({
        'color': color,
        'width': width,
        'dashed': dashed,
        'dots': dots,
        'title': title,
        'points': p,
      });
    }

    void channel(
      ({List<double?> middle, List<double?> upper, List<double?> lower}) b,
      IndicatorConfig c,
    ) {
      bands.add({
        'upper': points(b.upper),
        'lower': points(b.lower),
        'color': css(c.color, alpha: 0.08),
      });
      line(b.upper, css(c.color), width: c.width);
      line(b.lower, css(c.color), width: c.width);
      line(b.middle, css(c.color), width: 1, dashed: true);
    }

    for (final c in indicators) {
      final color = css(c.color);
      switch (c.kind) {
        case IndicatorKind.sma:
          line(sma(source(history, c.source), c.length), color, width: c.width);
        case IndicatorKind.ema:
          line(ema(source(history, c.source), c.length), color, width: c.width);
        case IndicatorKind.bb:
          final b = bollinger(
            source(history, c.source),
            n: c.length,
            width: c.stdDev,
          );
          bands.add({
            'upper': points(b.upper),
            'lower': points(b.lower),
            'color': css(c.color, alpha: 0.08),
          });
          line(b.upper, color, width: c.width);
          line(b.lower, color, width: c.width);
          line(b.middle, color, width: 1, dashed: true);
        case IndicatorKind.ichimoku:
          final k = ichimoku(
            [for (final b in history) b.high.toDouble()],
            [for (final b in history) b.low.toDouble()],
            [for (final b in history) b.close.toDouble()],
            conversionPeriod: c.conversion,
            basePeriod: c.base,
            spanBPeriod: c.spanB,
            displacement: c.displacement,
          );
          bands.add({
            'upper': points(k.spanA),
            'lower': points(k.spanB),
            'color': _Ichimoku.cloudUp,
            'colorDown': _Ichimoku.cloudDown,
          });
          line(k.spanA, _Ichimoku.spanA, width: 0.8);
          line(k.spanB, _Ichimoku.spanB, width: 0.8);
          line(k.conversion, _Ichimoku.tenkan, width: c.width);
          line(k.base, _Ichimoku.kijun, width: c.width);
          line(k.lagging, _Ichimoku.lagging, width: 1);
        case IndicatorKind.volume:
          volume = {
            'ma': {
              'color': color,
              'width': c.width,
              'points': points(
                sma([for (final b in history) b.volume.toDouble()], c.length),
              ),
            },
          };
        case IndicatorKind.impulse:
          final rows = ichimokuImpulse(
            [for (final b in history) b.high.toDouble()],
            [for (final b in history) b.low.toDouble()],
            [for (final b in history) b.close.toDouble()],
            conversionPeriod: c.conversion,
            basePeriod: c.base,
            spanBPeriod: c.spanB,
            displacement: c.displacement,
          );
          impulse = {
            'up': ImpulseInk.up,
            'flat': ImpulseInk.flat,
            'down': ImpulseInk.down,
            'labels': ImpulseInk.labels,
            'showLabels': c.impulseLabels,
            // One entry per bar: the five rows, top to bottom (null where
            // there isn't enough history yet).
            'rows': [
              for (final (i, r) in rows.indexed)
                {
                  't': times[i],
                  'r': [r.tenkan, r.kijun, r.chikou, r.kumo, r.tk],
                },
            ],
          };
        case IndicatorKind.macd:
          final m = macd(closes, fast: c.fast, slow: c.slow, signal: c.signal);
          final h = m.histogram;
          pane(
            c,
            [
              series(
                'histogram',
                barPoints(h, (i) {
                  final v = h[i]!;
                  final rising = i > 0 && h[i - 1] != null && v > h[i - 1]!;
                  return v >= 0
                      ? (rising ? OscillatorInk.upStrong : OscillatorInk.upWeak)
                      : (rising
                            ? OscillatorInk.downWeak
                            : OscillatorInk.downStrong);
                }),
              ),
              series('line', barPoints(m.macd), color: color, width: c.width),
              series('line', barPoints(m.signal), color: OscillatorInk.signal),
            ],
            levels: const [0],
            places: decimals + 1,
          );
        case IndicatorKind.rsi:
          pane(
            c,
            [
              series(
                'line',
                barPoints(rsi(source(history, c.source), c.length)),
                color: color,
                width: c.width,
              ),
            ],
            levels: const [70, 50, 30],
            min: 0,
            max: 100,
          );
        case IndicatorKind.stoch:
          final st = stochastic(
            highs,
            lows,
            closes,
            n: c.length,
            smooth: c.smooth,
            signal: c.signal,
          );
          pane(
            c,
            [
              series('line', barPoints(st.k), color: color, width: c.width),
              series('line', barPoints(st.d), color: OscillatorInk.signal),
            ],
            levels: const [80, 50, 20],
            min: 0,
            max: 100,
          );
        case IndicatorKind.ravi:
          pane(
            c,
            [
              series(
                'line',
                barPoints(ravi(closes, fast: c.fast, slow: c.slow)),
                color: color,
                width: c.width,
              ),
            ],
            levels: const [3],
            min: 0,
          );
        case IndicatorKind.bbPercent:
          pane(
            c,
            [
              series(
                'line',
                barPoints(
                  bollingerPercentB(
                    source(history, c.source),
                    n: c.length,
                    width: c.stdDev,
                  ),
                ),
                color: color,
                width: c.width,
              ),
            ],
            levels: const [1, 0.5, 0],
          );
        case IndicatorKind.squeeze:
          final sq = squeeze(
            highs,
            lows,
            closes,
            n: c.length,
            bbWidth: c.stdDev,
            kcWidth: c.kcWidth,
          );
          final m = sq.momentum;
          pane(c, [
            series(
              'histogram',
              barPoints(m, (i) {
                final v = m[i]!;
                final prev = i > 0 ? m[i - 1] ?? 0 : 0;
                return v > 0
                    ? (v > prev
                          ? OscillatorInk.squeezeUpStrong
                          : OscillatorInk.squeezeUpWeak)
                    : (v < prev
                          ? OscillatorInk.squeezeDownStrong
                          : OscillatorInk.squeezeDownWeak);
              }),
            ),
            // The squeeze state as dots on the zero line.
            series(
              'dots',
              barPoints(
                [for (final st in sq.state) st == null ? null : 0.0],
                (i) => switch (sq.state[i]) {
                  SqueezeState.on => OscillatorInk.squeezeOn,
                  SqueezeState.off => OscillatorInk.squeezeOff,
                  _ => OscillatorInk.squeezeNone,
                },
              ),
              width: 2,
            ),
          ], places: decimals + 1);
        case IndicatorKind.wma:
          line(wma(source(history, c.source), c.length), color, width: c.width);
        case IndicatorKind.hma:
          line(hma(source(history, c.source), c.length), color, width: c.width);
        case IndicatorKind.keltner:
          channel(
            keltner(highs, lows, closes, n: c.length, width: c.kcWidth),
            c,
          );
        case IndicatorKind.donchian:
          channel(donchian(highs, lows, n: c.length), c);
        case IndicatorKind.psar:
          final sar = parabolicSar(
            highs,
            lows,
            step: c.step,
            maxStep: c.maxStep,
          );
          line(
            sar.value,
            color,
            width: 1.5,
            dots: true,
            colorOf: (i) => sar.up[i] == true
                ? OscillatorInk.upStrong
                : OscillatorInk.downStrong,
          );
        case IndicatorKind.supertrend:
          final st = superTrend(
            highs,
            lows,
            closes,
            n: c.length,
            factor: c.kcWidth,
          );
          line(
            st.value,
            color,
            width: c.width,
            colorOf: (i) => st.up[i] == true
                ? OscillatorInk.upStrong
                : OscillatorInk.downStrong,
          );
        case IndicatorKind.roc:
          pane(
            c,
            [
              series(
                'line',
                barPoints(rateOfChange(closes, c.length)),
                color: color,
                width: c.width,
              ),
            ],
            levels: const [0],
          );
        case IndicatorKind.momentum:
          pane(
            c,
            [
              series(
                'line',
                barPoints(momentum(closes, c.length)),
                color: color,
                width: c.width,
              ),
            ],
            levels: const [0],
            places: decimals,
          );
        case IndicatorKind.adx:
          final a = adx(highs, lows, closes, n: c.length);
          pane(
            c,
            [
              series('line', barPoints(a.adx), color: color, width: c.width),
              series('line', barPoints(a.plus), color: OscillatorInk.plusDi),
              series('line', barPoints(a.minus), color: OscillatorInk.minusDi),
            ],
            levels: const [25],
            min: 0,
          );
        case IndicatorKind.williamsR:
          pane(
            c,
            [
              series(
                'line',
                barPoints(williamsR(highs, lows, closes, c.length)),
                color: color,
                width: c.width,
              ),
            ],
            levels: const [-20, -50, -80],
            min: -100,
            max: 0,
          );
        case IndicatorKind.cci:
          pane(
            c,
            [
              series(
                'line',
                barPoints(cci(highs, lows, closes, c.length)),
                color: color,
                width: c.width,
              ),
            ],
            levels: const [100, 0, -100],
          );
        case IndicatorKind.awesome:
          final ao = awesome(highs, lows, fast: c.fast, slow: c.slow);
          pane(
            c,
            [
              series(
                'histogram',
                barPoints(
                  ao,
                  (i) => i > 0 && ao[i - 1] != null && ao[i]! < ao[i - 1]!
                      ? OscillatorInk.downStrong
                      : OscillatorInk.upStrong,
                ),
              ),
            ],
            levels: const [0],
            places: decimals + 1,
          );
        case IndicatorKind.stochRsi:
          final sr = stochRsi(
            closes,
            rsiLength: c.length,
            stochLength: c.fast,
            smooth: c.smooth,
            signal: c.signal,
          );
          pane(
            c,
            [
              series('line', barPoints(sr.k), color: color, width: c.width),
              series('line', barPoints(sr.d), color: OscillatorInk.signal),
            ],
            levels: const [80, 50, 20],
            min: 0,
            max: 100,
          );
        case IndicatorKind.obv:
          pane(c, [
            series(
              'line',
              barPoints(onBalanceVolume(closes, volumes)),
              color: color,
              width: c.width,
            ),
          ], places: 0);
        case IndicatorKind.mfi:
          pane(
            c,
            [
              series(
                'line',
                barPoints(
                  moneyFlowIndex(highs, lows, closes, volumes, c.length),
                ),
                color: color,
                width: c.width,
              ),
            ],
            levels: const [80, 50, 20],
            min: 0,
            max: 100,
          );
        case IndicatorKind.cmf:
          pane(
            c,
            [
              series(
                'line',
                barPoints(
                  chaikinMoneyFlow(highs, lows, closes, volumes, c.length),
                ),
                color: color,
                width: c.width,
              ),
            ],
            levels: const [0],
          );
        case IndicatorKind.patterns:
          for (final MapEntry(key: i, value: found) in candlePatterns(
            opens,
            highs,
            lows,
            closes,
          ).entries) {
            final bias = found.fold<int>(0, (s, p) => s + p.bias);
            markers.add({
              't': times[i],
              'position': bias < 0 ? 'aboveBar' : 'belowBar',
              'shape': bias > 0
                  ? 'arrowUp'
                  : bias < 0
                  ? 'arrowDown'
                  : 'circle',
              'color': bias > 0
                  ? OscillatorInk.upStrong
                  : bias < 0
                  ? OscillatorInk.downStrong
                  : OscillatorInk.level,
              'text': c.impulseLabels
                  ? found.map((p) => p.short).join(' ')
                  : '',
              'title': found.map((p) => p.title).join(', '),
            });
          }
        case IndicatorKind.tpo:
          // With weekly bars a profile spans the bars of the weeks its days
          // fall in; each weekly bar is dated on its week's first trading day.
          final weekBar = {
            for (final (i, b) in history.indexed)
              TpoPeriod.week.startOf(b.day): times[i],
          };
          String at(DateTime d) =>
              weekly ? weekBar[TpoPeriod.week.startOf(d)] ?? day(d) : day(d);
          profiles = [for (final p in profilesFor(daily, c)) profile(p, at)];
          tpo = {
            'mode': c.tpoStyle.name,
            'showVa': c.showLevels,
            'showPoc': c.showLevels,
            // Opaque colours under one opacity, so the setting means what
            // it says (0.30 is 0.30, not 0.30 times the colour's alpha).
            'outsideColor': css(c.outsideColor, alpha: 1),
            'insideColor': css(c.insideColor, alpha: 1),
            'pocColor': css(c.pocColor, alpha: 1),
            'vaFill': 'rgba(0,0,0,0.08)',
            'vahColor': '#65A30D',
            'pocLineColor': '#E11D48',
            'valColor': '#7C3AED',
            'opacity': c.tpoOpacity / 100,
            'width': 0.85,
          };
      }
    }

    return {
      'key': key,
      'weekly': weekly,
      'decimals': decimals,
      'from': times[start.clamp(0, times.length - 1)],
      'bars': [
        for (final (i, b) in history.indexed)
          {
            't': times[i],
            'o': b.open.toDouble(),
            'h': b.high.toDouble(),
            'l': b.low.toDouble(),
            'c': b.close.toDouble(),
            'v': b.volume,
          },
      ],
      'lines': lines,
      'bands': bands,
      'volume': volume,
      'profiles': profiles,
      'tpo': tpo,
      'impulse': impulse,
      'panes': panes,
      'markers': markers,
    };
  }

  /// The latest [IndicatorConfig.months] TPO profiles of [daily], oldest
  /// first, with the config's period, rows and value area.
  static List<MarketProfile> profilesFor(
    List<PriceBar> daily,
    IndicatorConfig c,
  ) {
    final starts = MarketProfile.periodsIn(daily, c.tpoPeriod);
    return [
      for (final s in starts.skip(math.max(0, starts.length - c.months)))
        ?MarketProfile.forPeriod(
          daily,
          s,
          c.tpoPeriod,
          ticksPerRow: c.rowTicks == 0 ? null : c.rowTicks,
          valueArea: c.valueArea / 100,
        ),
    ];
  }

  /// One profile for the page, from the bar time [at] gives its first day
  /// to the one it gives its last day.
  static Map<String, Object?> profile(
    MarketProfile p,
    String Function(DateTime day) at,
  ) {
    return {
      'from': at(p.days.first.day),
      'to': at(p.days.last.day),
      'rowSize': p.rowSize.toDouble(),
      'rows': [
        for (final r in p.rows) [r.low.toDouble(), r.letters.join()],
      ],
      'pocIndex': p.pocIndex,
      'vaLow': p.valueAreaLow,
      'vaHigh': p.valueAreaHigh,
      'poc': p.pocPrice.toDouble(),
      'vah': p.valueAreaHighPrice.toDouble(),
      'val': p.valueAreaLowPrice.toDouble(),
    };
  }

  /// `YYYY-MM-DD`, the business-day time Lightweight Charts takes.
  static String day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// 0xAARRGGBB as a CSS colour, optionally with another [alpha].
  static String css(int argb, {double? alpha}) {
    final a = alpha ?? ((argb >> 24) & 0xFF) / 255;
    return 'rgba(${(argb >> 16) & 0xFF},${(argb >> 8) & 0xFF},'
        '${argb & 0xFF},${a.toStringAsFixed(3)})';
  }

  static List<double> source(List<PriceBar> h, PriceSource s) => [
    for (final b in h)
      switch (s) {
        PriceSource.close => b.close.toDouble(),
        PriceSource.open => b.open.toDouble(),
        PriceSource.high => b.high.toDouble(),
        PriceSource.low => b.low.toDouble(),
        PriceSource.hl2 => (b.high.toDouble() + b.low.toDouble()) / 2,
        PriceSource.hlc3 =>
          (b.high.toDouble() + b.low.toDouble() + b.close.toDouble()) / 3,
        PriceSource.ohlc4 =>
          (b.open.toDouble() +
                  b.high.toDouble() +
                  b.low.toDouble() +
                  b.close.toDouble()) /
              4,
      },
  ];

  /// Decimals a PSE price needs (2 to 4).
  static int _decimals(double v) {
    for (var d = 2; d <= 4; d++) {
      final scaled = v * math.pow(10, d);
      if ((scaled - scaled.roundToDouble()).abs() < 1e-6) return d;
    }
    return 4;
  }
}

/// Colours and row names of the Ichimoku Impulse matrix, as in the Pine
/// Script it comes from.
abstract final class ImpulseInk {
  static const up = '#00E676';
  static const flat = '#2979FF';
  static const down = '#FF1744';
  static const labels = ['Tenkan', 'Kijun', 'Chikou', 'Kumo', 'TK Mom'];
}

/// Oscillator colours, as on TradingView (MACD) and in LazyBear's squeeze
/// momentum script.
abstract final class OscillatorInk {
  static const signal = '#FF6D00';
  static const level = '#9E9E9E';
  static const upStrong = '#26A69A';
  static const upWeak = '#B2DFDB';
  static const downWeak = '#FFCDD2';
  static const downStrong = '#FF5252';
  static const squeezeUpStrong = '#00E676';
  static const squeezeUpWeak = '#2E7D32';
  static const squeezeDownStrong = '#FF1744';
  static const squeezeDownWeak = '#8E0000';
  static const squeezeOn = '#000000';
  static const squeezeOff = '#9E9E9E';
  static const squeezeNone = '#2962FF';
  static const plusDi = '#26A69A';
  static const minusDi = '#FF5252';
}
