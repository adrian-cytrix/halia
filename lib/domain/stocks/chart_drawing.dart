import 'package:equatable/equatable.dart';

/// The drawing tools on the stock chart. `fibExt` is TradingView's
/// trend-based Fibonacci extension (three points). The ranges measure the
/// price, the time, or both between two points; the page's ruler does too,
/// but is never saved.
enum DrawingKind {
  trend,
  horizontal,
  rectangle,
  fib,
  fibExt,
  priceRange,
  dateRange,
  datePriceRange;

  /// The points it is drawn from.
  int get points => switch (this) {
    DrawingKind.horizontal => 1,
    DrawingKind.fibExt => 3,
    _ => 2,
  };
}

/// Magnet mode for the drawing tools, as on TradingView: [weak] snaps a
/// point to the bar's open, high, low or close when it is near one,
/// [strong] always snaps to the nearest of them.
enum DrawingMagnet { off, weak, strong }

/// One point of a drawing: a trading day (`YYYY-MM-DD`, or
/// `YYYY-MM-DDTHH:MM[:SS]` local time when drawn on bars shorter than a day) and
/// a price on the chart. The price is chart geometry (where the user clicked), never
/// money.
class DrawingPoint extends Equatable {
  const DrawingPoint(this.day, this.price);

  final String day;
  final double price;

  @override
  List<Object?> get props => [day, price];
}

/// A line, rectangle or Fibonacci retracement the user drew on a stock's
/// chart, saved on the device for that stock.
class ChartDrawing extends Equatable {
  const ChartDrawing({
    required this.id,
    required this.kind,
    required this.points,
    required this.color,
    this.options = const {},
    this.style = const {},
    this.locked = false,
    this.hidden = false,
  });

  final String id;
  final DrawingKind kind;

  /// One point for a horizontal line, three for a Fibonacci extension,
  /// two for the others.
  final List<DrawingPoint> points;

  /// A CSS colour, as the chart page uses it.
  final String color;

  /// The options switched on from the drawing's right-click menu: see
  /// [knownOptions].
  final Set<String> options;

  /// The settings from the drawing's settings dialog (TradingView's Style,
  /// Text and Visibility tabs), as the chart page reads them: see
  /// [readStyle] for the keys. Empty means the page's defaults.
  final Map<String, Object> style;

  /// It can't be moved, reshaped or deleted until it is unlocked.
  final bool locked;

  /// It isn't drawn until the toolbar's eye button shows it again.
  final bool hidden;

  /// Extend a line, rectangle or Fibonacci levels left or right, a
  /// rectangle's 50% line, and one colour for every Fibonacci level.
  static const knownOptions = {
    'extendLeft',
    'extendRight',
    'middle',
    'oneColor',
  };

  /// The page's JSON form: `{id, kind, points: [{t, p}], color}`, with `opts`,
  /// `style`, `locked` and `hidden` when set.
  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.name,
    'points': [
      for (final p in points) {'t': p.day, 'p': p.price},
    ],
    'color': color,
    if (options.isNotEmpty) 'opts': {for (final o in options) o: true},
    if (style.isNotEmpty) 'style': style,
    if (locked) 'locked': true,
    if (hidden) 'hidden': true,
  };

  /// Reads one drawing; null when it isn't one (an unknown kind, a missing
  /// point), so one bad entry doesn't lose the rest.
  static ChartDrawing? fromJson(Object? json) {
    if (json is! Map) return null;
    final kind = DrawingKind.values.asNameMap()[json['kind']];
    final id = json['id'];
    final raw = json['points'];
    if (kind == null || id is! String || raw is! List) return null;
    final points = <DrawingPoint>[];
    for (final p in raw) {
      if (p is! Map) return null;
      final day = p['t'];
      final price = p['p'];
      if (day is! String || price is! num || !price.isFinite) return null;
      if (!_day.hasMatch(day)) return null;
      points.add(DrawingPoint(day, price.toDouble()));
    }
    if (points.length != kind.points) return null;
    final color = json['color'];
    final opts = json['opts'];
    return ChartDrawing(
      id: id,
      kind: kind,
      points: points,
      color: color is String && _color.hasMatch(color) ? color : '#2962FF',
      options: {
        if (opts is Map)
          for (final e in opts.entries)
            if (e.value == true && knownOptions.contains(e.key))
              e.key as String,
      },
      style: readStyle(json['style']),
      locked: json['locked'] == true,
      hidden: json['hidden'] == true,
    );
  }

  /// The known settings in [raw], each checked; anything else is dropped,
  /// so a bad value falls back to the page's default.
  ///
  /// * `width` 1-4, `dash` solid/dashed/dotted: the line (the levels on a
  ///   Fibonacci drawing).
  /// * `text` (up to 500 characters), `textColor`, `fontSize` 8-40, `bold`,
  ///   `italic`, `vAlign` top/middle/bottom, `hAlign` left/center/right.
  /// * `label`: a horizontal line's price, a range's measurements, a
  ///   rectangle's 50% price; `labels`: Fibonacci prices.
  /// * `fill`, `fillOn`, `fillAlpha` 0-100: a rectangle's or range's background.
  /// * `trendline`, `trendColor`, `trendDash`: a Fibonacci drawing's
  ///   dashed trend line.
  /// * `levels`: Fibonacci levels, up to 24 of `{v, on, c}`.
  /// * `hideOn`: the timeframes it is hidden on: `minutes` (under an hour), `hour`
  ///   (1 and 2 hours), `fourHours` (4 to 12), `day` (1 and 3 days), `week`,
  ///   `month`, `quarter`.
  static Map<String, Object> readStyle(Object? raw) {
    if (raw is! Map) return const {};
    final out = <String, Object>{};
    for (final MapEntry(:key, :value) in raw.entries) {
      final ok = switch (key) {
        'width' => value is int && value >= 1 && value <= 4,
        'fontSize' => value is int && value >= 8 && value <= 40,
        'fillAlpha' => value is int && value >= 0 && value <= 100,
        'dash' || 'trendDash' => _dashes.contains(value),
        'vAlign' => const {'top', 'middle', 'bottom'}.contains(value),
        'hAlign' => const {'left', 'center', 'right'}.contains(value),
        'text' => value is String && value.length <= 500,
        'textColor' || 'fill' || 'trendColor' => _isColor(value),
        'bold' ||
        'italic' ||
        'label' ||
        'labels' ||
        'fillOn' ||
        'trendline' => value is bool,
        _ => false,
      };
      if (ok) out[key as String] = value as Object;
    }
    final hideOn = raw['hideOn'];
    if (hideOn is List) {
      final names = {
        for (final n in hideOn)
          if (n is String && _timeframes.contains(n)) n,
      };
      if (names.isNotEmpty) out['hideOn'] = names.toList();
    }
    final levels = raw['levels'];
    if (levels is List && levels.length <= 24) {
      final read = <Map<String, Object>>[];
      for (final l in levels) {
        if (l is! Map) break;
        final v = l['v'];
        final on = l['on'];
        final c = l['c'];
        if (v is! num || !v.isFinite || v.abs() > 100) break;
        if (on is! bool || !_isColor(c)) break;
        read.add({'v': v, 'on': on, 'c': c as Object});
      }
      if (read.length == levels.length && read.isNotEmpty) {
        out['levels'] = read;
      }
    }
    return out;
  }

  static const _dashes = {'solid', 'dashed', 'dotted'};
  static const _timeframes = {
    'minutes',
    'hour',
    'fourHours',
    'day',
    'week',
    'month',
    'quarter',
  };
  static bool _isColor(Object? c) => c is String && _color.hasMatch(c);

  static final _day = RegExp(r'^\d{4}-\d{2}-\d{2}(T\d{2}:\d{2}(:\d{2})?)?$');
  static final _color = RegExp(r'^#[0-9A-Fa-f]{6}$');

  @override
  List<Object?> get props => [
    id,
    kind,
    points,
    color,
    options,
    style,
    locked,
    hidden,
  ];
}
