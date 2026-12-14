part of 'settings_bloc.dart';

class SettingsState extends Equatable {
  const SettingsState({
    this.currency = 'PHP',
    this.themePreset = 'standard',
    this.themeMode = 'system',
    this.hideAmounts = false,
    this.loaded = false,
    this.failure,
  });

  /// ISO 4217 default for new records.
  final String currency;

  /// minimal_ui preset: `standard`, `graphite` or `ember`.
  final String themePreset;

  /// `system`, `light` or `dark`.
  final String themeMode;

  /// Amounts show as ₱***** on Home, Wallet, Loans and Invest.
  final bool hideAmounts;
  final bool loaded;
  final Failure? failure;

  Currency get defaultCurrency => Currency.values[currency] ?? Currency.php;

  /// The brightness to draw with, given the platform's.
  Brightness brightnessFor(Brightness platform) => switch (themeMode) {
    'light' => Brightness.light,
    'dark' => Brightness.dark,
    _ => platform,
  };

  SettingsState copyWith({
    String? currency,
    String? themePreset,
    String? themeMode,
    bool? hideAmounts,
    bool? loaded,
    Failure? failure,
  }) => SettingsState(
    currency: currency ?? this.currency,
    themePreset: themePreset ?? this.themePreset,
    themeMode: themeMode ?? this.themeMode,
    hideAmounts: hideAmounts ?? this.hideAmounts,
    loaded: loaded ?? this.loaded,
    failure: failure,
  );

  @override
  List<Object?> get props => [
    currency,
    themePreset,
    themeMode,
    hideAmounts,
    loaded,
    failure,
  ];
}
