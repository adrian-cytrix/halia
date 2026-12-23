import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../domain/failures.dart';
import '../../../domain/models/crypto_board.dart';
import '../../../domain/money/money.dart';
import '../../../domain/repositories/crypto_repository.dart';

/// How the coin list is ordered.
enum CryptoSort {
  traded('Most traded'),
  gainers('Gainers'),
  losers('Losers');

  const CryptoSort(this.label);

  final String label;
}

/// How the Crypto tab shows the coins.
enum CryptoView {
  list('List'),
  heatmap('Heatmap');

  const CryptoView(this.label);

  final String label;
}

/// Every coin's price for the Crypto tab. Nothing is stored; a failed
/// refresh keeps the last prices on screen.
@injectable
class CryptoMarketCubit extends Cubit<CryptoMarketState> {
  CryptoMarketCubit(this._repository) : super(const CryptoMarketState());

  final CryptoRepository _repository;

  Future<void> load() async {
    if (state.loading) return;
    emit(state.copyWith(loading: true));
    try {
      final board = await _repository.getBoard();
      if (isClosed) return;
      emit(state.copyWith(board: board, loading: false));
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(loading: false, failure: toFailure(e)));
    }
  }

  void show(CryptoView view) =>
      emit(state.copyWith(view: view, failure: state.failure));

  void hideMajors(bool hide) =>
      emit(state.copyWith(hideMajors: hide, failure: state.failure));

  void sort(CryptoSort sort) =>
      emit(state.copyWith(sort: sort, failure: state.failure));

  void search(String query) =>
      emit(state.copyWith(query: query, failure: state.failure));
}

class CryptoMarketState extends Equatable {
  const CryptoMarketState({
    this.board,
    this.view = CryptoView.list,
    this.hideMajors = false,
    this.sort = CryptoSort.traded,
    this.query = '',
    this.loading = false,
    this.failure,
  });

  /// USDT a coin must have traded in 24 hours to rank as a gainer or
  /// loser: below it a single small order can move the price a lot.
  static final minRankedTurnover = Decimal.fromInt(100000);

  /// Null until the first load succeeds.
  final CryptoBoard? board;
  final CryptoView view;

  /// Leaves Bitcoin and Ether off the heatmap, to give the rest room.
  final bool hideMajors;
  final CryptoSort sort;

  /// Part of a coin's code or name; a search covers every coin.
  final String query;
  final bool loading;

  /// Why the last load failed.
  final Failure? failure;

  /// The coins the heatmap covers: all but stablecoins, and Bitcoin and
  /// Ether when [hideMajors]. Most traded first.
  List<CryptoQuote> get mapped => [
    for (final c in board?.quotes ?? const <CryptoQuote>[])
      if (!c.isStablecoin && !(hideMajors && c.isMajor)) c,
  ]..sort((a, b) => b.turnover.compareTo(a.turnover));

  /// The coins [query] and [sort] show, in order.
  List<CryptoQuote> get quotes {
    final q = query.trim().toUpperCase();
    final ranked = sort != CryptoSort.traded && q.isEmpty;
    final shown = [
      for (final c in board?.quotes ?? const <CryptoQuote>[])
        if (c.coin.contains(q) || c.name.toUpperCase().contains(q))
          if (!ranked ||
              c.turnover >= minRankedTurnover &&
                  (sort == CryptoSort.gainers
                      ? c.changePercent > 0
                      : c.changePercent < 0))
            c,
    ];
    return shown..sort(
      (a, b) => switch (sort) {
        CryptoSort.traded => b.turnover.compareTo(a.turnover),
        CryptoSort.gainers => b.changePercent.compareTo(a.changePercent),
        CryptoSort.losers => a.changePercent.compareTo(b.changePercent),
      },
    );
  }

  CryptoMarketState copyWith({
    CryptoBoard? board,
    CryptoView? view,
    bool? hideMajors,
    CryptoSort? sort,
    String? query,
    bool? loading,
    Failure? failure,
  }) => CryptoMarketState(
    board: board ?? this.board,
    view: view ?? this.view,
    hideMajors: hideMajors ?? this.hideMajors,
    sort: sort ?? this.sort,
    query: query ?? this.query,
    loading: loading ?? this.loading,
    failure: failure,
  );

  @override
  List<Object?> get props => [
    board,
    view,
    hideMajors,
    sort,
    query,
    loading,
    failure?.message,
  ];
}
