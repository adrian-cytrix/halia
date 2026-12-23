import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../domain/failures.dart';
import '../../../domain/models/price_bar.dart';
import '../../../domain/repositories/crypto_repository.dart';
import '../../../domain/repositories/stock_repository.dart';
import '../../../domain/stocks/chart_market.dart';
import '../../../domain/stocks/market_profile.dart';
import '../../../domain/stocks/weekly_bars.dart';

/// Price history for one stock's or coin's chart page: the daily candles and the
/// monthly TPO profile of the chosen month, and a coin's 1 and 4-hour
/// candles once asked for. Nothing is stored.
@injectable
class StockChartCubit extends Cubit<StockChartState> {
  StockChartCubit(this._stocks, this._crypto)
    : super(const StockChartLoading());

  final StockRepository _stocks;
  final CryptoRepository _crypto;

  String _symbol = '';

  /// The timeframe on the chart, reloaded with the daily bars.
  BarSize _size = BarSize.day;

  /// Counts loads, so an answer to an earlier one is dropped.
  int _load = 0;

  Future<void> load(
    String symbol, {
    ChartMarket market = ChartMarket.pse,
  }) async {
    final id = ++_load;
    _symbol = symbol;
    emit(const StockChartLoading());
    try {
      final bars = await switch (market) {
        ChartMarket.pse => _stocks.getDailyBars(symbol),
        ChartMarket.crypto => _crypto.getDailyBars(symbol),
      };
      if (isClosed || id != _load) return;
      if (bars.isEmpty) {
        emit(const StockChartEmpty());
        return;
      }
      final months = MarketProfile.monthsIn(bars);
      emit(StockChartLoaded(bars: bars, month: months.first, market: market));
    } catch (e) {
      if (isClosed || id != _load) return;
      emit(StockChartFailed(toFailure(e)));
      return;
    }
    await selectSize(_size);
  }

  /// Switches to [size] candles. Daily and longer ones are already here;
  /// shorter ones are fetched the first time, and again after a failure.
  Future<void> selectSize(BarSize size) async {
    _size = size;
    final s = state;
    if (s is! StockChartLoaded || !size.intraday || !s.market.intraday) return;
    if (s.intraday[size] case IntradayLoading() || IntradayLoaded()) return;
    final id = _load;
    void put(IntradayBars bars) {
      if (isClosed || id != _load) return;
      if (state case final StockChartLoaded now) {
        emit(now.withIntraday(size, bars));
      }
    }

    put(const IntradayLoading());
    try {
      put(IntradayLoaded(await _crypto.getIntradayBars(_symbol, size)));
    } catch (e) {
      put(IntradayFailed(toFailure(e)));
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
  StockChartLoaded({
    required this.bars,
    required this.month,
    this.market = ChartMarket.pse,
    this.intraday = const {},
  }) : months = MarketProfile.monthsIn(bars),
       profile = MarketProfile.build(bars, month, market: market);

  const StockChartLoaded._(
    this.bars,
    this.month,
    this.months,
    this.market,
    this.profile,
    this.intraday,
  );

  /// Daily bars, oldest first.
  final List<PriceBar> bars;

  /// Where the prices come from.
  final ChartMarket market;

  /// Candles shorter than a day, for the timeframes asked for so far.
  final Map<BarSize, IntradayBars> intraday;

  /// The month the TPO profile shows.
  final DateTime month;

  /// Months with data, newest first.
  final List<DateTime> months;

  /// The TPO profile of [month].
  final MarketProfile? profile;

  StockChartLoaded withMonth(DateTime m) => StockChartLoaded._(
    bars,
    m,
    months,
    market,
    MarketProfile.build(bars, m, market: market),
    intraday,
  );

  StockChartLoaded withIntraday(BarSize size, IntradayBars value) =>
      StockChartLoaded._(bars, month, months, market, profile, {
        ...intraday,
        size: value,
      });

  @override
  List<Object?> get props => [bars, month, market, intraday];
}

/// One timeframe's candles shorter than a day.
sealed class IntradayBars extends Equatable {
  const IntradayBars();

  @override
  List<Object?> get props => [];
}

final class IntradayLoading extends IntradayBars {
  const IntradayLoading();
}

final class IntradayFailed extends IntradayBars {
  const IntradayFailed(this.failure);

  final Failure failure;

  @override
  List<Object?> get props => [failure.message];
}

final class IntradayLoaded extends IntradayBars {
  const IntradayLoaded(this.bars);

  /// Oldest first; empty when the market has none.
  final List<PriceBar> bars;

  @override
  List<Object?> get props => [bars];
}
