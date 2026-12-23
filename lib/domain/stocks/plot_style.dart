import 'package:equatable/equatable.dart';

/// How one plot of an indicator is drawn, as in TradingView's Style tab.
enum PlotType {
  line('Line'),
  step('Step line'),
  area('Area'),
  histogram('Histogram'),
  columns('Columns'),
  circles('Circles');

  const PlotType(this.label);

  final String label;
}

/// A line's dash.
enum LineDash {
  solid('Solid'),
  dashed('Dashed'),
  dotted('Dotted');

  const LineDash(this.label);

  final String label;
}

/// What a plot is: a series of values, a fixed level, or a fill between
/// two lines or levels.
enum PlotRole { series, level, fill }

/// One plot an indicator draws, with its look by default: the RSI line,
/// its MA, the 70 level, the fill between 70 and 30, and so on.
class PlotDef {
  const PlotDef(
    this.id,
    this.name, {
    required this.color,
    this.role = PlotRole.series,
    this.type = PlotType.line,
    this.dash = LineDash.solid,
    this.width = 1.2,
    this.level,
    this.perBarColors = false,
  });

  /// Key of the plot's saved style (stable across versions).
  final String id;

  /// Name in the Style tab.
  final String name;

  /// Colour as 0xAARRGGBB.
  final int color;
  final PlotRole role;
  final PlotType type;
  final LineDash dash;
  final double width;

  /// The value of a level plot.
  final double? level;

  /// Each bar picks its own colour (MACD histogram, SAR above or below)
  /// unless the user sets one.
  final bool perBarColors;

  /// This plot with [style]'s changes over its defaults.
  PlotLook look(PlotStyle? style) => PlotLook(
    visible: style?.visible ?? true,
    color: style?.color ?? color,
    customColor: style?.color != null,
    width: style?.width ?? width,
    dash: style?.dash ?? dash,
    type: style?.type ?? type,
    priceLine: style?.priceLine ?? false,
  );
}

/// A plot's look after the user's changes.
class PlotLook {
  const PlotLook({
    required this.visible,
    required this.color,
    required this.customColor,
    required this.width,
    required this.dash,
    required this.type,
    required this.priceLine,
  });

  final bool visible;
  final int color;

  /// The user chose [color], so per-bar colours give way to it.
  final bool customColor;
  final double width;
  final LineDash dash;
  final PlotType type;
  final bool priceLine;
}

/// The user's changes to one plot; null fields keep the default.
class PlotStyle extends Equatable {
  const PlotStyle({
    this.visible,
    this.color,
    this.width,
    this.dash,
    this.type,
    this.priceLine,
    this.level,
  });

  final bool? visible;
  final int? color;
  final double? width;
  final LineDash? dash;
  final PlotType? type;
  final bool? priceLine;

  /// Where a level plot sits, such as 80 instead of RSI's 70.
  final double? level;

  bool get isEmpty =>
      visible == null &&
      color == null &&
      width == null &&
      dash == null &&
      type == null &&
      priceLine == null &&
      level == null;

  PlotStyle copyWith({
    bool? visible,
    int? color,
    double? width,
    LineDash? dash,
    PlotType? type,
    bool? priceLine,
    double? level,
  }) => PlotStyle(
    visible: visible ?? this.visible,
    color: color ?? this.color,
    width: width ?? this.width,
    dash: dash ?? this.dash,
    type: type ?? this.type,
    priceLine: priceLine ?? this.priceLine,
    level: level ?? this.level,
  );

  Map<String, Object> toJson() => {
    'visible': ?visible,
    'color': ?color,
    'width': ?width,
    'dash': ?dash?.name,
    'type': ?type?.name,
    'priceLine': ?priceLine,
    'level': ?level,
  };

  static PlotStyle fromJson(Object? json) {
    if (json is! Map) return const PlotStyle();
    return PlotStyle(
      visible: json['visible'] as bool?,
      color: (json['color'] as num?)?.toInt(),
      width: (json['width'] as num?)?.toDouble(),
      dash: LineDash.values.asNameMap()[json['dash']],
      type: PlotType.values.asNameMap()[json['type']],
      priceLine: json['priceLine'] as bool?,
      level: (json['level'] as num?)?.toDouble(),
    );
  }

  @override
  List<Object?> get props => [
    visible,
    color,
    width,
    dash,
    type,
    priceLine,
    level,
  ];
}
