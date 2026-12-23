import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:injectable/injectable.dart';

import '../../domain/failures.dart';
import '../../domain/models/market_board.dart';
import '../../domain/models/market_mover.dart' show parseApiPrice;

/// The whole PSE price board from Philstocks' public price page, in one
/// request. Nothing here is stored.
@lazySingleton
class PhilstocksClient {
  PhilstocksClient(this._http);

  final http.Client _http;

  static final _url = Uri.https(
    'my.philstocks.ph',
    '/Launchers/ProjectedPrice/data/prices',
    {'sector': '0'},
  );

  Future<MarketBoard> board({required DateTime now}) async {
    final http.Response response;
    try {
      response = await _http
          .get(
            _url,
            headers: const {
              'Accept': 'application/json',
              'User-Agent': 'Halia/1.0',
            },
          )
          .timeout(const Duration(seconds: 20));
    } catch (e) {
      throw NetworkFailure('market board: ${e.runtimeType}');
    }
    if (response.statusCode != 200) {
      throw NetworkFailure('HTTP ${response.statusCode}');
    }
    // The service answers with a web page instead when it is down.
    try {
      return parseBoard(json.decode(response.body), now: now);
    } on FormatException {
      throw const ValidationFailure(
        "Today's prices came in a form Halia can't read.",
      );
    }
  }

  /// The service's answer → [MarketBoard]. Rows without a symbol or a
  /// price are skipped.
  static MarketBoard parseBoard(Object? body, {required DateTime now}) {
    if (body is! Map || body['Stock'] is! List) {
      throw const FormatException('no Stock list');
    }
    final quotes = <MarketQuote>[];
    for (final row in body['Stock'] as List) {
      if (row is! Map) continue;
      final symbol = '${row['SymbolCode'] ?? ''}'.trim();
      final price = parseApiPrice(row['CurrentPrice']);
      if (symbol.isEmpty || price.sign <= 0) continue;
      quotes.add(
        MarketQuote(
          symbol: symbol,
          sector: _sectorOf(row['Sector']),
          price: price,
          change: parseApiPrice(row['Change']),
          volume: num.tryParse('${row['Volume']}')?.round() ?? 0,
          turnover: parseApiPrice(row['Value']),
          inIndex: row['IsBasket'] == 'Y',
        ),
      );
    }
    return MarketBoard(
      status: '${body['MarketStatus'] ?? ''}'.trim(),
      quotes: quotes,
      fetchedAt: now,
    );
  }

  static MarketSector _sectorOf(Object? code) => switch ('$code') {
    '4003' => MarketSector.financials,
    '4004' => MarketSector.holding,
    '4005' => MarketSector.industrial,
    '4006' => MarketSector.mining,
    '4007' => MarketSector.property,
    '4008' => MarketSector.services,
    _ => MarketSector.other,
  };
}
