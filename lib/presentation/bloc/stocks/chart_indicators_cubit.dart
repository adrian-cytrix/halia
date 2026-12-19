import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../domain/failures.dart';
import '../../../domain/repositories/settings_repository.dart';
import '../../../domain/stocks/chart_indicator.dart';

/// The stock chart's indicators, TradingView style: add any number of
/// averages, one each of Ichimoku, volume and TPO, hide, edit or remove
/// them. Every change is saved with the app's settings.
@injectable
class ChartIndicatorsCubit extends Cubit<ChartIndicatorsState> {
  ChartIndicatorsCubit(this._settings) : super(const ChartIndicatorsState());

  final SettingsRepository _settings;

  Future<void> load() async {
    try {
      final items = await _settings.getChartIndicators();
      final favourites = await _settings.getChartFavourites();
      emit(
        ChartIndicatorsState(
          items: items,
          favourites: favourites,
          loaded: true,
        ),
      );
    } catch (e) {
      emit(
        ChartIndicatorsState(
          items: IndicatorConfig.starter,
          loaded: true,
          failure: toFailure(e),
        ),
      );
    }
  }

  /// Stars [kind] in the Indicators menu, or takes its star off.
  Future<void> toggleFavourite(IndicatorKind kind) async {
    final favourites = {...state.favourites};
    if (!favourites.remove(kind)) favourites.add(kind);
    emit(
      ChartIndicatorsState(
        items: state.items,
        favourites: favourites,
        loaded: true,
      ),
    );
    try {
      await _settings.saveChartFavourites(favourites);
    } catch (e) {
      emit(
        ChartIndicatorsState(
          items: state.items,
          favourites: favourites,
          loaded: true,
          failure: toFailure(e),
        ),
      );
    }
  }

  /// Adds a [kind] with its defaults; a single-instance kind already on
  /// the chart is left as it is. Returns the new indicator's id, or null.
  Future<int?> add(IndicatorKind kind) async {
    final items = state.items;
    if (kind.single && items.any((i) => i.kind == kind)) return null;
    final id = items.fold<int>(0, (m, i) => i.id > m ? i.id : m) + 1;
    final color =
        IndicatorConfig.palette[items.length % IndicatorConfig.palette.length];
    await _save([...items, IndicatorConfig.defaults(kind, id, color)]);
    return id;
  }

  /// Replaces the indicator with [config]'s id. Settings that don't pass
  /// [IndicatorConfig.problem] are not saved.
  Future<void> update(IndicatorConfig config) async {
    if (config.problem != null) return;
    await _save([for (final i in state.items) i.id == config.id ? config : i]);
  }

  Future<void> toggle(int id) => _save([
    for (final i in state.items)
      i.id == id ? i.copyWith(visible: !i.visible) : i,
  ]);

  Future<void> remove(int id) => _save([
    for (final i in state.items)
      if (i.id != id) i,
  ]);

  Future<void> _save(List<IndicatorConfig> items) async {
    // The chart follows at once; a failed save is reported, not undone.
    final favourites = state.favourites;
    emit(
      ChartIndicatorsState(items: items, favourites: favourites, loaded: true),
    );
    try {
      await _settings.saveChartIndicators(items);
    } catch (e) {
      emit(
        ChartIndicatorsState(
          items: items,
          favourites: favourites,
          loaded: true,
          failure: toFailure(e),
        ),
      );
    }
  }
}

class ChartIndicatorsState extends Equatable {
  const ChartIndicatorsState({
    this.items = const [],
    this.favourites = const {},
    this.loaded = false,
    this.failure,
  });

  /// In drawing order.
  final List<IndicatorConfig> items;
  final bool loaded;

  /// Studies starred in the Indicators menu.
  final Set<IndicatorKind> favourites;

  /// The last load or save that failed.
  final Failure? failure;

  List<IndicatorConfig> get visible => [
    for (final i in items)
      if (i.visible) i,
  ];

  @override
  List<Object?> get props => [items, favourites, loaded, failure?.message];
}
