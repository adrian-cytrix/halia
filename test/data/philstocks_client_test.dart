import 'package:flutter_test/flutter_test.dart';
import 'package:halia/data/core/philstocks_client.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/models/market_board.dart';
import 'package:halia/domain/money/money.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _body = '''
{"MarketStatus":"Close","ProjectedPriceMarketStatus":"Pre-Close","Stock":[
{"SymbolCode":"ICT","Sector":4008,"CurrentPrice":800.0,"Change":15.0,"AveragePrice":792.9,"Volume":1033460,"Value":819426920.0,"DayLow":785.0,"DayHigh":802.0,"IsBasket":"Y"},
{"SymbolCode":"MA","Sector":4006,"CurrentPrice":0.0076,"Change":-0.0001,"Volume":45000000,"Value":344500.0,"IsBasket":"N"},
{"SymbolCode":"KPPI","Sector":0,"CurrentPrice":1.35,"Change":0.0,"Volume":0,"Value":0.0,"IsBasket":"N"},
{"SymbolCode":"NOPX","Sector":4003,"CurrentPrice":0.0,"Change":0.0,"Volume":0,"Value":0.0,"IsBasket":"N"},
{"SymbolCode":null,"Sector":4003,"CurrentPrice":5.0}]}''';

void main() {
  final now = DateTime(2026, 12, 23, 17, 50);

  PhilstocksClient client(Future<http.Response> Function(http.Request) h) =>
      PhilstocksClient(MockClient(h));

  test('reads prices, sectors and index membership in one request', () async {
    late Uri asked;
    final board = await client((r) async {
      asked = r.url;
      // The service labels its JSON as a web page.
      return http.Response(
        _body,
        200,
        headers: {'content-type': 'text/html; charset=utf-8'},
      );
    }).board(now: now);

    expect(asked.queryParameters, {'sector': '0'});
    expect(board.isOpen, isFalse);
    expect(board.statusLabel, 'Market closed');
    expect(board.fetchedAt, now);
    // The row without a price and the one without a symbol are skipped.
    expect([for (final q in board.quotes) q.symbol], ['ICT', 'MA', 'KPPI']);

    final [ict, ma, kppi] = board.quotes;
    expect(ict.sector, MarketSector.services);
    expect(ict.inIndex, isTrue);
    expect(ict.turnover, Decimal.fromInt(819426920));
    expect(ict.changePercent, closeTo(1.9108, 0.0001));
    expect(ma.price, Decimal.parse('0.0076'));
    expect(ma.changePercent, closeTo(-1.2987, 0.0001));
    expect(kppi.sector, MarketSector.other);
    expect(kppi.traded, isFalse);
  });

  test('a refused request is a network failure', () {
    expect(
      client((_) async => http.Response('', 503)).board(now: now),
      throwsA(isA<NetworkFailure>()),
    );
    expect(
      client((_) => throw http.ClientException('offline')).board(now: now),
      throwsA(isA<NetworkFailure>()),
    );
  });

  test('a web page or another shape is reported, not shown as empty', () {
    for (final body in ['<html></html>', '{"Message":"Error"}', '[]']) {
      expect(
        client((_) async => http.Response(body, 200)).board(now: now),
        throwsA(isA<ValidationFailure>()),
        reason: body,
      );
    }
  });
}
