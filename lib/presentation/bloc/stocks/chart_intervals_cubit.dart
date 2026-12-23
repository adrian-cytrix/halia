import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../domain/failures.dart';
import '../../../domain/repositories/settings_repository.dart';
import '../../../domain/stocks/weekly_bars.dart';

/// The intervals kept within reach on a coin's chart: the ones starred in
/// its interval picker, saved on the device for every coin.
@injectable
class ChartIntervalsCubit extends Cubit<ChartIntervalsState> {
  ChartIntervalsCubit(this._settings) : super(const ChartIntervalsState());

  final SettingsRepository _settings;

  Future<void> load() async {
    try {
      final favourites = await _settings.getChartIntervals();
      if (!isClosed) emit(ChartIntervalsState(favourites: favourites));
    } catch (e) {
      if (!isClosed) emit(ChartIntervalsState(failure: toFailure(e)));
    }
  }

  /// Adds [size] to the favourites, or takes it out. A failed save keeps
  /// the change on screen and reports it.
  Future<void> toggle(BarSize size) async {
    final favourites = {...state.favourites};
    if (!favourites.remove(size)) favourites.add(size);
    emit(ChartIntervalsState(favourites: favourites));
    try {
      await _settings.saveChartIntervals(favourites);
    } catch (e) {
      if (isClosed) return;
      emit(
        ChartIntervalsState(
          favourites: state.favourites,
          failure: toFailure(e),
        ),
      );
    }
  }
}

final class ChartIntervalsState extends Equatable {
  const ChartIntervalsState({this.favourites = BarSize.starters, this.failure});

  final Set<BarSize> favourites;

  /// Why the favourites couldn't be read or saved.
  final Failure? failure;

  @override
  List<Object?> get props => [favourites, failure?.message];
}
