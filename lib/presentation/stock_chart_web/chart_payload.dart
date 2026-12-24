import 'dart:math' as math;

import '../../domain/models/price_bar.dart';
import '../../domain/stocks/chart_indicator.dart';
import '../../domain/stocks/chart_market.dart';
import '../../domain/stocks/indicator_plots.dart';
import '../../domain/stocks/indicators.dart';
import '../../domain/stocks/market_profile.dart';
import '../../domain/stocks/order_flow.dart';
import '../../domain/stocks/plot_style.dart';
import '../../domain/stocks/weekly_bars.dart';

/// The Ichimoku cloud's colour where span A is under span B.
abstract final class _Ichimoku {
  static const cloudDown = 'rgba(244,67,54,0.12)';
}

/// What the TradingView (Lightweight Charts) page draws, as JSON for
/// `window.haliaChart.render` in `assets/stock_chart/halia_chart.js`.
///
/// Everything is computed here, in tested Dart: the bars, every indicator
/// line and the TPO profiles. The page only draws. Numbers are display-only
/// doubles; nothing here is money.
abstract final class ChartPayload {
  /// [history] is every bar at the chart's bar [size] (see [BarSize]),
  /// oldest first, so the user can scroll back; the chart opens on the bars
  /// from `history[start]`. [profiles] are the TPO's, from [profilesFor].
  /// [key] changes when the chart should reset its zoom (a new
  /// range or bar size). [utcOffset] is how far the user's clock is ahead of
  /// UTC: bars shorter than a day are shown in local time. [lower] are the
  /// shorter candles that are here, for the footprint and cumulative delta.
  static Map<String, Object?> build({
    required List<PriceBar> history,
    required int start,
    BarSize size = BarSize.day,
    List<MarketProfile> profiles = const [],
    required List<IndicatorConfig> indicators,
    required String key,
    String title = '',
    ChartMarket market = ChartMarket.pse,
    Duration utcOffset = Duration.zero,
    Map<BarSize, List<PriceBar>> lower = const {},
  }) {
    if (history.isEmpty) return {'bars': const <Object>[]};
    String timeOf(DateTime d) => time(d, size, utcOffset);
    final times = [for (final b in history) timeOf(b.day)];
    // Business days (or weeks, months, quarters) after the last bar, for
    // the Ichimoku cloud.
    List<String> ahead(int n) {
      final out = <String>[];
      var d = size.intraday ? history.last.day : size.startOf(history.last.day);
      while (out.length < n) {
        d = size.next(d);
        if (size == BarSize.day &&
            !market.tradesDaily &&
            d.weekday > DateTime.friday) {
          continue;
        }
        out.add(timeOf(d));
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

    var decimals = 2;
    for (final b in history.reversed.take(60)) {
      decimals = math.max(
        decimals,
        _decimals(b.close.toDouble(), market.maxDecimals),
      );
    }

    final lines = <Map<String, Object?>>[];
    final bands = <Map<String, Object?>>[];
    Map<String, Object?>? volume;
    Map<String, Object?>? tpo;
    Map<String, Object?>? impulse;
    Map<String, Object?>? footprint;
    var tpoProfiles = <Map<String, Object?>>[];
    final panes = <Map<String, Object?>>[];
    final markers = <Map<String, Object?>>[];
    final opens = [for (final b in history) b.open.toDouble()];
    final volumes = [for (final b in history) b.volume.toDouble()];
    final highs = [for (final b in history) b.high.toDouble()];
    final lows = [for (final b in history) b.low.toDouble()];
    final closes = [for (final b in history) b.close.toDouble()];

    // Values on [ts] as points, each with its own colour when [colorOf]
    // gives one.
    List<Map<String, Object>> pts(
      List<double?> v,
      List<String> ts, [
      String? Function(int i)? colorOf,
    ]) => [
      for (var i = 0; i < math.min(v.length, ts.length); i++)
        if (v[i] case final y? when y.isFinite)
          {'t': ts[i], 'v': y, 'color': ?colorOf?.call(i)},
    ];

    // One plot of [c] drawn with the user's style (type, colour, width,
    // dash, price line), or null when it is hidden or has no values.
    // Per-bar colours give way to a colour the user picked.
    Map<String, Object?>? plot(
      IndicatorConfig c,
      String id,
      List<double?> v,
      List<String> ts, {
      String? Function(int i)? colorOf,
    }) {
      final look = IndicatorPlots.look(c, id);
      if (look == null || !look.visible) return null;
      final p = pts(v, ts, look.customColor ? null : colorOf);
      if (p.isEmpty) return null;
      return {
        'type': look.type.name,
        'color': css(look.color),
        'width': look.width,
        'dash': look.dash.name,
        'priceLine': look.priceLine,
        'labels': c.scaleLabels,
        'points': p,
      };
    }

    // Decimals of [c]'s values: the user's precision, else [fallback].
    // The chart library's price scale misprints values past 10 decimals.
    int places(IndicatorConfig c, int fallback) =>
        c.precision >= 0 ? c.precision : math.min(fallback, 10);

    // An overlay plot on the candles.
    void line(
      IndicatorConfig c,
      String id,
      List<double?> v, {
      String? Function(int i)? colorOf,
    }) {
      final s = plot(c, id, v, allTimes, colorOf: colorOf);
      if (s == null) return;
      lines.add({...s, 'decimals': places(c, decimals)});
    }

    // A fill between two overlay lines, in the colour of [c]'s fill plot.
    void fill(
      IndicatorConfig c,
      String id,
      List<double?> upper,
      List<double?> lower, {
      String? colorDown,
    }) {
      final look = IndicatorPlots.look(c, id);
      if (look == null || !look.visible) return;
      bands.add({
        'upper': pts(upper, allTimes),
        'lower': pts(lower, allTimes),
        'color': fillCss(look.color),
        'colorDown': ?(look.customColor ? null : colorDown),
      });
    }

    void channel(
      ({List<double?> middle, List<double?> upper, List<double?> lower}) b,
      IndicatorConfig c,
    ) {
      fill(c, 'background', b.upper, b.lower);
      line(c, 'upper', b.upper);
      line(c, 'lower', b.lower);
      line(c, 'basis', b.middle);
    }

    // An oscillator in its own pane: [values] by plot id, drawn in the
    // Style tab's order, with its levels and the fill between the upper and
    // lower bands.
    void pane(
      IndicatorConfig c,
      Map<String, List<double?>> values, {
      Map<String, String? Function(int i)> colors = const {},
      double? min,
      double? max,
      int decimals = 2,
    }) {
      final defs = IndicatorPlots.of(c);
      final series = [
        for (final d in defs)
          if (d.role == PlotRole.series && values.containsKey(d.id))
            ?plot(c, d.id, values[d.id]!, times, colorOf: colors[d.id]),
      ];
      final levels = <Map<String, Object?>>[];
      for (final d in defs.where((d) => d.role == PlotRole.level)) {
        final look = d.look(c.styles[d.id]);
        if (!look.visible) continue;
        levels.add({
          'v': d.level,
          'color': css(look.color),
          'width': look.width,
          'dash': look.dash.name,
        });
      }
      Map<String, Object?>? band;
      final fillDef = defs.where((d) => d.role == PlotRole.fill).firstOrNull;
      final hi = defs.where((d) => d.id == 'upperBand').firstOrNull?.level;
      final lo = defs.where((d) => d.id == 'lowerBand').firstOrNull?.level;
      if (fillDef != null && hi != null && lo != null) {
        final look = fillDef.look(c.styles[fillDef.id]);
        if (look.visible) {
          band = {'upper': hi, 'lower': lo, 'color': fillCss(look.color)};
        }
      }
      panes.add({
        'title': c.label,
        'decimals': places(c, decimals),
        'labels': c.scaleLabels,
        'series': series,
        'levels': [
          for (final d in defs.where((d) => d.role == PlotRole.level)) d.level!,
        ],
        'lines': levels,
        'fill': band,
        'min': ?min,
        'max': ?max,
      });
    }

    for (final c in indicators) {
      switch (c.kind) {
        case IndicatorKind.sma:
          line(c, 'main', sma(source(history, c.source), c.length));
        case IndicatorKind.ema:
          line(c, 'main', ema(source(history, c.source), c.length));
        case IndicatorKind.wma:
          line(c, 'main', wma(source(history, c.source), c.length));
        case IndicatorKind.hma:
          line(c, 'main', hma(source(history, c.source), c.length));
        case IndicatorKind.bb:
          channel(
            bollinger(source(history, c.source), n: c.length, width: c.stdDev),
            c,
          );
        case IndicatorKind.keltner:
          channel(
            keltner(highs, lows, closes, n: c.length, width: c.kcWidth),
            c,
          );
        case IndicatorKind.donchian:
          channel(donchian(highs, lows, n: c.length), c);
        case IndicatorKind.ichimoku:
          final k = ichimoku(
            highs,
            lows,
            closes,
            conversionPeriod: c.conversion,
            basePeriod: c.base,
            spanBPeriod: c.spanB,
            displacement: c.displacement,
          );
          fill(c, 'cloud', k.spanA, k.spanB, colorDown: _Ichimoku.cloudDown);
          line(c, 'spanA', k.spanA);
          line(c, 'spanB', k.spanB);
          line(c, 'tenkan', k.conversion);
          line(c, 'kijun', k.base);
          line(c, 'lagging', k.lagging);
        case IndicatorKind.volume:
          final bars = IndicatorPlots.look(c, 'volume')!;
          volume = {
            'bars': bars.visible,
            'color': ?(bars.customColor ? css(bars.color) : null),
            'ma': plot(c, 'ma', sma(volumes, c.length), allTimes),
          };
        case IndicatorKind.impulse:
          final rows = ichimokuImpulse(
            highs,
            lows,
            closes,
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
            {'histogram': h, 'macd': m.macd, 'signal': m.signal},
            colors: {
              'histogram': (i) {
                final v = h[i]!;
                final rising = i > 0 && h[i - 1] != null && v > h[i - 1]!;
                return v >= 0
                    ? (rising ? OscillatorInk.upStrong : OscillatorInk.upWeak)
                    : (rising
                          ? OscillatorInk.downWeak
                          : OscillatorInk.downStrong);
              },
            },
            decimals: decimals + 1,
          );
        case IndicatorKind.rsi:
          final r = rsi(source(history, c.source), c.length);
          pane(
            c,
            {'main': r, 'ma': smaOfDefined(r, c.signal)},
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
          pane(c, {'main': st.k, 'd': st.d}, min: 0, max: 100);
        case IndicatorKind.ravi || IndicatorKind.raviTk:
          // Coloured like Squeeze Momentum: green above the slow line, red
          // below, bright while the gap widens; squeeze dots on zero. Both
          // are signed: below zero while the fast line is under the slow.
          final tk = c.kind == IndicatorKind.raviTk;
          final r = tk
              ? raviTenkanKijun(highs, lows, tenkan: c.fast, kijun: c.slow)
              : ravi(closes, fast: c.fast, slow: c.slow);
          final levels = squeezePro(
            highs,
            lows,
            closes,
            n: c.length,
            bbWidth: c.stdDev,
          );
          pane(
            c,
            {
              'main': r,
              'state': [for (final l in levels) l == null ? null : 0.0],
            },
            colors: {
              'main': (i) {
                final v = r[i]!;
                final prev = i > 0 ? r[i - 1] ?? v : v;
                final above = v >= 0;
                // Widening: further from zero than the bar before.
                final wider = v.abs() > prev.abs();
                return above
                    ? (wider
                          ? OscillatorInk.squeezeUpStrong
                          : OscillatorInk.squeezeUpWeak)
                    : (wider
                          ? OscillatorInk.squeezeDownStrong
                          : OscillatorInk.squeezeDownWeak);
              },
              // Squeeze Pro dots: yellow, red, orange by how tight the
              // squeeze is, green once it fires, blue otherwise.
              'state': (i) => switch (levels[i]) {
                SqueezeLevel.narrow => OscillatorInk.squeezeNarrow,
                SqueezeLevel.normal => OscillatorInk.squeezeNormal,
                SqueezeLevel.wide => OscillatorInk.squeezeWide,
                SqueezeLevel.fired => OscillatorInk.squeezeFired,
                _ => OscillatorInk.squeezeNone,
              },
            },
          );
        case IndicatorKind.bbPercent:
          pane(c, {
            'main': bollingerPercentB(
              source(history, c.source),
              n: c.length,
              width: c.stdDev,
            ),
          });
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
          pane(
            c,
            {
              'momentum': m,
              // The squeeze state as dots on the zero line.
              'state': [for (final st in sq.state) st == null ? null : 0.0],
            },
            colors: {
              'momentum': (i) {
                final v = m[i]!;
                final prev = i > 0 ? m[i - 1] ?? 0 : 0;
                return v > 0
                    ? (v > prev
                          ? OscillatorInk.squeezeUpStrong
                          : OscillatorInk.squeezeUpWeak)
                    : (v < prev
                          ? OscillatorInk.squeezeDownStrong
                          : OscillatorInk.squeezeDownWeak);
              },
              'state': (i) => switch (sq.state[i]) {
                SqueezeState.on => OscillatorInk.squeezeOn,
                SqueezeState.off => OscillatorInk.squeezeOff,
                _ => OscillatorInk.squeezeNone,
              },
            },
            decimals: decimals + 1,
          );
        case IndicatorKind.psar:
          final sar = parabolicSar(
            highs,
            lows,
            step: c.step,
            maxStep: c.maxStep,
          );
          line(
            c,
            'sar',
            sar.value,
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
            c,
            'trend',
            st.value,
            colorOf: (i) => st.up[i] == true
                ? OscillatorInk.upStrong
                : OscillatorInk.downStrong,
          );
        case IndicatorKind.roc:
          pane(c, {'main': rateOfChange(closes, c.length)});
        case IndicatorKind.momentum:
          pane(c, {'main': momentum(closes, c.length)}, decimals: decimals);
        case IndicatorKind.adx:
          final a = adx(highs, lows, closes, n: c.length);
          pane(c, {'main': a.adx, 'plus': a.plus, 'minus': a.minus}, min: 0);
        case IndicatorKind.williamsR:
          pane(
            c,
            {'main': williamsR(highs, lows, closes, c.length)},
            min: -100,
            max: 0,
          );
        case IndicatorKind.cci:
          pane(c, {'main': cci(highs, lows, closes, c.length)});
        case IndicatorKind.awesome:
          final ao = awesome(highs, lows, fast: c.fast, slow: c.slow);
          pane(
            c,
            {'main': ao},
            colors: {
              'main': (i) => i > 0 && ao[i - 1] != null && ao[i]! < ao[i - 1]!
                  ? OscillatorInk.downStrong
                  : OscillatorInk.upStrong,
            },
            decimals: decimals + 1,
          );
        case IndicatorKind.stochRsi:
          final sr = stochRsi(
            closes,
            rsiLength: c.length,
            stochLength: c.fast,
            smooth: c.smooth,
            signal: c.signal,
          );
          pane(c, {'main': sr.k, 'd': sr.d}, min: 0, max: 100);
        case IndicatorKind.obv:
          pane(c, {'main': onBalanceVolume(closes, volumes)}, decimals: 0);
        case IndicatorKind.mfi:
          pane(
            c,
            {'main': moneyFlowIndex(highs, lows, closes, volumes, c.length)},
            min: 0,
            max: 100,
          );
        case IndicatorKind.cmf:
          pane(c, {
            'main': chaikinMoneyFlow(highs, lows, closes, volumes, c.length),
          });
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
        case IndicatorKind.cvd:
          final delta = cumulativeDelta(
            history,
            flowOf(c, history, size, lower, market) ??
                List.filled(history.length, null),
            c.deltaReset,
          );
          final most = delta.fold<double>(
            0,
            (m, v) => math.max(m, v?.abs() ?? 0),
          );
          pane(c, {'main': delta}, decimals: _volumeDecimals(most));
        case IndicatorKind.footprint:
          // The Time chart has no candles to draw it on.
          final parts = size == BarSize.line
              ? null
              : flowOf(c, history, size, lower, market);
          if (parts == null || parts.every((p) => p == null)) break;
          final f = _footprint(c, history, parts, market);
          footprint = {
            // The page zooms in when this changes, not on every update.
            'key': '$title-${c.id}',
            'rowSize': f.rowSize,
            'buyColor': css(c.insideColor, alpha: 1),
            'sellColor': css(c.outsideColor, alpha: 1),
            'poc': c.showLevels,
            'bars': [
              for (final (i, b) in f.bars.indexed)
                if (b != null)
                  {
                    't': times[i],
                    'first': b.first,
                    's': [for (final v in b.sells) _short(v)],
                    'b': [for (final v in b.buys) _short(v)],
                    'poc': b.poc,
                    'si': b.sellImbalances,
                    'bi': b.buyImbalances,
                    'delta': _short(b.delta),
                    'vol': _short(b.volume),
                  },
            ],
          };
        case IndicatorKind.tpo:
          // With weekly (monthly, quarterly) bars a profile spans the bars
          // of the periods its days fall in; each bar is dated on its
          // period's first trading day. With bars shorter than a day it
          // spans every bar of its days, as far back as the bars go.
          final barOf = {
            for (final (i, b) in history.indexed) size.startOf(b.day): times[i],
          };
          String at(DateTime d) =>
              size == BarSize.day ? day(d) : barOf[size.startOf(d)] ?? day(d);
          final firstOf = <DateTime, String>{};
          final lastOf = <DateTime, String>{};
          if (size.intraday) {
            for (final (i, b) in history.indexed) {
              final d = size.startOf(b.day);
              firstOf.putIfAbsent(d, () => times[i]);
              lastOf[d] = times[i];
            }
          }
          tpoProfiles = [
            for (final p in profiles)
              if (!size.intraday)
                profile(p, at(p.days.first.day), at(p.days.last.day))
              else if ([
                    for (final b in p.days)
                      if (size.startOf(b.day) case final d
                          when firstOf.containsKey(d))
                        d,
                  ]
                  case [final first, ...] && [..., final last])
                profile(p, firstOf[first]!, lastOf[last]!),
          ];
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
      // For the snapshot's header: the stock and timeframe, and what is
      // drawn over the candles, each in its own colour.
      'title': title,
      'legend': [
        for (final c in indicators)
          if (!c.kind.oscillator && c.kind != IndicatorKind.impulse)
            {'text': c.label, 'color': css(IndicatorPlots.mainColor(c))},
      ],
      'weekly': size == BarSize.week,
      'step': size.name,
      // Seconds a bar covers, when shorter than a day; its times are then
      // 'YYYY-MM-DDTHH:MM' on the user's clock, with ':SS' on 1-second bars.
      'seconds': size.seconds,
      // The closes as a line instead of candles.
      'line': size == BarSize.line,
      'utcOffset': utcOffset.inMinutes,
      // Whether the drawings' Visibility tab offers hourly timeframes.
      'intraday': market.intraday,
      // Bars on weekends too, so dates past the last bar count them.
      'tradesDaily': market.tradesDaily,
      'decimals': decimals,
      'from': times[start.clamp(0, times.length - 1)],
      'bars': [for (final (i, b) in history.indexed) _bar(b, times[i])],
      'lines': lines,
      'bands': bands,
      'volume': volume,
      'profiles': tpoProfiles,
      'tpo': tpo,
      'impulse': impulse,
      'footprint': footprint,
      'panes': panes,
      'markers': markers,
    };
  }

  /// The shorter candles inside each bar for [c]; null while they aren't in
  /// [lower], or when there are none for this timeframe.
  static List<List<SidedBar>?>? flowOf(
    IndicatorConfig c,
    List<PriceBar> history,
    BarSize size,
    Map<BarSize, List<PriceBar>> lower,
    ChartMarket market,
  ) {
    final from = lowerSizeFor(size, market, c.lower);
    final bars = lower[from];
    return from == null || bars == null
        ? null
        : partsOf(history, size, bars, from);
  }

  static Footprint _footprint(
    IndicatorConfig c,
    List<PriceBar> history,
    List<List<SidedBar>?> parts,
    ChartMarket market,
  ) => Footprint.build(
    history,
    parts,
    market,
    ticksPerRow: c.rowTicks,
    imbalance: c.imbalance / 100,
  );

  /// Four digits are all a footprint shows.
  static double _short(double v) =>
      v == 0 ? 0 : double.parse(v.toStringAsPrecision(4));

  /// Decimals for volumes up to [most]: coins trade in fractions.
  static int _volumeDecimals(double most) => most >= 1000
      ? 0
      : most >= 10
      ? 2
      : 4;

  static Map<String, Object?> _bar(PriceBar b, String time) => {
    't': time,
    'o': b.open.toDouble(),
    'h': b.high.toDouble(),
    'l': b.low.toDouble(),
    'c': b.close.toDouble(),
    'v': b.volume,
  };

  /// The last candle's live value, and any newer ones, for
  /// `window.haliaChart.tick`.
  static List<Map<String, Object?>> tick(
    List<PriceBar> tail,
    BarSize size,
    Duration utcOffset,
  ) => [for (final b in tail) _bar(b, time(b.day, size, utcOffset))];

  /// The latest [IndicatorConfig.months] TPO profiles of [daily], oldest
  /// first, with the config's period, rows and value area.
  static List<MarketProfile> profilesFor(
    List<PriceBar> daily,
    IndicatorConfig c, {
    List<PriceBar> candles = const [],
    ChartMarket market = ChartMarket.pse,
  }) => MarketProfile.latest(
    daily,
    c.tpoPeriod,
    count: c.months,
    candles: candles,
    ticksPerRow: c.rowTicks == 0 ? null : c.rowTicks,
    valueArea: c.valueArea / 100,
    market: market,
  );

  /// One profile for the page, over the bars at times [from] to [to].
  static Map<String, Object?> profile(MarketProfile p, String from, String to) {
    return {
      'from': from,
      'to': to,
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

  /// The page's time for a bar of [size] dated [d]: its day, or for bars
  /// shorter than a day `YYYY-MM-DDTHH:MM` (and `:SS` on 1-second bars),
  /// [utcOffset] ahead of UTC. One
  /// offset for every bar, so a daylight saving change never repeats an
  /// hour.
  static String time(DateTime d, BarSize size, Duration utcOffset) =>
      size.intraday
      ? d
            .toUtc()
            .add(utcOffset)
            .toIso8601String()
            .substring(0, size == BarSize.second ? 19 : 16)
      : day(d);

  /// `YYYY-MM-DD`, the business-day time Lightweight Charts takes.
  static String day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// A fill colour: [argb] as it is when it is already see-through, else
  /// at 10% so the lines under it still show.
  static String fillCss(int argb) =>
      css(argb, alpha: (argb >> 24) & 0xFF == 0xFF ? 0.1 : null);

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

  /// Decimals a price needs: 2 up to [most].
  static int _decimals(double v, int most) {
    for (var d = 2; d <= most; d++) {
      final scaled = v * math.pow(10, d);
      if ((scaled - scaled.roundToDouble()).abs() < 1e-6) return d;
    }
    return most;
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

  /// Squeeze Pro dots (on RAVI): most, normal and least compressed, and
  /// fired.
  static const squeezeNarrow = '#FFEB3B';
  static const squeezeNormal = '#FF5252';
  static const squeezeWide = '#FF9800';
  static const squeezeFired = '#00E676';
  static const plusDi = '#26A69A';
  static const minusDi = '#FF5252';
}
