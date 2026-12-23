import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:injectable/injectable.dart';

import '../../domain/failures.dart';
import '../../domain/models/crypto_board.dart';
import '../../domain/models/market_mover.dart' show parseApiPrice;
import '../../domain/models/price_bar.dart';
import '../../domain/money/money.dart';
import '../../domain/stocks/weekly_bars.dart';

/// Spot market data from Bitget's public API, which needs no account or
/// key. Nothing here is stored.
@lazySingleton
class BitgetClient {
  BitgetClient(this._http);

  final http.Client _http;

  static const _host = 'api.bitget.com';

  /// The latest days the candles endpoint goes back to. Its last one is
  /// the day in progress.
  static const _recentDays = 300;

  /// The most bars shorter than a day the candles endpoint returns.
  static const _recentIntraday = 1000;

  /// The most bars the history endpoint returns in one answer. It holds
  /// finished bars only.
  static const _pageBars = 200;

  /// Bars between pages: one less, so neighbours always overlap.
  static const _pageStep = _pageBars - 1;

  /// Pages waited for together. [_next] spaces out their requests.
  static const _pagesAtOnce = 5;

  /// Stops after about 14 years, longer than Bitget has traded.
  static const _maxPages = 25;

  /// Pages of older bars shorter than a day: with the latest ones, about
  /// 3,000.
  static const _intradayPages = 10;

  /// Bitget keeps no 1-second bars, so they are made from its latest
  /// trades: up to this many pages of [_pageTrades], or [_secondsSpan].
  static const _tradePages = 5;
  static const _pageTrades = 1000;
  static const _secondsSpan = Duration(minutes: 15);

  /// The sizes Bitget has candles for, as its API names them. Days and
  /// half days are cut at midnight UTC.
  static const _granularities = {
    BarSize.minute: '1min',
    BarSize.threeMinutes: '3min',
    BarSize.fiveMinutes: '5min',
    BarSize.fifteenMinutes: '15min',
    BarSize.thirtyMinutes: '30min',
    BarSize.hour: '1h',
    BarSize.fourHours: '4h',
    BarSize.sixHours: '6Hutc',
    BarSize.twelveHours: '12Hutc',
    BarSize.day: '1Dutc',
  };

  /// Time between two requests. The service allows 20 a second for each
  /// address, but counts them in shorter slices: a quick burst of a few is
  /// refused too.
  static const _gap = Duration(milliseconds: 100);

  /// How long everything waits after a "too many requests", for each time
  /// the same request is refused; after the last one it fails.
  static const _pauses = [
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 4),
  ];

  /// Done when the next request may start.
  Future<void> _turn = Future.value();

  /// The pause after a refusal, while there is one.
  Future<void>? _pause;

  /// Every coin priced in USDT. Bitget lists thousands of tokenized US
  /// stocks as spot pairs too; those are left out.
  Future<List<CryptoQuote>> quotes() async {
    final [tickers, instruments] = await Future.wait([
      _data('/api/v2/spot/market/tickers'),
      _data('/api/v3/market/instruments', {'category': 'SPOT'}),
    ]);
    return parseQuotes(tickers, parseCoinNames(instruments));
  }

  /// Every day Bitget has for the pair [symbol], oldest first. The last
  /// bar is the day in progress.
  Future<List<PriceBar>> dailyBars(String symbol) =>
      _bars(symbol, BarSize.day, maxPages: _maxPages);

  /// The latest bars of [size], shorter than a day, for the pair [symbol],
  /// oldest first. The last one is still trading.
  Future<List<PriceBar>> intradayBars(String symbol, BarSize size) =>
      size == BarSize.second
      ? _secondBars(symbol)
      : _bars(symbol, size, maxPages: _intradayPages);

  /// The bars one request gives, up to the one still trading: 300 days, or
  /// 1,000 shorter bars of [size].
  Future<List<PriceBar>> latestBars(String symbol, BarSize size) async =>
      size == BarSize.second
      ? _secondBars(symbol)
      : parseBars(
          await _data('/api/v2/spot/market/candles', {
            'symbol': symbol,
            'granularity': _granularities[size]!,
            'limit': '${size.intraday ? _recentIntraday : _recentDays}',
          }),
          intraday: size.intraday,
        );

  /// The last minutes of [symbol] a second at a time, from its trades.
  Future<List<PriceBar>> _secondBars(String symbol) async {
    final trades = <String, Map<dynamic, dynamic>>{};
    String? before;
    for (var page = 0; page < _tradePages; page++) {
      final rows = await _data('/api/v2/spot/market/fills-history', {
        'symbol': symbol,
        'limit': '$_pageTrades',
        'idLessThan': ?before,
      });
      final known = trades.length;
      for (final row in rows) {
        if (row is Map) trades['${row['tradeId']}'] = row;
      }
      if (trades.length == known) break;
      before = trades.keys.last;
      final [newest, oldest] = [
        for (final t in [trades.values.first, trades.values.last])
          int.tryParse('${t['ts']}') ?? 0,
      ];
      if (newest - oldest >= _secondsSpan.inMilliseconds) break;
    }
    return parseTrades(trades.values, span: _secondsSpan);
  }

  Future<List<PriceBar>> _bars(
    String symbol,
    BarSize size, {
    required int maxPages,
  }) async {
    final intraday = size.intraday;
    final length = Duration(seconds: size.seconds ?? 24 * 60 * 60);
    final query = {'symbol': symbol, 'granularity': _granularities[size]!};
    final latest = await latestBars(symbol, size);
    final byStart = {for (final b in latest) b.day: b};
    if (latest.isNotEmpty) {
      final oldest = byStart.keys.reduce((a, b) => a.isBefore(b) ? a : b);
      final end = intraday
          ? oldest
          : DateTime.utc(oldest.year, oldest.month, oldest.day);
      for (var page = 0; page < maxPages; page += _pagesAtOnce) {
        final answers = await Future.wait([
          for (var p = page; p < page + _pagesAtOnce; p++)
            _data('/api/v2/spot/market/history-candles', {
              ...query,
              'endTime':
                  '${end.subtract(length * (p * _pageStep)).millisecondsSinceEpoch}',
              'limit': '$_pageBars',
            }),
        ]);
        final pages = [
          for (final a in answers) parseBars(a, intraday: intraday),
        ];
        for (final b in pages.expand((bars) => bars)) {
          byStart.putIfAbsent(b.day, () => b);
        }
        // Nothing older than the first page without bars.
        if (pages.any((bars) => bars.isEmpty)) break;
      }
    }
    return byStart.values.toList()..sort((a, b) => a.day.compareTo(b.day));
  }

  /// Waits for this request's turn, [_gap] after the one before it.
  Future<void> _next() {
    final mine = _turn.then((_) async {
      while (_pause != null) {
        await _pause;
      }
    });
    _turn = mine.then((_) => Future<void>.delayed(_gap));
    return mine;
  }

  /// The `data` list of Bitget's answer to [path], asked for again when it
  /// was too soon.
  Future<List<dynamic>> _data(String path, [Map<String, String>? query]) async {
    for (final pause in _pauses) {
      if (await _ask(path, query) case final data?) return data;
      _pause ??= Future<void>.delayed(pause).then((_) => _pause = null);
    }
    if (await _ask(path, query) case final data?) return data;
    throw const ServiceFailure(
      'Bitget is getting too many requests. Wait a minute, then try again.',
    );
  }

  /// One request; null when Bitget refuses it as one too many.
  Future<List<dynamic>?> _ask(String path, Map<String, String>? query) async {
    await _next();
    final http.Response response;
    try {
      response = await _http
          .get(
            Uri.https(_host, path, query),
            headers: const {
              'Accept': 'application/json',
              'User-Agent': 'Halia/1.0',
            },
          )
          .timeout(const Duration(seconds: 20));
    } catch (e) {
      throw NetworkFailure('bitget: ${e.runtimeType}');
    }
    Object? body;
    try {
      body = json.decode(response.body);
    } on FormatException {
      body = null;
    }
    if (response.statusCode == 429 ||
        body is Map && '${body['code']}' == '429') {
      return null;
    }
    // Refusals carry a code and a reason, such as an unknown pair.
    if (body is Map && body['code'] != null && '${body['code']}' != '00000') {
      throw ServiceFailure('Bitget: ${body['msg'] ?? 'code ${body['code']}'}');
    }
    if (response.statusCode != 200) {
      throw NetworkFailure('HTTP ${response.statusCode}');
    }
    if (body is Map && body['data'] is List) return body['data'] as List;
    throw const ValidationFailure(
      "Bitget's prices came in a form Halia can't read.",
    );
  }

  /// Instrument rows → the full name of every coin by pair, without the
  /// tokenized stocks.
  static Map<String, String> parseCoinNames(List<dynamic> rows) => {
    for (final row in rows)
      if (row is Map && row['symbolType'] != 'stock')
        '${row['symbol'] ?? ''}': '${row['fullName'] ?? ''}'.trim(),
  };

  /// Ticker rows → quotes for the pairs in [names]. Pairs priced in
  /// anything but USDT, and rows without a price, are skipped.
  static List<CryptoQuote> parseQuotes(
    List<dynamic> rows,
    Map<String, String> names,
  ) {
    final quotes = <CryptoQuote>[];
    for (final row in rows) {
      if (row is! Map) continue;
      final symbol = '${row['symbol'] ?? ''}';
      final name = names[symbol];
      final price = parseApiPrice(row['lastPr']);
      if (name == null ||
          CryptoQuote.coinOf(symbol) == symbol ||
          price <= Decimal.zero) {
        continue;
      }
      quotes.add(
        CryptoQuote(
          symbol: symbol,
          name: name,
          price: price,
          // A fraction: 0.0032 is 0.32%.
          changePercent: (double.tryParse('${row['change24h']}') ?? 0) * 100,
          turnover: parseApiPrice(row['usdtVolume']),
        ),
      );
    }
    return quotes;
  }

  /// Candle rows, `[start ms, open, high, low, close, coins traded, ...]`,
  /// → bars: daily ones, or [intraday] ones that keep the time they open.
  /// Rows that can't be read are skipped.
  static List<PriceBar> parseBars(List<dynamic> rows, {bool intraday = false}) {
    final bars = <PriceBar>[];
    for (final row in rows) {
      if (row is! List || row.length < 6) continue;
      final ms = int.tryParse('${row[0]}');
      final [open, high, low, close] = [
        for (final v in row.sublist(1, 5)) parseApiPrice(v),
      ];
      if (ms == null || low <= Decimal.zero) continue;
      final at = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
      bars.add(
        PriceBar(
          day: intraday ? at : DateTime(at.year, at.month, at.day),
          open: open,
          high: high,
          low: low,
          close: close,
          volume: double.tryParse('${row[5]}') ?? 0,
        ),
      );
    }
    return bars;
  }

  /// Trades, `{price, size, ts, ...}` in any order, → 1-second bars over
  /// the [span] up to the latest one. A second without trades stays at the
  /// price before it, as on Bitget's own; the oldest second is left out, as
  /// some of its trades may be missing.
  static List<PriceBar> parseTrades(
    Iterable<dynamic> rows, {
    required Duration span,
  }) {
    final trades = <({int ms, int order, Decimal price, double coins})>[];
    // Bitget lists the newest first, so trades of the same moment are
    // reversed too.
    for (final row in rows.toList().reversed) {
      if (row is! Map) continue;
      final ms = int.tryParse('${row['ts']}');
      final price = parseApiPrice(row['price']);
      if (ms == null || price <= Decimal.zero) continue;
      final coins = double.tryParse('${row['size']}') ?? 0;
      trades.add((ms: ms, order: trades.length, price: price, coins: coins));
    }
    if (trades.isEmpty) return const [];
    trades.sort(
      (a, b) =>
          a.ms == b.ms ? a.order.compareTo(b.order) : a.ms.compareTo(b.ms),
    );
    final last = trades.last.ms ~/ 1000;
    final first = math.max(
      trades.first.ms ~/ 1000 + 1,
      last - span.inSeconds + 1,
    );
    final bars = <PriceBar>[];
    var i = 0;
    var price = trades.first.price;
    while (i < trades.length && trades[i].ms ~/ 1000 < first) {
      price = trades[i++].price;
    }
    for (var s = first; s <= last; s++) {
      final open = price;
      var (high, low, coins) = (open, open, 0.0);
      for (; i < trades.length && trades[i].ms ~/ 1000 == s; i++) {
        price = trades[i].price;
        if (price > high) high = price;
        if (price < low) low = price;
        coins += trades[i].coins;
      }
      bars.add(
        PriceBar(
          day: DateTime.fromMillisecondsSinceEpoch(s * 1000, isUtc: true),
          open: open,
          high: high,
          low: low,
          close: price,
          volume: coins,
        ),
      );
    }
    return bars;
  }
}
