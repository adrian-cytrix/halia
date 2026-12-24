import 'package:equatable/equatable.dart';

import 'indicator_plots.dart';
import 'market_profile.dart';
import 'plot_style.dart';
import 'weekly_bars.dart';

/// The kinds of indicator the stock chart can draw.
enum IndicatorKind {
  sma('Moving Average', 'MA'),
  ema('Exponential Moving Average', 'EMA'),
  bb('Bollinger Bands', 'BB'),
  ichimoku('Ichimoku Cloud', 'Ichimoku'),
  volume('Volume', 'Vol'),
  impulse('Ichimoku Impulse', 'Impulse'),
  tpo('TPO profiles', 'TPO'),
  macd('MACD', 'MACD'),
  rsi('Relative Strength Index', 'RSI'),
  stoch('Stochastic', 'Stoch'),
  ravi('RAVI (Range Action Verification Index)', 'RAVI'),
  raviTk('RAVI Tenkan/Kijun', 'RAVI TK/KL'),
  bbPercent('Bollinger Bands %B', 'BB %B'),
  squeeze('Squeeze Momentum', 'Squeeze'),
  wma('Weighted Moving Average', 'WMA'),
  hma('Hull Moving Average', 'HMA'),
  keltner('Keltner Channels', 'KC'),
  donchian('Donchian Channels', 'DC'),
  psar('Parabolic SAR', 'SAR'),
  supertrend('SuperTrend', 'SuperTrend'),
  roc('Rate of Change', 'ROC'),
  momentum('Momentum', 'Mom'),
  adx('ADX / DMI', 'ADX'),
  williamsR('Williams %R', '%R'),
  cci('Commodity Channel Index', 'CCI'),
  awesome('Awesome Oscillator', 'AO'),
  stochRsi('Stochastic RSI', 'Stoch RSI'),
  obv('On Balance Volume', 'OBV'),
  mfi('Money Flow Index', 'MFI'),
  cmf('Chaikin Money Flow', 'CMF'),
  patterns('Candlestick patterns', 'Patterns'),
  footprint('Volume Footprint', 'Footprint'),
  cvd('Cumulative Volume Delta', 'CVD');

  const IndicatorKind(this.title, this.short);

  /// Name in the Indicators list.
  final String title;

  /// Name on the chart.
  final String short;

  /// Only one of these can be on the chart at a time.
  bool get single =>
      this == ichimoku ||
      this == volume ||
      this == tpo ||
      this == impulse ||
      this == patterns ||
      this == obv ||
      this == footprint;

  /// Reads buying and selling from candles shorter than the chart's.
  bool get usesLower => this == footprint || this == cvd;

  /// Has the Ichimoku periods to set.
  bool get hasIchimokuPeriods => this == ichimoku || this == impulse;

  /// Has a price source and length to set.
  bool get hasSource =>
      this == sma ||
      this == ema ||
      this == bb ||
      this == rsi ||
      this == bbPercent ||
      this == wma ||
      this == hma;

  /// Drawn in its own pane under the chart rather than over the candles.
  bool get oscillator => switch (group) {
    StudyGroup.momentum || StudyGroup.oscillators => this != impulse,
    StudyGroup.volume => this != volume,
    StudyGroup.orderflow => this == cvd,
    _ => false,
  };

  /// RAVI on moving averages or on Tenkan and Kijun.
  bool get isRavi => this == ravi || this == raviTk;

  /// Has a fast and a slow period to set.
  bool get hasFastSlow =>
      this == macd || this == ravi || this == raviTk || this == awesome;

  /// Has one length to set (besides those with a source).
  bool get hasLength =>
      hasSource ||
      this == volume ||
      this == stoch ||
      this == squeeze ||
      this == keltner ||
      this == donchian ||
      this == supertrend ||
      this == roc ||
      this == momentum ||
      this == adx ||
      this == williamsR ||
      this == cci ||
      this == stochRsi ||
      this == mfi ||
      this == cmf;

  /// Where the study is listed in the Indicators menu.
  StudyGroup get group => switch (this) {
    sma ||
    ema ||
    wma ||
    hma ||
    bb ||
    keltner ||
    donchian ||
    ichimoku ||
    psar ||
    supertrend => StudyGroup.overlay,
    roc ||
    momentum ||
    adx ||
    awesome ||
    impulse ||
    squeeze => StudyGroup.momentum,
    macd ||
    rsi ||
    stoch ||
    stochRsi ||
    williamsR ||
    cci ||
    ravi ||
    raviTk ||
    bbPercent => StudyGroup.oscillators,
    volume || obv || mfi || cmf => StudyGroup.volume,
    patterns => StudyGroup.candlePatterns,
    tpo || footprint || cvd => StudyGroup.orderflow,
  };
}

/// The groups of the Indicators menu, in its order.
enum StudyGroup {
  overlay('Overlay'),
  momentum('Momentum'),
  oscillators('Oscillators'),
  volume('Volume'),
  candlePatterns('Candle Patterns'),
  orderflow('Orderflow');

  const StudyGroup(this.label);

  final String label;

  /// The studies in this group, in menu order.
  List<IndicatorKind> get kinds => [
    for (final k in IndicatorKind.values)
      if (k.group == this) k,
  ];
}

/// How TPO rows are drawn.
enum TpoStyle {
  blocks('Blocks'),
  letters('Letters'),
  histogram('Bars');

  const TpoStyle(this.label);

  final String label;
}

/// When cumulative delta starts from zero again.
enum DeltaReset {
  never('Never'),
  day('Each day'),
  week('Each week'),
  month('Each month');

  const DeltaReset(this.label);

  final String label;
}

/// Which price of each bar an average reads.
enum PriceSource {
  close('Close'),
  open('Open'),
  high('High'),
  low('Low'),
  hl2('(H + L) / 2'),
  hlc3('(H + L + C) / 3'),
  ohlc4('(O + H + L + C) / 4');

  const PriceSource(this.label);

  final String label;
}

/// One indicator on the stock chart with the user's own settings, saved
/// with the app's settings on the device. The look (colour, width) is
/// stored as plain numbers so the domain stays free of Flutter.
class IndicatorConfig extends Equatable {
  const IndicatorConfig({
    required this.id,
    required this.kind,
    this.visible = true,
    this.length = 20,
    this.source = PriceSource.close,
    this.stdDev = 2,
    this.conversion = 9,
    this.base = 26,
    this.spanB = 52,
    this.displacement = 26,
    this.color = 0xFF2563EB,
    this.width = 1.2,
    this.months = 3,
    this.tpoPeriod = TpoPeriod.month,
    this.valueArea = 70,
    this.rowTicks = 0,
    this.tpoStyle = TpoStyle.blocks,
    this.showLevels = true,
    this.outsideColor = 0xE67CB342,
    this.insideColor = 0xE64A7EC2,
    this.pocColor = 0xF2D9534F,
    this.tpoOpacity = 30,
    this.impulseLabels = false,
    this.fast = 12,
    this.slow = 26,
    this.signal = 9,
    this.smooth = 3,
    this.kcWidth = 1.5,
    this.step = 0.02,
    this.maxStep = 0.2,
    this.lower,
    this.deltaReset = DeltaReset.never,
    this.imbalance = 300,
    this.styles = const {},
    this.precision = -1,
    this.scaleLabels = true,
    this.onDaily = true,
    this.onWeekly = true,
    this.onIntraday = true,
    this.onMonthly = true,
    this.onQuarterly = true,
  });

  /// A new [kind] with the usual defaults and [color].
  factory IndicatorConfig.defaults(IndicatorKind kind, int id, int color) =>
      IndicatorConfig(
        id: id,
        kind: kind,
        length: switch (kind) {
          IndicatorKind.ema || IndicatorKind.hma => 9,
          IndicatorKind.rsi ||
          IndicatorKind.stoch ||
          IndicatorKind.adx ||
          IndicatorKind.williamsR ||
          IndicatorKind.stochRsi ||
          IndicatorKind.mfi => 14,
          IndicatorKind.supertrend || IndicatorKind.momentum => 10,
          IndicatorKind.roc => 9,
          _ => 20,
        },
        fast: switch (kind) {
          IndicatorKind.ravi => 7,
          IndicatorKind.raviTk => 9,
          IndicatorKind.awesome => 5,
          IndicatorKind.stochRsi => 14,
          _ => 12,
        },
        slow: switch (kind) {
          IndicatorKind.ravi => 65,
          IndicatorKind.raviTk => 26,
          IndicatorKind.awesome => 34,
          _ => 26,
        },
        signal: switch (kind) {
          IndicatorKind.stoch || IndicatorKind.stochRsi => 3,
          IndicatorKind.rsi => 14,
          _ => 9,
        },
        kcWidth: switch (kind) {
          IndicatorKind.keltner => 2,
          IndicatorKind.supertrend => 3,
          _ => 1.5,
        },
        color: switch (kind) {
          IndicatorKind.macd || IndicatorKind.stoch => 0xFF2962FF,
          IndicatorKind.rsi => 0xFF7E57C2,
          IndicatorKind.ravi => 0xFF00897B,
          IndicatorKind.raviTk => 0xFF2962FF,
          IndicatorKind.bbPercent => 0xFF0891B2,
          IndicatorKind.adx => 0xFFFF6D00,
          IndicatorKind.cci || IndicatorKind.mfi => 0xFF7E57C2,
          IndicatorKind.stochRsi || IndicatorKind.cvd => 0xFF2962FF,
          _ => color,
        },
        insideColor: kind == IndicatorKind.footprint ? 0xFF26A69A : 0xE64A7EC2,
        outsideColor: kind == IndicatorKind.footprint ? 0xFFEF5350 : 0xE67CB342,
      );

  final int id;
  final IndicatorKind kind;

  /// Shown on the chart (the eye in the legend).
  final bool visible;

  /// Bars averaged: MA, EMA and BB length, and the volume average's length.
  final int length;
  final PriceSource source;

  /// Bollinger band width in standard deviations.
  final double stdDev;

  /// Ichimoku periods: Tenkan-sen, Kijun-sen, Senkou span B, and how far
  /// the cloud is drawn ahead (and the Chikou span back).
  final int conversion;
  final int base;
  final int spanB;
  final int displacement;

  /// Line colour as 0xAARRGGBB, and line width in logical pixels.
  final int color;
  final double width;

  /// TPO: how many of the latest months get their own profile on the
  /// candles, each drawn over its own month.
  final int months;

  /// TPO: what one profile covers, a month or a week.
  final TpoPeriod tpoPeriod;

  /// TPO: the value area's share of all letters, in percent (usually 70).
  final int valueArea;

  /// TPO and footprint: ticks per price row; 0 picks a size (a TPO profile
  /// then has at most 40 rows).
  final int rowTicks;

  /// TPO: drawn as coloured letter blocks, plain letters or bars.
  final TpoStyle tpoStyle;

  /// TPO: the VAH, POC and VAL lines, the value-area band and their price
  /// labels.
  final bool showLevels;

  /// TPO colours (0xAARRGGBB): rows outside the value area, inside it, and
  /// the point of control row. Footprint: selling and buying.
  final int outsideColor;
  final int insideColor;
  final int pocColor;

  /// How opaque the TPO letters, blocks or bars are, in percent (5 to 100;
  /// 30 is 0.30). The colours above are drawn at this opacity.
  final int tpoOpacity;

  /// Ichimoku Impulse: show the row names (Tenkan, Kijun, ...) beside the
  /// blocks. Candle patterns: show each pattern's short name by its mark.
  final bool impulseLabels;

  /// MACD and RAVI: the fast and slow periods.
  final int fast;
  final int slow;

  /// MACD signal line period, and the Stochastic %D period.
  final int signal;

  /// Stochastic: the %K smoothing.
  final int smooth;

  /// Squeeze and Keltner: the channel width in average true ranges;
  /// SuperTrend: its ATR factor.
  final double kcWidth;

  /// Parabolic SAR: the acceleration step and its cap.
  final double step;
  final double maxStep;

  /// Footprint and cumulative delta: the shorter candles they are read
  /// from; null picks them by the chart's timeframe (see `lowerSizeFor`).
  final BarSize? lower;

  /// Cumulative delta: when it starts from zero again.
  final DeltaReset deltaReset;

  /// Footprint: how much of the other side, in percent, a side has to be to
  /// be marked; 0 marks none.
  final int imbalance;

  /// The user's changes to each plot's look, by plot id (see
  /// `IndicatorPlots`); a plot not here keeps its defaults.
  final Map<String, PlotStyle> styles;

  /// Decimals of the values shown; -1 is the default for the indicator.
  final int precision;

  /// The latest values as labels on the price scale.
  final bool scaleLabels;

  /// Shown on daily bars, and on weekly bars.
  final bool onDaily;
  final bool onWeekly;

  /// Shown on bars shorter than a day (crypto only).
  final bool onIntraday;

  /// Shown on monthly bars, and on 3-month bars.
  final bool onMonthly;
  final bool onQuarterly;

  /// Whether the indicator is drawn on bars of [size].
  bool shownOn(BarSize size) => switch (size) {
    _ when size.intraday => onIntraday,
    BarSize.day || BarSize.threeDays => onDaily,
    BarSize.week => onWeekly,
    BarSize.month => onMonthly,
    _ => onQuarterly,
  };

  /// "MA 20 close", "BB 20 2", "Ichimoku 9 26 52 26".
  String get label => switch (kind) {
    IndicatorKind.sma || IndicatorKind.ema =>
      '${kind.short} $length${source == PriceSource.close ? '' : ' ${source.name}'}',
    IndicatorKind.bb =>
      'BB $length ${_trim(stdDev)}${source == PriceSource.close ? '' : ' ${source.name}'}',
    IndicatorKind.ichimoku => 'Ichimoku $conversion $base $spanB $displacement',
    IndicatorKind.volume => 'Vol MA $length',
    IndicatorKind.impulse => 'Impulse $conversion $base $spanB $displacement',
    IndicatorKind.tpo =>
      'TPO $months ${tpoPeriod.name}${months == 1 ? '' : 's'}',
    IndicatorKind.macd => 'MACD $fast $slow $signal',
    IndicatorKind.rsi =>
      'RSI $length${source == PriceSource.close ? '' : ' ${source.name}'}',
    IndicatorKind.stoch => 'Stoch $length $smooth $signal',
    IndicatorKind.ravi => 'RAVI $fast $slow',
    IndicatorKind.raviTk => 'RAVI TK/KL $fast $slow',
    IndicatorKind.bbPercent =>
      'BB %B $length ${_trim(stdDev)}${source == PriceSource.close ? '' : ' ${source.name}'}',
    IndicatorKind.squeeze =>
      'Squeeze $length ${_trim(stdDev)} ${_trim(kcWidth)}',
    IndicatorKind.wma || IndicatorKind.hma =>
      '${kind.short} $length${source == PriceSource.close ? '' : ' ${source.name}'}',
    IndicatorKind.keltner => 'KC $length ${_trim(kcWidth)}',
    IndicatorKind.donchian => 'DC $length',
    IndicatorKind.psar => 'SAR ${_trim(step)} ${_trim(maxStep)}',
    IndicatorKind.supertrend => 'SuperTrend $length ${_trim(kcWidth)}',
    IndicatorKind.roc ||
    IndicatorKind.momentum ||
    IndicatorKind.adx ||
    IndicatorKind.williamsR ||
    IndicatorKind.cci ||
    IndicatorKind.mfi ||
    IndicatorKind.cmf => '${kind.short} $length',
    IndicatorKind.awesome => 'AO $fast $slow',
    IndicatorKind.stochRsi => 'Stoch RSI $length $fast $smooth $signal',
    IndicatorKind.obv => 'OBV',
    IndicatorKind.patterns => 'Candle patterns',
    IndicatorKind.footprint => 'Footprint',
    IndicatorKind.cvd =>
      deltaReset == DeltaReset.never ? 'CVD' : 'CVD ${deltaReset.name}',
  };

  static String _trim(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  /// The settings a user can type, checked: every period at least 1 (2 for
  /// averages) and at most 500, the band width above 0 and at most 10.
  String? get problem {
    if (kind.hasLength) {
      if (length < 1 || length > 500) return 'Length must be 1 to 500.';
    }
    if ((kind == IndicatorKind.bb ||
            kind == IndicatorKind.bbPercent ||
            kind == IndicatorKind.squeeze) &&
        (stdDev <= 0 || stdDev > 10)) {
      return 'Std dev must be above 0 and at most 10.';
    }
    if (kind.hasIchimokuPeriods) {
      for (final p in [conversion, base, spanB, displacement]) {
        if (p < 1 || p > 500) return 'Ichimoku periods must be 1 to 500.';
      }
    }
    if (kind == IndicatorKind.tpo && (months < 1 || months > 36)) {
      return 'Profiles shown must be 1 to 36.';
    }
    if (kind == IndicatorKind.tpo && (valueArea < 50 || valueArea > 95)) {
      return 'Value area must be 50% to 95%.';
    }
    if ((kind == IndicatorKind.tpo || kind == IndicatorKind.footprint) &&
        (rowTicks < 0 || rowTicks > 100)) {
      return 'Ticks per row must be 0 (auto) to 100.';
    }
    if (kind == IndicatorKind.footprint &&
        imbalance != 0 &&
        (imbalance < 110 || imbalance > 2000)) {
      return 'Imbalance must be 110% to 2000%, or 0 for none.';
    }
    if (kind == IndicatorKind.tpo && (tpoOpacity < 5 || tpoOpacity > 100)) {
      return 'Opacity must be 0.05 to 1.';
    }
    if (kind.hasFastSlow) {
      if (fast < 1 || fast > 500 || slow < 1 || slow > 500) {
        return 'Fast and slow must be 1 to 500.';
      }
      if (fast >= slow) return 'Fast must be shorter than slow.';
    }
    if ((kind == IndicatorKind.macd || kind == IndicatorKind.stoch) &&
        (signal < 1 || signal > 500)) {
      return 'Signal must be 1 to 500.';
    }
    if (kind == IndicatorKind.stoch && (smooth < 1 || smooth > 500)) {
      return '%K smoothing must be 1 to 500.';
    }
    if (kind.isRavi && (length < 1 || length > 500)) {
      return 'Squeeze length must be 1 to 500.';
    }
    if (kind.isRavi && (stdDev <= 0 || stdDev > 10)) {
      return 'Std dev must be above 0 and at most 10.';
    }
    if ((kind == IndicatorKind.squeeze ||
            kind == IndicatorKind.keltner ||
            kind == IndicatorKind.supertrend) &&
        (kcWidth <= 0 || kcWidth > 10)) {
      return 'Multiplier must be above 0 and at most 10.';
    }
    if (kind == IndicatorKind.stochRsi) {
      if (fast < 1 || fast > 500) return 'Stochastic length must be 1 to 500.';
      if (smooth < 1 || smooth > 500 || signal < 1 || signal > 500) {
        return 'Smoothing must be 1 to 500.';
      }
    }
    if (_levelProblem case final p?) return p;
    if (precision < -1 || precision > 8) return 'Precision must be 0 to 8.';
    if (!onIntraday && !onDaily && !onWeekly && !onMonthly && !onQuarterly) {
      return 'Show it on at least one timeframe, or remove it.';
    }
    if (kind == IndicatorKind.psar &&
        (step <= 0 || step > 1 || maxStep < step || maxStep > 1)) {
      return 'Step must be above 0, and the maximum at least the step and '
          'at most 1.';
    }
    return null;
  }

  /// What's wrong with the levels (RSI's bands, RAVI's thresholds), or null.
  String? get _levelProblem {
    final levels = {for (final p in IndicatorPlots.of(this)) p.id: ?p.level};
    // The scales these are always between.
    final (min, max) = switch (kind) {
      IndicatorKind.rsi ||
      IndicatorKind.stoch ||
      IndicatorKind.stochRsi ||
      IndicatorKind.mfi ||
      IndicatorKind.adx => (0, 100),
      IndicatorKind.williamsR => (-100, 0),
      _ => (-1000000, 1000000),
    };
    if (levels.values.any((v) => !(v >= min && v <= max))) {
      return 'Levels must be $min to $max.';
    }
    for (final (upper, lower) in [
      ('upperBand', 'lowerBand'),
      ('threshold', 'thresholdDown'),
    ]) {
      if ((levels[upper], levels[lower]) case (final hi?, final lo?)
          when hi <= lo) {
        return 'The upper level must be above the lower one.';
      }
    }
    return null;
  }

  IndicatorConfig copyWith({
    bool? visible,
    int? length,
    PriceSource? source,
    double? stdDev,
    int? conversion,
    int? base,
    int? spanB,
    int? displacement,
    int? color,
    double? width,
    int? months,
    TpoPeriod? tpoPeriod,
    int? valueArea,
    int? rowTicks,
    TpoStyle? tpoStyle,
    bool? showLevels,
    int? outsideColor,
    int? insideColor,
    int? pocColor,
    int? tpoOpacity,
    bool? impulseLabels,
    int? fast,
    int? slow,
    int? signal,
    int? smooth,
    double? kcWidth,
    double? step,
    double? maxStep,
    BarSize? Function()? lower,
    DeltaReset? deltaReset,
    int? imbalance,
    Map<String, PlotStyle>? styles,
    int? precision,
    bool? scaleLabels,
    bool? onDaily,
    bool? onWeekly,
    bool? onIntraday,
    bool? onMonthly,
    bool? onQuarterly,
  }) => IndicatorConfig(
    id: id,
    kind: kind,
    visible: visible ?? this.visible,
    length: length ?? this.length,
    source: source ?? this.source,
    stdDev: stdDev ?? this.stdDev,
    conversion: conversion ?? this.conversion,
    base: base ?? this.base,
    spanB: spanB ?? this.spanB,
    displacement: displacement ?? this.displacement,
    color: color ?? this.color,
    width: width ?? this.width,
    months: months ?? this.months,
    tpoPeriod: tpoPeriod ?? this.tpoPeriod,
    valueArea: valueArea ?? this.valueArea,
    rowTicks: rowTicks ?? this.rowTicks,
    tpoStyle: tpoStyle ?? this.tpoStyle,
    showLevels: showLevels ?? this.showLevels,
    outsideColor: outsideColor ?? this.outsideColor,
    insideColor: insideColor ?? this.insideColor,
    pocColor: pocColor ?? this.pocColor,
    tpoOpacity: tpoOpacity ?? this.tpoOpacity,
    impulseLabels: impulseLabels ?? this.impulseLabels,
    fast: fast ?? this.fast,
    slow: slow ?? this.slow,
    signal: signal ?? this.signal,
    smooth: smooth ?? this.smooth,
    kcWidth: kcWidth ?? this.kcWidth,
    step: step ?? this.step,
    maxStep: maxStep ?? this.maxStep,
    lower: lower == null ? this.lower : lower(),
    deltaReset: deltaReset ?? this.deltaReset,
    imbalance: imbalance ?? this.imbalance,
    styles: styles ?? this.styles,
    precision: precision ?? this.precision,
    scaleLabels: scaleLabels ?? this.scaleLabels,
    onDaily: onDaily ?? this.onDaily,
    onWeekly: onWeekly ?? this.onWeekly,
    onIntraday: onIntraday ?? this.onIntraday,
    onMonthly: onMonthly ?? this.onMonthly,
    onQuarterly: onQuarterly ?? this.onQuarterly,
  );

  /// This indicator with plot [id] changed to [style] (or back to its
  /// defaults when [style] has no changes).
  IndicatorConfig withStyle(String id, PlotStyle style) => copyWith(
    styles: {
      for (final e in styles.entries)
        if (e.key != id) e.key: e.value,
      if (!style.isEmpty) id: style,
    },
  );

  /// The Style and Visibility tabs back to their defaults (TradingView's
  /// Defaults button); the inputs stay.
  IndicatorConfig withDefaultStyle() => IndicatorConfig(
    id: id,
    kind: kind,
    visible: visible,
    length: length,
    source: source,
    stdDev: stdDev,
    conversion: conversion,
    base: base,
    spanB: spanB,
    displacement: displacement,
    color: color,
    width: width,
    months: months,
    tpoPeriod: tpoPeriod,
    valueArea: valueArea,
    rowTicks: rowTicks,
    tpoStyle: tpoStyle,
    showLevels: showLevels,
    outsideColor: outsideColor,
    insideColor: insideColor,
    pocColor: pocColor,
    tpoOpacity: tpoOpacity,
    impulseLabels: impulseLabels,
    fast: fast,
    slow: slow,
    signal: signal,
    smooth: smooth,
    kcWidth: kcWidth,
    step: step,
    maxStep: maxStep,
    lower: lower,
    deltaReset: deltaReset,
    imbalance: imbalance,
  );

  Map<String, Object> toJson() => {
    'id': id,
    'kind': kind.name,
    'visible': visible,
    'length': length,
    'source': source.name,
    'stdDev': stdDev,
    'conversion': conversion,
    'base': base,
    'spanB': spanB,
    'displacement': displacement,
    'color': color,
    'width': width,
    'months': months,
    'tpoPeriod': tpoPeriod.name,
    'valueArea': valueArea,
    'rowTicks': rowTicks,
    'tpoStyle': tpoStyle.name,
    'showLevels': showLevels,
    'outsideColor': outsideColor,
    'insideColor': insideColor,
    'pocColor': pocColor,
    'tpoOpacity': tpoOpacity,
    'impulseLabels': impulseLabels,
    'fast': fast,
    'slow': slow,
    'signal': signal,
    'smooth': smooth,
    'kcWidth': kcWidth,
    'step': step,
    'maxStep': maxStep,
    'lower': ?lower?.name,
    'deltaReset': deltaReset.name,
    'imbalance': imbalance,
    if (styles.isNotEmpty)
      'styles': {for (final e in styles.entries) e.key: e.value.toJson()},
    'precision': precision,
    'scaleLabels': scaleLabels,
    'onDaily': onDaily,
    'onWeekly': onWeekly,
    'onIntraday': onIntraday,
    'onMonthly': onMonthly,
    'onQuarterly': onQuarterly,
  };

  /// Reads one saved indicator; null when it can't be read (an unknown
  /// kind from a newer version, say), so one bad entry doesn't lose the
  /// rest.
  static IndicatorConfig? fromJson(Object? json) {
    if (json is! Map) return null;
    final kind = IndicatorKind.values.asNameMap()[json['kind']];
    final id = json['id'];
    if (kind == null || id is! int) return null;
    int i(String k, int d) => (json[k] as num?)?.toInt() ?? d;
    double f(String k, double d) => (json[k] as num?)?.toDouble() ?? d;
    return IndicatorConfig(
      id: id,
      kind: kind,
      visible: json['visible'] as bool? ?? true,
      length: i('length', 20),
      source:
          PriceSource.values.asNameMap()[json['source']] ?? PriceSource.close,
      stdDev: f('stdDev', 2),
      conversion: i('conversion', 9),
      base: i('base', 26),
      spanB: i('spanB', 52),
      displacement: i('displacement', 26),
      color: i('color', 0xFF2563EB),
      width: f('width', 1.2),
      months: i('months', 3),
      tpoPeriod:
          TpoPeriod.values.asNameMap()[json['tpoPeriod']] ?? TpoPeriod.month,
      valueArea: i('valueArea', 70),
      rowTicks: i('rowTicks', 0),
      tpoStyle:
          TpoStyle.values.asNameMap()[json['tpoStyle']] ?? TpoStyle.blocks,
      showLevels: json['showLevels'] as bool? ?? true,
      outsideColor: i('outsideColor', 0xE67CB342),
      insideColor: i('insideColor', 0xE64A7EC2),
      pocColor: i('pocColor', 0xF2D9534F),
      tpoOpacity: i('tpoOpacity', 30),
      impulseLabels: json['impulseLabels'] as bool? ?? false,
      fast: i('fast', 12),
      slow: i('slow', 26),
      signal: i('signal', 9),
      smooth: i('smooth', 3),
      kcWidth: f('kcWidth', 1.5),
      step: f('step', 0.02),
      maxStep: f('maxStep', 0.2),
      lower: BarSize.values.asNameMap()[json['lower']],
      deltaReset:
          DeltaReset.values.asNameMap()[json['deltaReset']] ?? DeltaReset.never,
      imbalance: i('imbalance', 300),
      styles: switch (json['styles']) {
        final Map m => {
          for (final e in m.entries)
            if (e.key is String) e.key as String: PlotStyle.fromJson(e.value),
        },
        _ => const {},
      },
      precision: i('precision', -1),
      scaleLabels: json['scaleLabels'] as bool? ?? true,
      onDaily: json['onDaily'] as bool? ?? true,
      onWeekly: json['onWeekly'] as bool? ?? true,
      onIntraday: json['onIntraday'] as bool? ?? true,
      onMonthly: json['onMonthly'] as bool? ?? true,
      onQuarterly: json['onQuarterly'] as bool? ?? true,
    );
  }

  /// Colours new indicators take in turn (0xAARRGGBB).
  static const palette = [
    0xFF2563EB,
    0xFFF59E0B,
    0xFF7C3AED,
    0xFFDB2777,
    0xFF0891B2,
    0xFF16A34A,
    0xFFDC2626,
    0xFF84CC16,
  ];

  /// What a new install shows: the monthly TPO.
  static const starter = [IndicatorConfig(id: 1, kind: IndicatorKind.tpo)];

  @override
  List<Object?> get props => [
    id,
    kind,
    visible,
    length,
    source,
    stdDev,
    conversion,
    base,
    spanB,
    displacement,
    color,
    width,
    months,
    tpoPeriod,
    valueArea,
    rowTicks,
    tpoStyle,
    showLevels,
    outsideColor,
    insideColor,
    pocColor,
    tpoOpacity,
    impulseLabels,
    fast,
    slow,
    signal,
    smooth,
    kcWidth,
    step,
    maxStep,
    lower,
    deltaReset,
    imbalance,
    styles,
    precision,
    scaleLabels,
    onDaily,
    onIntraday,
    onWeekly,
    onMonthly,
    onQuarterly,
  ];
}
