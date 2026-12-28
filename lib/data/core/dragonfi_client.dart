import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:injectable/injectable.dart';

import '../../domain/failures.dart';
import '../../domain/models/market_mover.dart';
import '../../domain/models/price_bar.dart';
import '../../domain/money/money.dart';
import '../../domain/models/stock_data.dart';

/// PSE market data from the public DragonFi API. Nothing here is stored.
@lazySingleton
class DragonFiClient {
  DragonFiClient(this._http);

  final http.Client _http;

  static const _headers = {
    'Accept': 'application/json',
    'User-Agent': 'Halia/1.0',
  };

  Future<StockData> lastClose(String symbol) async {
    final events = await _dailyEvents(symbol);
    final latest = events.last as Map<String, dynamic>;
    return StockData(
      symbol: symbol,
      latestPrice: parseApiPrice(latest['close'] ?? latest['c']),
      timestamp: DateTime.now(),
      isLastClose: true,
    );
  }

  /// Every trading day DragonFi has for [symbol], oldest first.
  Future<List<PriceBar>> dailyBars(String symbol) async {
    final bars = parseBars(await _dailyEvents(symbol));
    if (bars.isEmpty) {
      throw ValidationFailure(
        "$symbol's price history came in a form Halia can't read.",
      );
    }
    return bars;
  }

  Future<List<dynamic>> _dailyEvents(String symbol) async {
    final toSeconds = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 86400;
    final url = Uri.https('api.dragonfi.ph', '/api/Dashboard/GetBars', {
      'candleType': '1D',
      'symbol': symbol,
      'fromTime': '0',
      'toTime': '$toSeconds',
      'count': '3000',
      'delayInMinutes': '0',
    });
    final http.Response response;
    try {
      response = await _http.get(url, headers: _headers);
    } catch (e) {
      throw NetworkFailure('$symbol: ${e.runtimeType}');
    }
    if (response.statusCode != 200) {
      throw NetworkFailure('HTTP ${response.statusCode}');
    }
    final body = json.decode(response.body) as Map<String, dynamic>;
    final events = body['events'] as List<dynamic>? ?? const [];
    if (events.isEmpty) {
      throw ValidationFailure('$symbol has no price data available.');
    }
    return events;
  }

  /// GetBars events → daily bars, oldest first, one per day. Takes long
  /// (`open`) or short (`o`) field names, and a time in Unix seconds,
  /// milliseconds or an ISO date. Events without a usable time or prices
  /// are skipped.
  static List<PriceBar> parseBars(List<dynamic> events) {
    final byDay = <DateTime, PriceBar>{};
    for (final e in events) {
      if (e is! Map) continue;
      Object? pick(List<String> keys) {
        for (final k in keys) {
          if (e[k] != null) return e[k];
        }
        return null;
      }

      final day = _dayOf(
        pick(['time', 't', 'date', 'timestamp', 'dateTime', 'tradeDate']),
      );
      final open = pick(['open', 'o']);
      final high = pick(['high', 'h']);
      final low = pick(['low', 'l']);
      final close = pick(['close', 'c']);
      if (day == null || close == null) continue;
      final c = parseApiPrice(close);
      if (c <= Decimal.zero) continue;
      // A day with no trades can carry only a close.
      final o = open == null ? c : parseApiPrice(open);
      var h = high == null ? c : parseApiPrice(high);
      var l = low == null ? c : parseApiPrice(low);
      for (final v in [o, c]) {
        if (v > h) h = v;
        if (v < l) l = v;
      }
      final volume = num.tryParse('${pick(['volume', 'v']) ?? 0}') ?? 0;
      byDay[day] = PriceBar(
        day: day,
        open: o,
        high: h,
        low: l <= Decimal.zero ? c : l,
        close: c,
        volume: volume.round(),
      );
    }
    return byDay.values.toList()..sort((a, b) => a.day.compareTo(b.day));
  }

  static DateTime? _dayOf(Object? raw) {
    DateTime? at;
    if (raw is num || (raw is String && num.tryParse(raw) != null)) {
      final n = raw is num ? raw : num.parse(raw as String);
      // Seconds until the year 5138; larger numbers are milliseconds.
      final ms = n.abs() < 1e11 ? n * 1000 : n;
      // PSE trades in Manila (UTC+8), so read the date there.
      at = DateTime.fromMillisecondsSinceEpoch(
        ms.round(),
        isUtc: true,
      ).add(const Duration(hours: 8));
    } else if (raw is String) {
      at = DateTime.tryParse(raw);
    }
    return at == null ? null : DateTime(at.year, at.month, at.day);
  }

  Future<MarketMoversData> marketMovers() async {
    final url = Uri.parse(
      'https://api.dragonfi.ph/api/v2/Dashboard/ViewMarketMovers'
      '?isIndex=false&IsPera=false',
    );
    final http.Response response;
    try {
      response = await _http.get(url, headers: _headers);
    } catch (e) {
      throw NetworkFailure('market movers: ${e.runtimeType}');
    }
    if (response.statusCode != 200) {
      throw NetworkFailure('HTTP ${response.statusCode}');
    }
    return MarketMoversData.fromJson(
      json.decode(response.body) as Map<String, dynamic>,
    );
  }
}
