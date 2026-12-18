import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../domain/failures.dart';
import '../../../domain/models/price_bar.dart';
import '../../../domain/repositories/stock_repository.dart';
import '../../../domain/stocks/market_profile.dart';

/// Price history for one stock's chart page: the daily candles and the
/// monthly TPO profile of the chosen month. Nothing is stored.
@injectable
class StockChartCubit extends Cubit<StockChartState> {
  StockChartCubit(this._repository) : super(const StockChartLoading());

  final StockRepository _repository;

  Future<void> load(String symbol) async {
    emit(const StockChartLoading());
    try {
      final bars = await _repository.getDailyBars(symbol);
      if (bars.isEmpty) {
        emit(const StockChartEmpty());
        return;
      }
      final months = MarketProfile.monthsIn(bars);
      emit(StockChartLoaded(bars: bars, month: months.first));
    } catch (e) {
      emit(StockChartFailed(toFailure(e)));
    }
  }

  /// Shows the TPO profile of [month] (any day in it).
  void selectMonth(DateTime month) {
    if (state case final StockChartLoaded s) {
      emit(s.withMonth(DateTime(month.year, month.month)));
    }
  }
}

sealed class StockChartState extends Equatable {
  const StockChartState();

  @override
  List<Object?> get props => [];
}

final class StockChartLoading extends StockChartState {
  const StockChartLoading();
}

/// The service has no trading days for the symbol.
final class StockChartEmpty extends StockChartState {
  const StockChartEmpty();
}

final class StockChartFailed extends StockChartState {
  const StockChartFailed(this.failure);

  final Failure failure;

  @override
  List<Object?> get props => [failure.message];
}

final class StockChartLoaded extends StockChartState {
  StockChartLoaded({required this.bars, required this.month})
    : months = MarketProfile.monthsIn(bars),
      profile = MarketProfile.build(bars, month);

  StockChartLoaded._(this.bars, this.month, this.months)
    : profile = MarketProfile.build(bars, month);

  /// Daily bars, oldest first.
  final List<PriceBar> bars;

  /// The month the TPO profile shows.
  final DateTime month;

  /// Months with data, newest first.
  final List<DateTime> months;

  /// The TPO profile of [month].
  final MarketProfile? profile;

  StockChartLoaded withMonth(DateTime m) => StockChartLoaded._(bars, m, months);

  @override
  List<Object?> get props => [bars, month];
}
