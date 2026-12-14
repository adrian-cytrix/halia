import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:injectable/injectable.dart';

import '../../domain/failures.dart';
import '../../domain/models/market_mover.dart';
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

  Future<StockData> latestPrice(String symbol) async {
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
    final latest = events.last as Map<String, dynamic>;
    return StockData(
      symbol: symbol,
      latestPrice: parseApiPrice(latest['close'] ?? latest['c']),
      timestamp: DateTime.now(),
    );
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
