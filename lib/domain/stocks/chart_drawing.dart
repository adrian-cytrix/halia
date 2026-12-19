import 'package:equatable/equatable.dart';

/// The drawing tools on the stock chart.
enum DrawingKind { trend, horizontal, rectangle, fib }

/// One point of a drawing: a trading day (`YYYY-MM-DD`) and a price on the
/// chart. The price is chart geometry (where the user clicked), never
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
  });

  final String id;
  final DrawingKind kind;

  /// One point for a horizontal line, two for the others.
  final List<DrawingPoint> points;

  /// A CSS colour, as the chart page uses it.
  final String color;

  /// The page's JSON form: `{id, kind, points: [{t, p}], color}`.
  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.name,
    'points': [
      for (final p in points) {'t': p.day, 'p': p.price},
    ],
    'color': color,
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
    final needed = kind == DrawingKind.horizontal ? 1 : 2;
    if (points.length != needed) return null;
    final color = json['color'];
    return ChartDrawing(
      id: id,
      kind: kind,
      points: points,
      color: color is String && _color.hasMatch(color) ? color : '#2962FF',
    );
  }

  static final _day = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  static final _color = RegExp(r'^#[0-9A-Fa-f]{6}$');

  @override
  List<Object?> get props => [id, kind, points, color];
}
