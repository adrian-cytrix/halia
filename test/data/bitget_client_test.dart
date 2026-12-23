import 'dart:convert';
import 'dart:math' as math;

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/data/core/bitget_client.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/money/money.dart';
import 'package:halia/domain/stocks/weekly_bars.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _instruments = '''
{"code":"00000","data":[
{"symbol":"BTCUSDT","symbolType":"crypto","fullName":"Bitcoin"},
{"symbol":"PEPEUSDT","symbolType":"crypto","fullName":"Pepe"},
{"symbol":"ETHBTC","symbolType":"crypto","fullName":"Ethereum"},
{"symbol":"DEADUSDT","symbolType":"crypto","fullName":"Dead"},
{"symbol":"RSPYUSDT","symbolType":"stock","fullName":"SPDR S&P 500 ETF"}]}''';

const _tickers = '''
{"code":"00000","msg":"success","requestTime":1700532903782,"data":[
{"open":"37202.46","symbol":"BTCUSDT","high24h":"37744.75","low24h":"36666","lastPr":"37583.69","quoteVolume":"519127705.303","baseVolume":"13907.0386","usdtVolume":"519127705.302908","ts":"1700532903261","change24h":"0.00321"},
{"symbol":"RSPYUSDT","lastPr":"729.35","usdtVolume":"24022869174.7","change24h":"0.00021"},
{"symbol":"PEPEUSDT","lastPr":"0.0000085312","usdtVolume":"1000","change24h":"-0.05"},
{"symbol":"ETHBTC","lastPr":"0.05","usdtVolume":"1000","change24h":"0"},
{"symbol":"DEADUSDT","lastPr":"0","usdtVolume":"0","change24h":"0"}]}''';

void main() {
  BitgetClient client(Future<http.Response> Function(http.Request) h) =>
      BitgetClient(MockClient(h));

  test('reads the priced USDT pairs, without tokenized stocks', () async {
    final asked = <Uri>[];
    final quotes = await client((r) async {
      asked.add(r.url);
      return http.Response(
        r.url.path.endsWith('instruments') ? _instruments : _tickers,
        200,
      );
    }).quotes();

    expect({for (final u in asked) u.host}, {'api.bitget.com'});
    expect(asked, hasLength(2));
    expect([for (final q in quotes) q.coin], ['BTC', 'PEPE']);
    expect(quotes.first.name, 'Bitcoin');
    expect(quotes.first.price, Decimal.parse('37583.69'));
    expect(quotes.first.changePercent, closeTo(0.321, 1e-9));
    expect(quotes.first.turnover, Decimal.parse('519127705.302908'));
    expect(quotes.last.price, Decimal.parse('0.0000085312'));
  });

  test('joins pages of daily bars until the history runs out', () async {
    // 1500 days, answered like the service: up to `limit` days, oldest
    // first; the history leaves out the day in progress, the last one.
    final first = DateTime.utc(2022, 11, 15);
    final days = [for (var i = 0; i < 1500; i++) first.add(Duration(days: i))];
    var requests = 0;
    final today = days.last;
    final bars = await client((r) async {
      requests++;
      final q = r.url.queryParameters;
      expect(q['symbol'], 'BTCUSDT');
      expect(q['granularity'], '1Dutc');
      final history = r.url.path.endsWith('history-candles');
      final end = int.parse(q['endTime'] ?? '${today.millisecondsSinceEpoch}');
      final until = [
        for (final d in days)
          if (d.millisecondsSinceEpoch <= end && !(history && d == today)) d,
      ];
      final limit = math.min(int.parse(q['limit']!), history ? 200 : 300);
      final page = until.skip(until.length > limit ? until.length - limit : 0);
      return http.Response(
        json.encode({
          'code': '00000',
          'data': [
            for (final d in page)
              [
                '${d.millisecondsSinceEpoch}',
                '10',
                '12.5',
                '9.5',
                '11',
                '0.4',
                '4.4',
                '4.4',
              ],
          ],
        }),
        200,
      );
    }).dailyBars('BTCUSDT');

    expect(requests, 11);
    expect(bars, hasLength(1500));
    expect(bars.first.day, DateTime(2022, 11, 15));
    expect(bars.last.day, DateTime(2026, 12, 23));
    // No day is missing or repeated.
    for (var i = 1; i < bars.length; i++) {
      final d = bars[i - 1].day;
      expect(bars[i].day, DateTime(d.year, d.month, d.day + 1));
    }
    expect(bars.last.high, Decimal.parse('12.5'));
    expect(bars.last.low, Decimal.parse('9.5'));
    expect(bars.last.close, Decimal.fromInt(11));
    // Coins trade in fractions.
    expect(bars.last.volume, allOf(greaterThan(0), lessThan(1)));
  });

  test('hourly bars keep the time they open, and stop at the limit', () async {
    // 3500 four-hour bars; the last one is still trading.
    const length = Duration(hours: 4);
    final last = DateTime.utc(2026, 12, 23, 12);
    final starts = [for (var i = 3499; i >= 0; i--) last.subtract(length * i)];
    final asked = <String>[];
    final bars = await client((r) async {
      final q = r.url.queryParameters;
      asked.add(q['granularity']!);
      final history = r.url.path.endsWith('history-candles');
      final end = int.parse(q['endTime'] ?? '${last.millisecondsSinceEpoch}');
      final until = [
        for (final d in starts)
          if (d.millisecondsSinceEpoch <= end && !(history && d == last)) d,
      ];
      final limit = math.min(int.parse(q['limit']!), history ? 200 : 1000);
      return http.Response(
        json.encode({
          'code': '00000',
          'data': [
            for (final d in until.skip(math.max(0, until.length - limit)))
              ['${d.millisecondsSinceEpoch}', '10', '12', '9', '11', '3', '33'],
          ],
        }),
        200,
      );
    }).intradayBars('BTCUSDT', BarSize.fourHours);

    expect(asked.toSet(), {'4h'});
    expect(asked, hasLength(11));
    // The latest 1000, then ten pages of 200 that overlap by one.
    expect(bars, hasLength(1000 + 10 * 199));
    expect(bars.last.day, last);
    for (var i = 1; i < bars.length; i++) {
      expect(bars[i].day.difference(bars[i - 1].day), length);
    }
  });

  test('1-second bars come from the latest trades, page by page', () async {
    // Two trades a second, five minutes back; Bitget lists the newest
    // first and repeats the edge of a page.
    final last = DateTime.utc(2026, 12, 24, 7).millisecondsSinceEpoch;
    final trades = [
      for (var i = 0; i < 4000; i++)
        {
          'tradeId': '${9000 - i}',
          'price': '${100 + (i.isEven ? 1 : 0)}',
          'size': '0.5',
          'ts': '${last - i * 500}',
        },
    ];
    final asked = <String?>[];
    final bars = await client((r) async {
      expect(r.url.path, '/api/v2/spot/market/fills-history');
      final before = r.url.queryParameters['idLessThan'];
      asked.add(before);
      final from = before == null
          ? 0
          : trades.indexWhere((t) => t['tradeId'] == before);
      return http.Response(
        json.encode({
          'code': '00000',
          'data': trades.skip(from).take(1000).toList(),
        }),
        200,
      );
    }).intradayBars('BTCUSDT', BarSize.second);

    // Two pages are 1,000 seconds, past the 15 minutes wanted.
    expect(asked, [null, '8001']);
    expect(bars, hasLength(15 * 60));
    expect(bars.last.day.millisecondsSinceEpoch, last);
    for (var i = 1; i < bars.length; i++) {
      expect(bars[i].day.difference(bars[i - 1].day).inSeconds, 1);
    }
    expect(bars[5].volume, 1);
  });

  test('a second without trades stays at the price before it', () {
    Map<String, String> trade(int ms, String price) => {
      'price': price,
      'size': '2',
      'ts': '$ms',
    };
    final bars = BitgetClient.parseTrades([
      trade(14200, '12'),
      trade(14200, '9'),
      trade(11900, '11'),
      trade(11000, '8'),
      trade(10500, '10'),
      'nonsense',
    ], span: const Duration(minutes: 1));
    // The oldest second may be missing trades.
    expect([for (final b in bars) b.day.second], [11, 12, 13, 14]);
    expect(
      [
        for (final b in bars)
          [
            for (final p in [b.open, b.high, b.low, b.close]) '$p',
          ].join(' '),
      ],
      ['10 11 8 11', '11 11 11 11', '11 11 11 11', '11 12 9 12'],
    );
    expect([for (final b in bars) b.volume], [4, 0, 0, 4]);
    expect(
      BitgetClient.parseTrades(const [], span: const Duration(minutes: 1)),
      isEmpty,
    );
  });

  group('too many requests', () {
    const refusal = '{"code":"429","msg":"Too Many Requests","data":null}';

    /// Bitget with [bars] days of history, which refuses more than five
    /// requests in the same quarter of a second, and all of them while
    /// [busy].
    ({BitgetClient client, List<Duration> asked, List<Duration> refused})
    strict(FakeAsync async, {bool Function()? busy}) {
      final asked = <Duration>[];
      final refused = <Duration>[];
      final last = DateTime.utc(2026, 12, 23);
      final c = client((r) async {
        final now = async.elapsed;
        final recent = asked.where(
          (t) => now - t < const Duration(milliseconds: 250),
        );
        final over = recent.length >= 5 || (busy?.call() ?? false);
        asked.add(now);
        if (over) {
          refused.add(now);
          return http.Response(refusal, 429);
        }
        final q = r.url.queryParameters;
        final end = DateTime.fromMillisecondsSinceEpoch(
          int.parse(q['endTime'] ?? '${last.millisecondsSinceEpoch}'),
          isUtc: true,
        );
        return http.Response(
          json.encode({
            'code': '00000',
            'data': [
              for (var i = 0; i < int.parse(q['limit']!); i++)
                if (end.subtract(Duration(days: i)) case final d
                    when d.year >= 2020)
                  ['${d.millisecondsSinceEpoch}', '2', '3', '1', '2', '5', '9'],
            ],
          }),
          200,
        );
      });
      return (client: c, asked: asked, refused: refused);
    }

    test('two coins opened together stay under the limit', () {
      fakeAsync((async) {
        final s = strict(async);
        final days = <int>[];
        for (final coin in ['ETHUSDT', 'BTCUSDT']) {
          s.client.dailyBars(coin).then((b) => days.add(b.length));
        }
        async.elapse(const Duration(seconds: 6));
        expect(days, hasLength(2));
        expect(days.toSet(), hasLength(1));
        expect(days.first, greaterThan(2500));
        expect(s.refused, isEmpty);
      });
    });

    test('a refusal holds everything for a while, then goes on', () {
      fakeAsync((async) {
        final s = strict(
          async,
          busy: () => async.elapsed < const Duration(milliseconds: 1500),
        );
        List<Object?>? bars;
        s.client.dailyBars('ETHUSDT').then((b) => bars = b);
        async.elapse(const Duration(seconds: 10));
        expect(bars, isNotEmpty);
        // At once, then after 1 second, then after 2 more.
        expect(s.refused, [Duration.zero, const Duration(seconds: 1)]);
        expect(s.asked[2], const Duration(seconds: 3));
      });
    });

    test('it gives up after three more tries, and says why', () {
      fakeAsync((async) {
        final s = strict(async, busy: () => true);
        Object? error;
        s.client
            .dailyBars('ETHUSDT')
            .then(
              (_) {},
              onError: (Object e) {
                error = e;
              },
            );
        async.elapse(const Duration(seconds: 30));
        expect(s.asked, hasLength(4));
        expect(error, isA<ServiceFailure>());
        expect((error! as ServiceFailure).userMessage, contains('too many'));
      });
    });
  });

  test("the service's refusal is shown with its reason", () {
    expect(
      client(
        (_) async => http.Response(
          '{"code":"40034","msg":"Parameter does not exist","data":null}',
          400,
        ),
      ).dailyBars('NOPEUSDT'),
      throwsA(
        isA<ServiceFailure>().having(
          (f) => f.userMessage,
          'message',
          'Bitget: Parameter does not exist',
        ),
      ),
    );
  });

  test('no connection, and answers of another shape, are failures', () {
    expect(
      client((_) => throw http.ClientException('offline')).quotes(),
      throwsA(isA<NetworkFailure>()),
    );
    expect(
      client((_) async => http.Response('<html>', 503)).quotes(),
      throwsA(isA<NetworkFailure>()),
    );
    expect(
      client((_) async => http.Response('<html>', 200)).quotes(),
      throwsA(isA<ValidationFailure>()),
    );
  });
}
