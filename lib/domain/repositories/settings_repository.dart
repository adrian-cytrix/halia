import '../stocks/chart_drawing.dart';
import '../stocks/chart_indicator.dart';
import '../stocks/weekly_bars.dart';

/// App settings, stored with the data on this device.
abstract class SettingsRepository {
  /// ISO 4217 code used as the default for new records.
  Future<String> getCurrency();
  Future<void> saveCurrency(String currencyCode);

  /// minimal_ui preset id: `standard`, `graphite` or `ember`.
  Future<String> getThemePreset();
  Future<void> saveThemePreset(String preset);

  /// `system`, `light` or `dark`.
  Future<String> getThemeMode();
  Future<void> saveThemeMode(String mode);

  /// Whether amounts are masked on the overview screens.
  Future<bool> getHideAmounts();
  Future<void> saveHideAmounts(bool hide);

  /// The stock chart's indicators and their settings, in drawing order.
  /// A new install gets [IndicatorConfig.starter].
  Future<List<IndicatorConfig>> getChartIndicators();
  Future<void> saveChartIndicators(List<IndicatorConfig> indicators);

  /// The studies starred in the Indicators menu.
  Future<Set<IndicatorKind>> getChartFavourites();
  Future<void> saveChartFavourites(Set<IndicatorKind> kinds);

  /// The starred intervals of a coin's chart. [BarSize.starters] when never
  /// set.
  Future<Set<BarSize>> getChartIntervals();
  Future<void> saveChartIntervals(Set<BarSize> sizes);

  /// The lines and shapes drawn on [symbol]'s chart, oldest first.
  Future<List<ChartDrawing>> getChartDrawings(String symbol);
  Future<void> saveChartDrawings(String symbol, List<ChartDrawing> drawings);

  /// The drawing tools' magnet mode, for every stock. Off when never set.
  Future<DrawingMagnet> getChartMagnet();
  Future<void> saveChartMagnet(DrawingMagnet magnet);
}
