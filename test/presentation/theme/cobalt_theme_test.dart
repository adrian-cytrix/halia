import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:halia/presentation/theme/halia_theme.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance();
  final y = b.computeLuminance();
  return (x > y ? x + 0.05 : y + 0.05) / (x > y ? y + 0.05 : x + 0.05);
}

void main() {
  test('Cobalt has a porcelain light and a navy dark variant', () {
    final light = HaliaTheme.of('cobalt', Brightness.light).colors;
    final dark = HaliaTheme.of('cobalt', Brightness.dark).colors;
    expect(light.background, const Color(0xFFF4F0E8));
    expect(dark.background, const Color(0xFF171D35));
    expect(light.primary, const Color(0xFF3157E8));
    expect(dark.success, const Color(0xFFD6F36A));
    expect(dark.destructive, const Color(0xFFF07868));
  });

  test('Halia\'s own themes keep text readable on their grounds', () {
    for (final (id, b) in [
      for (final id in ['cobalt', 'lagoon', 'midnight', 'olive', 'sunset'])
        for (final b in Brightness.values) (id, b),
    ]) {
      final c = HaliaTheme.of(id, b).colors;
      expect(c.brightness, b);
      for (final ink in [
        c.foreground,
        c.mutedForeground,
        c.primaryInk,
        c.successInk,
        c.destructiveInk,
        c.warningInk,
      ]) {
        expect(
          _contrast(ink, c.background),
          greaterThanOrEqualTo(4.4),
          reason: '$id $b $ink',
        );
      }
      expect(
        _contrast(c.primaryForeground, c.primary),
        greaterThanOrEqualTo(4.5),
        reason: '$id $b button',
      );
      expect(_contrast(c.success, c.background), greaterThanOrEqualTo(2.3));
      expect(_contrast(c.destructive, c.background), greaterThanOrEqualTo(2.3));
    }
  });

  test('Unknown presets fall back to standard', () {
    expect(HaliaTheme.of('nope', Brightness.light).id, 'standard');
  });
}
