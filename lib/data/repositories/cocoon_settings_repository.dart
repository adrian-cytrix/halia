import 'package:cocoon/cocoon.dart';
import 'package:injectable/injectable.dart';

import '../../domain/failures.dart';
import '../../domain/money/money.dart';
import '../../domain/repositories/settings_repository.dart';
import '../core/storage_guard.dart';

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
}
