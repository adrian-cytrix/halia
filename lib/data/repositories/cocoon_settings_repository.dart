import 'dart:convert';

import 'package:cocoon/cocoon.dart';
import 'package:injectable/injectable.dart';

import '../../domain/failures.dart';
import '../../domain/money/money.dart';
import '../../domain/repositories/settings_repository.dart';
import '../../domain/stocks/chart_drawing.dart';
import '../../domain/stocks/chart_indicator.dart';
import '../core/storage_guard.dart';
import '../../domain/stocks/weekly_bars.dart';

/// Per-user settings in the user's own Cocoon file (`db.prefs`), so they
/// travel with that user's data and backups.
@Scope('session')
@LazySingleton(as: SettingsRepository)
class CocoonSettingsRepository implements SettingsRepository {
  CocoonSettingsRepository(this._db);

  final Cocoon _db;

  static const currencyKey = 'default_currency';
  static const themePresetKey = 'theme_preset';
  static const themeModeKey = 'theme_mode';
  static const hideAmountsKey = 'hide_amounts';
  static const chartIndicatorsKey = 'chart_indicators';
  static const chartFavouritesKey = 'chart_favourites';
  static const chartIntervalsKey = 'chart_intervals';

  /// Drawings are kept per stock, under this prefix and the symbol.
  static const chartDrawingsPrefix = 'chart_drawings:';
  static const chartMagnetKey = 'chart_magnet';

  static const presets = {
    'standard',
    'graphite',
    'ember',
    'cobalt',
    'lagoon',
    'midnight',
    'olive',
    'sunset',
  };
  static const modes = {'system', 'light', 'dark'};

  @override
  Future<String> getCurrency() => guardStorage('getCurrency', () async {
    final stored = await _db.prefs.getString(currencyKey);
    // Halia defaults to Philippine pesos.
    return stored ?? Currency.php.code;
  });

  @override
  Future<void> saveCurrency(String currencyCode) {
    Currency.of(currencyCode); // throws on unsupported codes
    return guardStorage(
      'saveCurrency',
      () => _db.prefs.setString(currencyKey, currencyCode),
    );
  }

  @override
  Future<String> getThemePreset() => guardStorage(
    'getThemePreset',
    () async => await _db.prefs.getString(themePresetKey) ?? 'standard',
  );

  @override
  Future<void> saveThemePreset(String preset) {
    if (!presets.contains(preset)) {
      throw ValidationFailure('Unknown theme $preset.');
    }
    return guardStorage(
      'saveThemePreset',
      () => _db.prefs.setString(themePresetKey, preset),
    );
  }

  @override
  Future<String> getThemeMode() => guardStorage(
    'getThemeMode',
    () async => await _db.prefs.getString(themeModeKey) ?? 'system',
  );

  @override
  Future<void> saveThemeMode(String mode) {
    if (!modes.contains(mode)) {
      throw ValidationFailure('Unknown appearance $mode.');
    }
    return guardStorage(
      'saveThemeMode',
      () => _db.prefs.setString(themeModeKey, mode),
    );
  }

  @override
  Future<bool> getHideAmounts() => guardStorage(
    'getHideAmounts',
    () async => await _db.prefs.getBool(hideAmountsKey) ?? false,
  );

  @override
  Future<void> saveHideAmounts(bool hide) => guardStorage(
    'saveHideAmounts',
    () => _db.prefs.setBool(hideAmountsKey, hide),
  );

  @override
  Future<List<IndicatorConfig>> getChartIndicators() =>
      guardStorage('getChartIndicators', () async {
        final stored = await _db.prefs.getString(chartIndicatorsKey);
        if (stored == null) return IndicatorConfig.starter;
        final Object? decoded;
        try {
          decoded = json.decode(stored);
        } on FormatException {
          return IndicatorConfig.starter;
        }
        if (decoded is! List) return IndicatorConfig.starter;
        return [for (final e in decoded) ?IndicatorConfig.fromJson(e)];
      });

  @override
  Future<void> saveChartIndicators(List<IndicatorConfig> indicators) =>
      guardStorage(
        'saveChartIndicators',
        () => _db.prefs.setString(
          chartIndicatorsKey,
          json.encode([for (final i in indicators) i.toJson()]),
        ),
      );

  @override
  Future<Set<IndicatorKind>> getChartFavourites() =>
      guardStorage('getChartFavourites', () async {
        final stored = await _db.prefs.getString(chartFavouritesKey);
        if (stored == null) return const <IndicatorKind>{};
        final Object? decoded;
        try {
          decoded = json.decode(stored);
        } on FormatException {
          return const <IndicatorKind>{};
        }
        if (decoded is! List) return const <IndicatorKind>{};
        final byName = IndicatorKind.values.asNameMap();
        return {for (final e in decoded) ?byName[e]};
      });

  @override
  Future<void> saveChartFavourites(Set<IndicatorKind> kinds) => guardStorage(
    'saveChartFavourites',
    () => _db.prefs.setString(
      chartFavouritesKey,
      json.encode([for (final k in kinds) k.name]),
    ),
  );

  @override
  Future<Set<BarSize>> getChartIntervals() =>
      guardStorage('getChartIntervals', () async {
        final stored = await _db.prefs.getString(chartIntervalsKey);
        if (stored == null) return BarSize.starters;
        final Object? decoded;
        try {
          decoded = json.decode(stored);
        } on FormatException {
          return BarSize.starters;
        }
        if (decoded is! List) return BarSize.starters;
        final byName = BarSize.values.asNameMap();
        return {for (final e in decoded) ?byName[e]};
      });

  @override
  Future<void> saveChartIntervals(Set<BarSize> sizes) => guardStorage(
    'saveChartIntervals',
    () => _db.prefs.setString(
      chartIntervalsKey,
      json.encode([for (final s in sizes) s.name]),
    ),
  );

  @override
  Future<List<ChartDrawing>> getChartDrawings(String symbol) =>
      guardStorage('getChartDrawings', () async {
        final stored = await _db.prefs.getString(
          '$chartDrawingsPrefix${symbol.toUpperCase()}',
        );
        if (stored == null) return const <ChartDrawing>[];
        final Object? decoded;
        try {
          decoded = json.decode(stored);
        } on FormatException {
          return const <ChartDrawing>[];
        }
        if (decoded is! List) return const <ChartDrawing>[];
        return [for (final e in decoded) ?ChartDrawing.fromJson(e)];
      });

  @override
  Future<void> saveChartDrawings(String symbol, List<ChartDrawing> drawings) =>
      guardStorage(
        'saveChartDrawings',
        () => _db.prefs.setString(
          '$chartDrawingsPrefix${symbol.toUpperCase()}',
          json.encode([for (final d in drawings) d.toJson()]),
        ),
      );

  @override
  Future<DrawingMagnet> getChartMagnet() =>
      guardStorage('getChartMagnet', () async {
        final stored = await _db.prefs.getString(chartMagnetKey);
        return DrawingMagnet.values.asNameMap()[stored] ?? DrawingMagnet.off;
      });

  @override
  Future<void> saveChartMagnet(DrawingMagnet magnet) => guardStorage(
    'saveChartMagnet',
    () => _db.prefs.setString(chartMagnetKey, magnet.name),
  );
}
