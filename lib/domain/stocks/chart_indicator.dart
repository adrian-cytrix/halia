import 'package:equatable/equatable.dart';

import 'market_profile.dart';

/// The kinds of indicator the stock chart can draw.
enum IndicatorKind {
  sma('Moving Average', 'MA'),
  ema('Exponential Moving Average', 'EMA'),
  bb('Bollinger Bands', 'BB'),
  ichimoku('Ichimoku Cloud', 'Ichimoku'),
  volume('Volume', 'Vol'),
  impulse('Ichimoku Impulse', 'Impulse'),
  tpo('TPO profiles', 'TPO');

  const IndicatorKind(this.title, this.short);

  /// Name in the Indicators list.
  final String title;

  /// Name on the chart.
  final String short;

  /// Only one of these can be on the chart at a time.
  bool get single =>
      this == ichimoku || this == volume || this == tpo || this == impulse;

  /// Has the Ichimoku periods to set.
  bool get hasIchimokuPeriods => this == ichimoku || this == impulse;

  /// Has a price source and length to set.
  bool get hasSource => this == sma || this == ema || this == bb;
}

/// How TPO rows are drawn.
enum TpoStyle {
  blocks('Blocks'),
  letters('Letters'),
  histogram('Bars');

  const TpoStyle(this.label);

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
  });

  /// A new [kind] with the usual defaults and [color].
  factory IndicatorConfig.defaults(IndicatorKind kind, int id, int color) =>
      IndicatorConfig(
        id: id,
        kind: kind,
        length: switch (kind) {
          IndicatorKind.ema => 9,
          _ => 20,
        },
        color: color,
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

  /// TPO: PSE ticks per price row; 0 picks a size so a profile has at most
  /// 40 rows.
  final int rowTicks;

  /// TPO: drawn as coloured letter blocks, plain letters or bars.
  final TpoStyle tpoStyle;

  /// TPO: the VAH, POC and VAL lines, the value-area band and their price
  /// labels.
  final bool showLevels;

  /// TPO colours (0xAARRGGBB): rows outside the value area, inside it, and
  /// the point of control row.
  final int outsideColor;
  final int insideColor;
  final int pocColor;

  /// How opaque the TPO letters, blocks or bars are, in percent (5 to 100;
  /// 30 is 0.30). The colours above are drawn at this opacity.
  final int tpoOpacity;

  /// Ichimoku Impulse: show the row names (Tenkan, Kijun, ...) beside the
  /// blocks.
  final bool impulseLabels;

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
  };

  static String _trim(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  /// The settings a user can type, checked: every period at least 1 (2 for
  /// averages) and at most 500, the band width above 0 and at most 10.
  String? get problem {
    if (kind.hasSource || kind == IndicatorKind.volume) {
      if (length < 1 || length > 500) return 'Length must be 1 to 500.';
    }
    if (kind == IndicatorKind.bb && (stdDev <= 0 || stdDev > 10)) {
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
    if (kind == IndicatorKind.tpo && (rowTicks < 0 || rowTicks > 100)) {
      return 'Ticks per row must be 0 (auto) to 100.';
    }
    if (kind == IndicatorKind.tpo && (tpoOpacity < 5 || tpoOpacity > 100)) {
      return 'Opacity must be 0.05 to 1.';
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
  ];
}
