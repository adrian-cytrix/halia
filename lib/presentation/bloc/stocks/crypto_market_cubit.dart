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

  void sort(CryptoSort sort) =>
      emit(state.copyWith(sort: sort, failure: state.failure));

  void search(String query) =>
      emit(state.copyWith(query: query, failure: state.failure));
}

class CryptoMarketState extends Equatable {
  const CryptoMarketState({
    this.board,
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
  final CryptoSort sort;

  /// Part of a coin's code or name; a search covers every coin.
  final String query;
  final bool loading;

  /// Why the last load failed.
  final Failure? failure;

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
    CryptoSort? sort,
    String? query,
    bool? loading,
    Failure? failure,
  }) => CryptoMarketState(
    board: board ?? this.board,
    sort: sort ?? this.sort,
    query: query ?? this.query,
    loading: loading ?? this.loading,
    failure: failure,
  );

  @override
  List<Object?> get props => [board, sort, query, loading, failure?.message];
}
