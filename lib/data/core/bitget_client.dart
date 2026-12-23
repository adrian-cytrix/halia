import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:injectable/injectable.dart';

import '../../domain/failures.dart';
import '../../domain/models/crypto_board.dart';
import '../../domain/models/market_mover.dart' show parseApiPrice;
import '../../domain/models/price_bar.dart';
import '../../domain/money/money.dart';

/// Spot market data from Bitget's public API, which needs no account or
/// key. Nothing here is stored.
@lazySingleton
class BitgetClient {
  BitgetClient(this._http);

  final http.Client _http;

  static const _host = 'api.bitget.com';

  /// Daily bars cut at midnight UTC.
  static const _dailyUtc = '1Dutc';

  /// The latest days the candles endpoint goes back to. Its last one is
  /// the day in progress.
  static const _recentDays = 300;

  /// The most 1 or 4-hour bars the candles endpoint returns.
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

  /// Pages of older 1 or 4-hour bars: with the latest ones, about 3,000.
  static const _intradayPages = 10;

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
      _bars(symbol, hours: null, maxPages: _maxPages);

  /// The latest bars of [hours] (1 or 4) for the pair [symbol], oldest
  /// first. The last one is still trading.
  Future<List<PriceBar>> intradayBars(String symbol, {required int hours}) =>
      _bars(symbol, hours: hours, maxPages: _intradayPages);

  /// The bars one request gives, up to the one still trading: 300 days, or
  /// 1,000 bars of [hours].
  Future<List<PriceBar>> latestBars(String symbol, {int? hours}) async =>
      parseBars(
        await _data('/api/v2/spot/market/candles', {
          'symbol': symbol,
          'granularity': hours == null ? _dailyUtc : '${hours}h',
          'limit': '${hours == null ? _recentDays : _recentIntraday}',
        }),
        intraday: hours != null,
      );

  Future<List<PriceBar>> _bars(
    String symbol, {
    required int? hours,
    required int maxPages,
  }) async {
    final intraday = hours != null;
    final length = Duration(hours: hours ?? 24);
    final query = {
      'symbol': symbol,
      'granularity': intraday ? '${hours}h' : _dailyUtc,
    };
    final latest = await latestBars(symbol, hours: hours);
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
      // Coins trade in fractions; a bar keeps whole ones, and at least one
      // so a bar with trades never looks like one without.
      final coins = double.tryParse('${row[5]}') ?? 0;
      bars.add(
        PriceBar(
          day: intraday ? at : DateTime(at.year, at.month, at.day),
          open: open,
          high: high,
          low: low,
          close: close,
          volume: coins > 0 && coins < 1 ? 1 : coins.round(),
        ),
      );
    }
    return bars;
  }
}
