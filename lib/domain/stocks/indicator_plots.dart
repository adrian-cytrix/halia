import 'chart_indicator.dart';
import 'plot_style.dart';

/// The plots each indicator draws, with their default looks: what the
/// Style tab lists and the chart draws. Colours are 0xAARRGGBB.
abstract final class IndicatorPlots {
  static const signal = 0xFFFF6D00;
  static const level = 0xFF9E9E9E;
  static const up = 0xFF26A69A;
  static const upWeak = 0xFFB2DFDB;
  static const downWeak = 0xFFFFCDD2;
  static const down = 0xFFFF5252;
  static const rsiMa = 0xFFFDD835;

  /// The plots of [c], in the Style tab's order, with its levels where the
  /// user put them.
  static List<PlotDef> of(IndicatorConfig c) {
    final main = c.color;
    PlotDef lvl(String id, String name, double v) => PlotDef(
      id,
      name,
      color: level,
      role: PlotRole.level,
      dash: LineDash.dashed,
      width: 1,
      level: c.styles[id]?.level ?? v,
    );
    PlotDef fill(String name, int color) =>
        PlotDef('background', name, color: color, role: PlotRole.fill);
    final translucent = (main & 0x00FFFFFF) | 0x1A000000;
    List<PlotDef> bands(String upper, String lower, String basis) => [
      PlotDef('basis', basis, color: main, dash: LineDash.dashed, width: 1),
      PlotDef('upper', upper, color: main, width: c.width),
      PlotDef('lower', lower, color: main, width: c.width),
      fill('Background', (main & 0x00FFFFFF) | 0x14000000),
    ];
    List<PlotDef> bounded(
      String name,
      double hi,
      double mid,
      double lo, {
      List<PlotDef> extra = const [],
    }) => [
      PlotDef('main', name, color: main, width: c.width),
      ...extra,
      lvl('upperBand', 'Upper band', hi),
      lvl('middleBand', 'Middle band', mid),
      lvl('lowerBand', 'Lower band', lo),
      fill('Background fill', translucent),
    ];

    return switch (c.kind) {
      IndicatorKind.sma ||
      IndicatorKind.ema ||
      IndicatorKind.wma ||
      IndicatorKind.hma => [
        PlotDef('main', c.kind.short, color: main, width: c.width),
      ],
      IndicatorKind.bb => bands('Upper', 'Lower', 'Basis'),
      IndicatorKind.keltner => bands('Upper', 'Lower', 'Basis'),
      IndicatorKind.donchian => bands('Upper', 'Lower', 'Basis'),
      IndicatorKind.ichimoku => [
        PlotDef('tenkan', 'Conversion line', color: 0xFF2962FF, width: c.width),
        PlotDef('kijun', 'Base line', color: 0xFFB71C1C, width: c.width),
        const PlotDef('lagging', 'Lagging span', color: 0xFF43A047, width: 1),
        const PlotDef('spanA', 'Leading span A', color: 0xFFA5D6A7, width: 0.8),
        const PlotDef('spanB', 'Leading span B', color: 0xFFEF9A9A, width: 0.8),
        const PlotDef('cloud', 'Cloud', color: 0x1F43A047, role: PlotRole.fill),
      ],
      IndicatorKind.volume => [
        const PlotDef(
          'volume',
          'Volume',
          color: 0x736B7280,
          type: PlotType.histogram,
          perBarColors: true,
        ),
        PlotDef('ma', 'Volume MA', color: main, width: c.width),
      ],
      IndicatorKind.psar => [
        PlotDef(
          'sar',
          'SAR',
          color: main,
          type: PlotType.circles,
          width: 1.5,
          perBarColors: true,
        ),
      ],
      IndicatorKind.supertrend => [
        PlotDef(
          'trend',
          'SuperTrend',
          color: main,
          width: c.width,
          perBarColors: true,
        ),
      ],
      IndicatorKind.macd => [
        const PlotDef(
          'histogram',
          'Histogram',
          color: up,
          type: PlotType.columns,
          perBarColors: true,
        ),
        PlotDef('macd', 'MACD', color: main, width: c.width),
        const PlotDef('signal', 'Signal line', color: signal),
        lvl('zero', 'Zero line', 0),
      ],
      IndicatorKind.rsi => bounded(
        'RSI',
        70,
        50,
        30,
        extra: [const PlotDef('ma', 'RSI-based MA', color: rsiMa)],
      ),
      IndicatorKind.stoch => bounded(
        '%K',
        80,
        50,
        20,
        extra: [const PlotDef('d', '%D', color: signal)],
      ),
      IndicatorKind.stochRsi => bounded(
        '%K',
        80,
        50,
        20,
        extra: [const PlotDef('d', '%D', color: signal)],
      ),
      IndicatorKind.williamsR => bounded('%R', -20, -50, -80),
      IndicatorKind.mfi => bounded('MF', 80, 50, 20),
      IndicatorKind.bbPercent => bounded('%B', 1, 0.5, 0),
      IndicatorKind.cci => bounded('CCI', 100, 0, -100),
      IndicatorKind.ravi || IndicatorKind.raviTk => [
        PlotDef(
          'main',
          'RAVI',
          color: main,
          type: PlotType.columns,
          width: c.width,
          perBarColors: true,
        ),
        const PlotDef(
          'state',
          'Squeeze dots',
          color: 0xFF000000,
          type: PlotType.circles,
          width: 2,
          perBarColors: true,
        ),
        lvl('threshold', 'Trend threshold', 1),
        lvl('thresholdDown', 'Downtrend threshold', -1),
      ],
      IndicatorKind.adx => [
        PlotDef('main', 'ADX', color: main, width: c.width),
        const PlotDef('plus', '+DI', color: up),
        const PlotDef('minus', '−DI', color: down),
        lvl('threshold', 'Trend threshold', 25),
      ],
      IndicatorKind.roc || IndicatorKind.momentum || IndicatorKind.cmf => [
        PlotDef('main', c.kind.short, color: main, width: c.width),
        lvl('zero', 'Zero line', 0),
      ],
      IndicatorKind.obv => [
        PlotDef('main', 'OBV', color: main, width: c.width),
      ],
      IndicatorKind.awesome => [
        const PlotDef(
          'main',
          'AO',
          color: up,
          type: PlotType.columns,
          perBarColors: true,
        ),
        lvl('zero', 'Zero line', 0),
      ],
      IndicatorKind.squeeze => [
        const PlotDef(
          'momentum',
          'Momentum',
          color: 0xFF00E676,
          type: PlotType.columns,
          perBarColors: true,
        ),
        const PlotDef(
          'state',
          'Squeeze dots',
          color: 0xFF000000,
          type: PlotType.circles,
          width: 2,
          perBarColors: true,
        ),
      ],
      IndicatorKind.cvd => [
        PlotDef('main', 'Cumulative delta', color: main, width: c.width),
        // A line that never starts over can be far from zero, which would
        // flatten it.
        if (c.deltaReset != DeltaReset.never) lvl('zero', 'Zero line', 0),
      ],
      IndicatorKind.impulse ||
      IndicatorKind.tpo ||
      IndicatorKind.footprint ||
      IndicatorKind.patterns => const [],
    };
  }

  /// The colour of [c]'s own line (the one in [IndicatorConfig.color])
  /// after the user's style: what the legend shows for it.
  static int mainColor(IndicatorConfig c) {
    for (final p in of(c)) {
      if (p.role == PlotRole.series && p.color == c.color) {
        return p.look(c.styles[p.id]).color;
      }
    }
    return c.color;
  }

  /// [id]'s plot of [c] with the user's style; null if [c] has no such plot.
  static PlotLook? look(IndicatorConfig c, String id) {
    for (final p in of(c)) {
      if (p.id == id) return p.look(c.styles[id]);
    }
    return null;
  }
}
