import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../domain/failures.dart';
import '../../../domain/repositories/settings_repository.dart';
import '../../../domain/stocks/chart_drawing.dart';

/// The lines and shapes drawn on one stock's chart. The chart page edits
/// them; every change it reports is saved on the device for that stock.
@injectable
class ChartDrawingsCubit extends Cubit<ChartDrawingsState> {
  ChartDrawingsCubit(this._settings) : super(const ChartDrawingsState());

  final SettingsRepository _settings;

  Future<void> load(String symbol) async {
    emit(ChartDrawingsState(symbol: symbol));
    try {
      final items = await _settings.getChartDrawings(symbol);
      emit(ChartDrawingsState(symbol: symbol, items: items, loaded: true));
    } catch (e) {
      emit(
        ChartDrawingsState(symbol: symbol, loaded: true, failure: toFailure(e)),
      );
    }
  }

  /// Keeps [items] as the chart's drawings and saves them. A failed save
  /// keeps them on screen and reports it.
  Future<void> replace(List<ChartDrawing> items) async {
    final symbol = state.symbol;
    if (symbol == null) return;
    emit(ChartDrawingsState(symbol: symbol, items: items, loaded: true));
    try {
      await _settings.saveChartDrawings(symbol, items);
    } catch (e) {
      emit(
        ChartDrawingsState(
          symbol: symbol,
          items: items,
          loaded: true,
          failure: toFailure(e),
        ),
      );
    }
  }
}

class ChartDrawingsState extends Equatable {
  const ChartDrawingsState({
    this.symbol,
    this.items = const [],
    this.loaded = false,
    this.failure,
  });

  final String? symbol;
  final List<ChartDrawing> items;
  final bool loaded;
  final Failure? failure;

  @override
  List<Object?> get props => [symbol, items, loaded, failure];
}
