import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../domain/clock.dart';
import '../../../domain/failures.dart';
import '../../../domain/models/crypto_live.dart';
import '../../../domain/models/price_bar.dart';
import '../../../domain/repositories/crypto_repository.dart';
import '../../../domain/repositories/stock_repository.dart';
import '../../../domain/stocks/chart_market.dart';
import '../../../domain/stocks/market_profile.dart';
import '../../../domain/stocks/weekly_bars.dart';

/// Price history for one stock's or coin's chart page: the daily candles and the
/// monthly TPO profile of the chosen month, and a coin's
/// shorter candles once asked for. A coin's latest candles are live while the page
/// is open. Nothing is stored.
@injectable
class StockChartCubit extends Cubit<StockChartState> {
  StockChartCubit(this._stocks, this._crypto, this._clock)
    : super(const StockChartLoading());

  final StockRepository _stocks;
  final CryptoRepository _crypto;
  final Clock _clock;

  /// How often live prices go into the bars, and so into every study, which
  /// redraws the whole chart; in between only the last candle moves.
  static const settleEvery = Duration(seconds: 30);

  /// The same for 1-second candles, so their studies aren't far behind.
  static const settleSecondsEvery = Duration(seconds: 5);

  /// 1-second candles kept: half an hour, so a chart left open all day
  /// doesn't get slower.
  static const _maxSeconds = 30 * 60;

  StreamSubscription<CryptoLive>? _live;
  Set<BarSize> _liveIntraday = const {};
  final Map<BarSize, DateTime> _settled = {};

  String _symbol = '';

  /// The timeframe on the chart, reloaded with the daily bars.
  BarSize _size = BarSize.day;

  /// Shorter candles the footprint and cumulative delta are read from.
  Set<BarSize> _lower = const {};

  /// Counts loads, so an answer to an earlier one is dropped.
  int _load = 0;

  Future<void> load(
    String symbol, {
    ChartMarket market = ChartMarket.pse,
  }) async {
    final id = ++_load;
    _symbol = symbol;
    _stopLive();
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
  /// [lower] is what [selectLower] would be told on that timeframe.
  Future<void> selectSize(BarSize size, {Set<BarSize>? lower}) {
    _size = size;
    if (lower != null) _lower = lower;
    return _follow();
  }

  /// Fetches and follows the [lower] candles that studies on the chart are
  /// read from, besides the chart's own.
  Future<void> selectLower(Set<BarSize> lower) async {
    if (setEquals(lower, _lower)) return;
    _lower = lower;
    await _follow();
  }

  /// Fetches the candles that aren't here yet, and keeps them live.
  Future<void> _follow() async {
    final s = state;
    if (s is! StockChartLoaded || !s.market.intraday) return;
    final wanted = {
      for (final size in [_size.source, ..._lower])
        if (size.intraday) size,
    };
    _goLive(wanted);
    await Future.wait([for (final source in wanted) _fetch(source)]);
  }

  Future<void> _fetch(BarSize source) async {
    final s = state;
    if (s is! StockChartLoaded) return;
    if (s.intraday[source] case IntradayLoading() || IntradayLoaded()) return;
    final id = _load;
    void put(IntradayBars bars) {
      if (isClosed || id != _load) return;
      if (state case final StockChartLoaded now) {
        emit(now.withIntraday(source, bars));
      }
    }

    put(const IntradayLoading());
    try {
      put(IntradayLoaded(await _crypto.getIntradayBars(_symbol, source)));
    } catch (e) {
      put(IntradayFailed(toFailure(e)));
    }
  }

  /// Follows the live daily candle, and the [intraday] ones in use.
  void _goLive(Set<BarSize> intraday) {
    if (_live != null && setEquals(_liveIntraday, intraday)) return;
    _stopLive();
    _liveIntraday = intraday;
    _live = _crypto.watch(_symbol, intraday: intraday).listen(_onLive);
  }

  void _stopLive() {
    unawaited(_live?.cancel());
    _live = null;
    _settled.clear();
  }

  void _onLive(CryptoLive event) {
    final s = state;
    if (isClosed || s is! StockChartLoaded) return;
    switch (event) {
      case CryptoLiveStatus(:final connected):
        emit(s.withLive(connected ? LivePrices.on : LivePrices.reconnecting));
      case CryptoLiveBars(:final size, bars: final news):
        final bars = s.barsOf(size);
        // An hourly candle can come before its history has.
        if (bars == null || bars.isEmpty || news.isEmpty) return;
        final last = bars.last.day;
        final now = _clock.now();
        final settled = _settled[size];
        final tail = s.ticks[size] ?? const [];
        final seconds = size == BarSize.second;
        // An answer that was slower than the live candle.
        if (news.last.day.isBefore((tail.lastOrNull ?? bars.last).day)) {
          // Seconds always are, and still hold any that were missed.
          if (seconds && news.length > 1) {
            emit(s.withBars(size, mergeBars(news, mergeBars(bars, tail))));
          }
          return;
        }
        // Under other candles, seconds needn't redraw the chart so often.
        final every = seconds && _size == size
            ? settleSecondsEvery
            : settleEvery;
        if (settled != null &&
            now.difference(settled) < every &&
            // There is a new 1-second candle in every message: those are
            // added to the chart without redrawing it too.
            (seconds || news.length == 1 && news.single.day == last)) {
          emit(s.withTail(size, mergeBars(tail, news)));
          return;
        }
        _settled[size] = now;
        final all = mergeBars(bars, [...tail, ...news]);
        var next = s.withBars(
          size,
          seconds && all.length > _maxSeconds
              ? all.sublist(all.length - _maxSeconds)
              : all,
        );
        // The other timeframe's live candle goes in with it, so the chart is
        // redrawn once for both.
        for (final MapEntry(key: other, value: more) in s.ticks.entries) {
          final others = s.barsOf(other);
          if (other == size || others == null) continue;
          final before = _settled[other];
          if (seconds &&
              before != null &&
              now.difference(before) < settleEvery) {
            continue;
          }
          _settled[other] = now;
          next = next.withBars(other, mergeBars(others, more));
        }
        emit(next);
    }
  }

  @override
  Future<void> close() {
    _stopLive();
    return super.close();
  }

  /// Shows the TPO profile of [month] (any day in it).
  void selectMonth(DateTime month) {
    if (state case final StockChartLoaded s) {
      emit(s.withMonth(DateTime(month.year, month.month)));
    }
  }
}

/// Whether the prices move by themselves.
enum LivePrices {
  /// Not live (stocks), or not connected yet.
  off,
  on,

  /// The connection dropped and is being tried again.
  reconnecting,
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
    this.ticks = const {},
    this.live = LivePrices.off,
  }) : months = MarketProfile.monthsIn(bars),
       profile = MarketProfile.build(bars, month, market: market);

  const StockChartLoaded._(
    this.bars,
    this.month,
    this.months,
    this.market,
    this.profile,
    this.intraday,
    this.ticks,
    this.live,
  );

  /// Daily bars, oldest first.
  final List<PriceBar> bars;

  /// Where the prices come from.
  final ChartMarket market;

  /// Candles shorter than a day, for the timeframes asked for so far, by
  /// the size they came in ([BarSize.source]).
  final Map<BarSize, IntradayBars> intraday;

  /// The live value of each timeframe's last bar, where it is newer than
  /// the one in the bars; with 1-second bars, the ones after it too.
  final Map<BarSize, List<PriceBar>> ticks;

  final LivePrices live;

  /// The bars of [size], one the market sends ([BarSize.source]): daily, or
  /// shorter ones already here.
  List<PriceBar>? barsOf(BarSize size) => switch (intraday[size]) {
    _ when size == BarSize.day => bars,
    IntradayLoaded(:final bars) => bars,
    _ => null,
  };

  /// Today's bar, live when it is.
  PriceBar get lastDay => ticks[BarSize.day]?.last ?? bars.last;

  /// The last candle of [size], live, with any after it that the bars don't
  /// have yet; empty when nothing is newer than the bars.
  List<PriceBar> tailOf(BarSize size) {
    final source = size.source;
    final tail = ticks[source];
    final from = barsOf(source);
    if (tail == null || from == null) return const [];
    if (source == size) return tail;
    // The bars this candle is made from.
    final start = size.intraday
        ? size.openOf(tail.first.day)
        : size.startOf(tail.first.day);
    final first = from.lastIndexWhere((b) => b.day.isBefore(start)) + 1;
    return size.fold(mergeBars(from.sublist(first), tail), market: market);
  }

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
    ticks,
    live,
  );

  StockChartLoaded withIntraday(BarSize size, IntradayBars value) =>
      StockChartLoaded._(
        bars,
        month,
        months,
        market,
        profile,
        {...intraday, size: value},
        {...ticks}..remove(size),
        live,
      );

  StockChartLoaded withLive(LivePrices value) => StockChartLoaded._(
    bars,
    month,
    months,
    market,
    profile,
    intraday,
    ticks,
    value,
  );

  StockChartLoaded withTail(BarSize size, List<PriceBar> tail) =>
      StockChartLoaded._(bars, month, months, market, profile, intraday, {
        ...ticks,
        size: tail,
      }, live);

  /// [value] as the bars of [size], with nothing newer than them.
  StockChartLoaded withBars(BarSize size, List<PriceBar> value) {
    if (size.intraday) return withIntraday(size, IntradayLoaded(value));
    final all = MarketProfile.monthsIn(value);
    return StockChartLoaded._(
      value,
      // On the latest month, a new one is followed.
      month == months.first ? all.first : month,
      all,
      market,
      MarketProfile.build(
        value,
        month == months.first ? all.first : month,
        market: market,
      ),
      intraday,
      {...ticks}..remove(size),
      live,
    );
  }

  @override
  List<Object?> get props => [bars, month, market, intraday, ticks, live];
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
