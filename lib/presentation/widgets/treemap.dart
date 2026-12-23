import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Splits [area] into one rectangle per weight, each as large as its share
/// of the total and as close to square as it can be (the squarified
/// treemap of Bruls, Huizing and van Wijk). [weights] must be positive and
/// sorted largest first; the result is in the same order.
List<Rect> squarify(List<double> weights, Rect area) {
  final total = weights.fold<double>(0, (s, w) => s + w);
  if (total <= 0 || area.isEmpty) {
    return List.filled(weights.length, Rect.zero);
  }
  final scale = area.width * area.height / total;
  final sizes = [for (final w in weights) w * scale];
  final out = <Rect>[];
  var left = area;
  var start = 0;
  while (start < sizes.length) {
    final side = math.min(left.width, left.height);
    // Grow the row while its worst tile gets squarer.
    var end = start + 1;
    var sum = sizes[start];
    var worst = _worst(sizes[start], sizes[start], sum, side);
    while (end < sizes.length) {
      final next = _worst(sizes[start], sizes[end], sum + sizes[end], side);
      if (next > worst) break;
      worst = next;
      sum += sizes[end];
      end++;
    }
    final wide = left.width >= left.height;
    final thickness = side <= 0 ? 0.0 : sum / side;
    var at = wide ? left.top : left.left;
    for (var i = start; i < end; i++) {
      final length = thickness <= 0 ? 0.0 : sizes[i] / thickness;
      out.add(
        wide
            ? Rect.fromLTWH(left.left, at, thickness, length)
            : Rect.fromLTWH(at, left.top, length, thickness),
      );
      at += length;
    }
    left = wide
        ? Rect.fromLTRB(
            math.min(left.left + thickness, left.right),
            left.top,
            left.right,
            left.bottom,
          )
        : Rect.fromLTRB(
            left.left,
            math.min(left.top + thickness, left.bottom),
            left.right,
            left.bottom,
          );
    start = end;
  }
  return out;
}

/// The worst aspect ratio in a row of tiles from [largest] to [smallest]
/// that add up to [sum], laid along [side].
double _worst(double largest, double smallest, double sum, double side) {
  final s2 = sum * sum;
  final w2 = side * side;
  if (s2 == 0 || w2 == 0 || smallest == 0) return double.infinity;
  return math.max(w2 * largest / s2, s2 / (w2 * smallest));
}
