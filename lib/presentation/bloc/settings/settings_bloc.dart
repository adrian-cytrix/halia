import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import 'dart:ui' show Brightness;

import '../../../domain/failures.dart';
import '../../../domain/money/money.dart';
import '../../../domain/repositories/settings_repository.dart';

part 'settings_event.dart';
part 'settings_state.dart';

/// App settings (stored in the on-device file).
@Scope('session')
@injectable
class SettingsBloc extends Bloc<SettingsEvent, SettingsState> {
  SettingsBloc(this._repository) : super(const SettingsState()) {
    on<LoadSettings>(_onLoad, transformer: restartable());
    on<UpdateCurrency>(_onUpdateCurrency, transformer: sequential());
    on<UpdateThemePreset>(_onUpdatePreset, transformer: sequential());
    on<UpdateThemeMode>(_onUpdateMode, transformer: sequential());
    on<SetHideAmounts>(_onSetHideAmounts, transformer: sequential());
  }

  final SettingsRepository _repository;

  Future<void> _onLoad(LoadSettings event, Emitter<SettingsState> emit) async {
    try {
      final code = await _repository.getCurrency();
      final preset = await _repository.getThemePreset();
      final mode = await _repository.getThemeMode();
      final hide = await _repository.getHideAmounts();
      emit(
        state.copyWith(
          currency: code,
          themePreset: preset,
          themeMode: mode,
          hideAmounts: hide,
          loaded: true,
        ),
      );
    } catch (e) {
      emit(state.copyWith(loaded: true, failure: toFailure(e)));
    }
  }

  Future<void> _onUpdateCurrency(
    UpdateCurrency event,
    Emitter<SettingsState> emit,
  ) async {
    final previous = state.currency;
    emit(state.copyWith(currency: event.currencyCode));
    try {
      await _repository.saveCurrency(event.currencyCode);
    } catch (e) {
      emit(state.copyWith(currency: previous, failure: toFailure(e)));
    }
  }

  Future<void> _onUpdatePreset(
    UpdateThemePreset event,
    Emitter<SettingsState> emit,
  ) async {
    final previous = state.themePreset;
    emit(state.copyWith(themePreset: event.preset));
    try {
      await _repository.saveThemePreset(event.preset);
    } catch (e) {
      emit(state.copyWith(themePreset: previous, failure: toFailure(e)));
    }
  }

  Future<void> _onUpdateMode(
    UpdateThemeMode event,
    Emitter<SettingsState> emit,
  ) async {
    final previous = state.themeMode;
    emit(state.copyWith(themeMode: event.mode));
    try {
      await _repository.saveThemeMode(event.mode);
    } catch (e) {
      emit(state.copyWith(themeMode: previous, failure: toFailure(e)));
    }
  }

  Future<void> _onSetHideAmounts(
    SetHideAmounts event,
    Emitter<SettingsState> emit,
  ) async {
    final previous = state.hideAmounts;
    emit(state.copyWith(hideAmounts: event.hide));
    try {
      await _repository.saveHideAmounts(event.hide);
    } catch (e) {
      emit(state.copyWith(hideAmounts: previous, failure: toFailure(e)));
    }
  }
}
