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
    emit(ChartDrawingsState(symbol: symbol, magnet: state.magnet));
    try {
      final items = await _settings.getChartDrawings(symbol);
      final magnet = await _settings.getChartMagnet();
      emit(
        ChartDrawingsState(
          symbol: symbol,
          items: items,
          loaded: true,
          magnet: magnet,
        ),
      );
    } catch (e) {
      emit(
        ChartDrawingsState(
          symbol: symbol,
          loaded: true,
          magnet: state.magnet,
          failure: toFailure(e),
        ),
      );
    }
  }

  /// Sets the drawing tools' magnet mode (for every stock) and saves it.
  Future<void> setMagnet(DrawingMagnet magnet) async {
    emit(state.copyWith(magnet: magnet, failure: null));
    try {
      await _settings.saveChartMagnet(magnet);
    } catch (e) {
      emit(state.copyWith(failure: toFailure(e)));
    }
  }

  /// Keeps [items] as the chart's drawings and saves them. A failed save
  /// keeps them on screen and reports it.
  Future<void> replace(List<ChartDrawing> items) async {
    final symbol = state.symbol;
    if (symbol == null) return;
    emit(
      ChartDrawingsState(
        symbol: symbol,
        items: items,
        loaded: true,
        magnet: state.magnet,
      ),
    );
    try {
      await _settings.saveChartDrawings(symbol, items);
    } catch (e) {
      emit(state.copyWith(failure: toFailure(e)));
    }
  }
}

class ChartDrawingsState extends Equatable {
  const ChartDrawingsState({
    this.symbol,
    this.items = const [],
    this.loaded = false,
    this.magnet = DrawingMagnet.off,
    this.failure,
  });

  final String? symbol;
  final List<ChartDrawing> items;
  final bool loaded;
  final DrawingMagnet magnet;
  final Failure? failure;

  ChartDrawingsState copyWith({
    DrawingMagnet? magnet,
    required Failure? failure,
  }) => ChartDrawingsState(
    symbol: symbol,
    items: items,
    loaded: loaded,
    magnet: magnet ?? this.magnet,
    failure: failure,
  );

  @override
  List<Object?> get props => [symbol, items, loaded, magnet, failure];
}
