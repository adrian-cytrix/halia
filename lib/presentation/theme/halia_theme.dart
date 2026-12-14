import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

/// The one place colour literals live. Halia uses minimal_ui's presets
/// as they are, plus its own Cobalt theme; the colours a user picks for
/// accounts and categories (stored as `colorHex`) are listed here too.
abstract final class HaliaTheme {
  static const presets = [
    'standard',
    'graphite',
    'ember',
    'cobalt',
    'lagoon',
    'midnight',
    'olive',
    'sunset',
  ];

  static MinimalThemeData of(String preset, Brightness brightness) {
    if (preset == 'cobalt') {
      return brightness == Brightness.dark ? _cobaltDark : _cobaltLight;
    }
    final made = _made[preset];
    if (made != null) {
      return brightness == Brightness.dark ? made.$2 : made.$1;
    }
    return MinimalThemeData.preset(
      MinimalThemeData.presets.contains(preset) ? preset : 'standard',
      brightness,
    );
  }

  // Cobalt: Electric Cobalt 3157E8, Acid Lime D6F36A, Ink Navy 171D35,
  // Soft Lilac C9B9F2, Warm Porcelain F4F0E8, Coral Red F07868. Lime and
  // coral are deepened on porcelain so marks and text stay readable;
  // the *Ink colours are for small text.
  static final _cobaltLight = MinimalThemeData(
    id: 'cobalt',
    colors: const MinimalColors(
      brightness: Brightness.light,
      background: Color(0xFFF4F0E8),
      card: Color(0xFFF4F0E8),
      muted: Color(0xFFECE7DC),
      sunken: Color(0xFFE9E3D6),
      surfaceInverse: Color(0xFF171D35),
      border: Color(0xFFE0D9CB),
      borderStrong: Color(0xFFCCC3B2),
      input: Color(0xFF8C8A86),
      foreground: Color(0xFF171D35),
      mutedForeground: Color(0xFF545A72),
      textTertiary: Color(0xFF767A8E),
      textInverse: Color(0xFFF4F0E8),
      primary: Color(0xFF3157E8),
      primaryForeground: Color(0xFFFFFFFF),
      primarySubtle: Color(0xFFE2E6F6),
      primaryInk: Color(0xFF3157E8),
      success: Color(0xFF7FA80F),
      onSuccess: Color(0xFF171D35),
      successSubtle: Color(0xFFEDF3CF),
      successInk: Color(0xFF4A6400),
      warning: Color(0xFFC27B00),
      warningSubtle: Color(0xFFF8EBD3),
      warningInk: Color(0xFFA15F00),
      destructive: Color(0xFFEC6A59),
      destructiveForeground: Color(0xFF171D35),
      destructiveSubtle: Color(0xFFF8E0D9),
      destructiveInk: Color(0xFFB83A2B),
      info: Color(0xFF6A4FC9),
      overlay: Color(0x61171D35),
      ring: Color(0xFF3157E8),
      selection: Color(0xFFD9D0F5),
    ),
  );

  static final _cobaltDark = MinimalThemeData(
    id: 'cobalt',
    colors: const MinimalColors(
      brightness: Brightness.dark,
      background: Color(0xFF171D35),
      card: Color(0xFF171D35),
      muted: Color(0xFF20284A),
      sunken: Color(0xFF121729),
      surfaceInverse: Color(0xFFF4F0E8),
      border: Color(0xFF2B3358),
      borderStrong: Color(0xFF3E4772),
      input: Color(0xFF6A7194),
      foreground: Color(0xFFF4F0E8),
      mutedForeground: Color(0xFFA9ABC0),
      textTertiary: Color(0xFF767A96),
      textInverse: Color(0xFF171D35),
      primary: Color(0xFF3D63F0),
      primaryForeground: Color(0xFFFFFFFF),
      primarySubtle: Color(0xFF242F66),
      primaryInk: Color(0xFF8EA6FF),
      success: Color(0xFFD6F36A),
      onSuccess: Color(0xFF171D35),
      successSubtle: Color(0xFF2B3533),
      successInk: Color(0xFFD6F36A),
      warning: Color(0xFFF5B642),
      warningSubtle: Color(0xFF332C2A),
      warningInk: Color(0xFFF5B642),
      destructive: Color(0xFFF07868),
      destructiveForeground: Color(0xFF171D35),
      destructiveSubtle: Color(0xFF3A2638),
      destructiveInk: Color(0xFFF59587),
      info: Color(0xFFC9B9F2),
      overlay: Color(0x99080B16),
      ring: Color(0xFF8EA6FF),
      selection: Color(0xFF3A3570),
    ),
  );

  // Themes from popular coolors.co palettes. Each names its grounds, ink,
  // accent, money-in and money-out colours; the rest is worked out by
  // [_palette] so text keeps 4.5:1 and marks stay visible.
  static final Map<String, (MinimalThemeData, MinimalThemeData)> _made = {
    // 264653 2A9D8F E9C46A F4A261 E76F51
    'lagoon': (
      _palette(
        'lagoon',
        Brightness.light,
        ground: const Color(0xFFF7F3EA),
        ink: const Color(0xFF264653),
        accent: const Color(0xFF264653),
        moneyIn: const Color(0xFF2A9D8F),
        moneyOut: const Color(0xFFE76F51),
        info: const Color(0xFFF4A261),
      ),
      _palette(
        'lagoon',
        Brightness.dark,
        ground: const Color(0xFF1B323B),
        ink: const Color(0xFFF2EEE4),
        accent: const Color(0xFFE9C46A),
        moneyIn: const Color(0xFF3FC1B0),
        moneyOut: const Color(0xFFE76F51),
        info: const Color(0xFFF4A261),
      ),
    ),
    // 0D1B2A 1B263B 415A77 778DA9 E0E1DD
    'midnight': (
      _palette(
        'midnight',
        Brightness.light,
        ground: const Color(0xFFF1F1EE),
        ink: const Color(0xFF0D1B2A),
        accent: const Color(0xFF415A77),
        moneyIn: const Color(0xFF3E9C74),
        moneyOut: const Color(0xFFD0564B),
        info: const Color(0xFF415A77),
      ),
      _palette(
        'midnight',
        Brightness.dark,
        ground: const Color(0xFF0D1B2A),
        ink: const Color(0xFFE0E1DD),
        accent: const Color(0xFF778DA9),
        moneyIn: const Color(0xFF6CC9A0),
        moneyOut: const Color(0xFFEF7F74),
        info: const Color(0xFF778DA9),
      ),
    ),
    // 606C38 283618 FEFAE0 DDA15E BC6C25
    'olive': (
      _palette(
        'olive',
        Brightness.light,
        ground: const Color(0xFFFEFAE0),
        ink: const Color(0xFF283618),
        accent: const Color(0xFFDDA15E),
        moneyIn: const Color(0xFF606C38),
        moneyOut: const Color(0xFFBC4B25),
        info: const Color(0xFFBC6C25),
      ),
      _palette(
        'olive',
        Brightness.dark,
        ground: const Color(0xFF1F2A13),
        ink: const Color(0xFFFEFAE0),
        accent: const Color(0xFFDDA15E),
        moneyIn: const Color(0xFFA3B46A),
        moneyOut: const Color(0xFFE07A52),
        info: const Color(0xFFDDA15E),
      ),
    ),
    // 003049 D62828 F77F00 FCBF49 EAE2B7
    'sunset': (
      _palette(
        'sunset',
        Brightness.light,
        ground: const Color(0xFFF8F4E3),
        ink: const Color(0xFF003049),
        accent: const Color(0xFF003049),
        moneyIn: const Color(0xFF2E8B57),
        moneyOut: const Color(0xFFD62828),
        info: const Color(0xFFF77F00),
      ),
      _palette(
        'sunset',
        Brightness.dark,
        ground: const Color(0xFF002235),
        ink: const Color(0xFFEAE2B7),
        accent: const Color(0xFFFCBF49),
        moneyIn: const Color(0xFF5CC98A),
        moneyOut: const Color(0xFFF05A4A),
        info: const Color(0xFFF77F00),
      ),
    ),
  };

  static double _contrast(Color a, Color b) {
    final x = a.computeLuminance();
    final y = b.computeLuminance();
    return x > y ? (x + 0.05) / (y + 0.05) : (y + 0.05) / (x + 0.05);
  }

  /// [c] moved darker (on a light ground) or lighter (on a dark one)
  /// until it reaches [ratio] against [ground].
  static Color _reach(Color c, Color ground, double ratio) {
    final dark = ground.computeLuminance() < 0.2;
    var h = HSLColor.fromColor(c);
    while (_contrast(h.toColor(), ground) < ratio) {
      final l = h.lightness + (dark ? 0.02 : -0.02);
      if (l <= 0 || l >= 1) break;
      h = h.withLightness(l);
    }
    return h.toColor();
  }

  static Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;

  /// The label that reads best on [fill].
  static Color _on(Color fill, Color ink, Color ground) => [
    const Color(0xFFFFFFFF),
    ink,
    ground,
  ].reduce((a, b) => _contrast(a, fill) >= _contrast(b, fill) ? a : b);

  static MinimalThemeData _palette(
    String id,
    Brightness brightness, {
    required Color ground,
    required Color ink,
    required Color accent,
    required Color moneyIn,
    required Color moneyOut,
    required Color info,
  }) {
    final dark = brightness == Brightness.dark;
    final amber = dark ? const Color(0xFFF5B642) : const Color(0xFFC27B00);
    // An accent the ground sets off at 3:1, moved on until its button
    // label reads at 4.5:1.
    var primary = _reach(accent, ground, 3);
    while (_contrast(_on(primary, ink, ground), primary) < 4.5) {
      final h = HSLColor.fromColor(primary);
      final l = h.lightness + (dark ? 0.02 : -0.02);
      if (l <= 0 || l >= 1) break;
      primary = h.withLightness(l).toColor();
    }
    final success = _reach(moneyIn, ground, 2.4);
    final destructive = _reach(moneyOut, ground, 2.6);
    return MinimalThemeData(
      id: id,
      colors: MinimalColors(
        brightness: brightness,
        background: ground,
        card: ground,
        muted: _mix(ground, ink, 0.05),
        sunken: dark
            ? _mix(ground, const Color(0xFF000000), 0.22)
            : _mix(ground, ink, 0.07),
        surfaceInverse: ink,
        border: _mix(ground, ink, 0.12),
        borderStrong: _mix(ground, ink, 0.22),
        input: _reach(_mix(ground, ink, 0.4), ground, 3),
        foreground: ink,
        mutedForeground: _reach(_mix(ink, ground, 0.3), ground, 4.6),
        textTertiary: _reach(_mix(ink, ground, 0.45), ground, 3.2),
        textInverse: ground,
        primary: primary,
        primaryForeground: _on(primary, ink, ground),
        primarySubtle: _mix(ground, primary, 0.14),
        primaryInk: _reach(accent, ground, 4.6),
        success: success,
        onSuccess: _on(success, ink, ground),
        successSubtle: _mix(ground, moneyIn, 0.16),
        successInk: _reach(moneyIn, ground, 4.6),
        warning: amber,
        warningSubtle: _mix(ground, amber, 0.15),
        warningInk: _reach(amber, ground, 4.6),
        destructive: destructive,
        destructiveForeground: _on(destructive, ink, ground),
        destructiveSubtle: _mix(ground, moneyOut, 0.16),
        destructiveInk: _reach(moneyOut, ground, 4.6),
        info: _reach(info, ground, 4.6),
        overlay: dark ? const Color(0x99000000) : ink.withValues(alpha: 0.38),
        ring: _reach(accent, ground, 3),
        selection: _mix(ground, primary, 0.25),
      ),
    );
  }

  /// Colours offered when creating an account or a category. User data,
  /// not theme roles.
  static const userColors = <int>[
    0xFFE57373,
    0xFF64B5F6,
    0xFF81C784,
    0xFFFFB74D,
    0xFFBA68C8,
    0xFF4DB6AC,
    0xFFF06292,
    0xFFFFD54F,
    0xFF4DD0E1,
    0xFF90A4AE,
  ];

  static Color user(int colorHex) => Color(colorHex);
}
