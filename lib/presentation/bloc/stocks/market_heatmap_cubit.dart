import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../domain/failures.dart';
import '../../../domain/models/market_board.dart';
import '../../../domain/repositories/stock_repository.dart';

/// Which stocks the heatmap and its advance/decline counts cover.
class MarketFilter extends Equatable {
  const MarketFilter.all() : sector = null, indexOnly = false;
  const MarketFilter.index() : sector = null, indexOnly = true;
  const MarketFilter.sector(MarketSector this.sector) : indexOnly = false;

  final MarketSector? sector;
  final bool indexOnly;

  String get label => indexOnly ? 'PSEi' : sector?.label ?? 'All';

  bool matches(MarketQuote q) =>
      indexOnly ? q.inIndex : sector == null || q.sector == sector;

  @override
  List<Object?> get props => [sector, indexOnly];
}

/// Today's prices for the whole market. Nothing is stored; a failed
/// refresh keeps the last prices on screen.
@injectable
class MarketHeatmapCubit extends Cubit<MarketHeatmapState> {
  MarketHeatmapCubit(this._repository) : super(const MarketHeatmapState());

  final StockRepository _repository;

  Future<void> load() async {
    if (state.loading) return;
    emit(state.copyWith(loading: true));
    try {
      final board = await _repository.getMarketBoard();
      if (isClosed) return;
      emit(state.copyWith(board: board, loading: false));
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(loading: false, failure: toFailure(e)));
    }
  }

  void filter(MarketFilter filter) =>
      emit(state.copyWith(filter: filter, failure: state.failure));
}

class MarketHeatmapState extends Equatable {
  const MarketHeatmapState({
    this.board,
    this.filter = const MarketFilter.all(),
    this.loading = false,
    this.failure,
  });

  /// Null until the first load succeeds.
  final MarketBoard? board;
  final MarketFilter filter;
  final bool loading;

  /// Why the last load failed.
  final Failure? failure;

  /// The stocks [filter] covers.
  List<MarketQuote> get quotes => [
    for (final q in board?.quotes ?? const <MarketQuote>[])
      if (filter.matches(q)) q,
  ];

  MarketHeatmapState copyWith({
    MarketBoard? board,
    MarketFilter? filter,
    bool? loading,
    Failure? failure,
  }) => MarketHeatmapState(
    board: board ?? this.board,
    filter: filter ?? this.filter,
    loading: loading ?? this.loading,
    failure: failure,
  );

  @override
  List<Object?> get props => [board, filter, loading, failure?.message];
}
