part of 'settings_bloc.dart';

sealed class SettingsEvent extends Equatable {
  const SettingsEvent();

  @override
  List<Object?> get props => [];
}

final class LoadSettings extends SettingsEvent {
  const LoadSettings();
}

/// Changes the default currency for new records. Existing records keep
/// their own currency.
final class UpdateCurrency extends SettingsEvent {
  const UpdateCurrency(this.currencyCode);

  final String currencyCode;

  @override
  List<Object?> get props => [currencyCode];
}

final class UpdateThemePreset extends SettingsEvent {
  const UpdateThemePreset(this.preset);

  final String preset;

  @override
  List<Object?> get props => [preset];
}

final class UpdateThemeMode extends SettingsEvent {
  const UpdateThemeMode(this.mode);

  final String mode;

  @override
  List<Object?> get props => [mode];
}

/// Shows or masks amounts on the overview screens; remembered on this device.
final class SetHideAmounts extends SettingsEvent {
  const SetHideAmounts(this.hide);

  final bool hide;

  @override
  List<Object?> get props => [hide];
}
