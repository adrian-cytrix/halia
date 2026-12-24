import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/data/core/bitget_client.dart';
import 'package:halia/data/core/bitget_stream.dart';
import 'package:halia/domain/models/crypto_live.dart';
import 'package:halia/domain/money/money.dart';
import 'package:halia/domain/stocks/weekly_bars.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// One connection: what the app sent, and the server's side of it.
class _Socket extends Fake implements WebSocketChannel, WebSocketSink {
  _Socket({this.refused = false});

  final bool refused;
  final sent = <String>[];
  final server = StreamController<dynamic>();
  var closed = false;

  @override
  Future<void> get ready =>
      refused ? Future.error(WebSocketChannelException()) : Future.value();

  @override
  Stream<dynamic> get stream => server.stream;

  @override
  WebSocketSink get sink => this;

  @override
  void add(Object? data) => sent.add(data! as String);

  @override
  Future<void> close([int? closeCode, String? closeReason]) async =>
      closed = true;
}

class _Sockets extends SocketOpener {
  final opened = <_Socket>[];
  var refuse = false;

  @override
  WebSocketChannel open(Uri url) {
    expect(url, BitgetStream.url);
    final s = _Socket(refused: refuse);
    opened.add(s);
    return s;
  }
}

final _start = DateTime.utc(2026, 12, 23, 13);

List<String> _candle(DateTime at, String close) => [
  '${at.millisecondsSinceEpoch}',
  '100',
  '120',
  '90',
  close,
  '3.2',
  '340',
  '340',
];

String _push(String channel, DateTime at, String close) => json.encode({
  'action': 'update',
  'arg': {'instType': 'SPOT', 'channel': channel, 'instId': 'BTCUSDT'},
  'data': [_candle(at, close)],
  'ts': 1798030800000,
});

/// Enough for the client's space between two requests.
const _spacing = Duration(milliseconds: 200);

void main() {
  late _Sockets sockets;
  late List<CryptoLive> events;
  late int fetches;

  setUp(() {
    sockets = _Sockets();
    events = [];
    fetches = 0;
  });

  BitgetStream build({bool Function()? offline}) => BitgetStream(
    BitgetClient(
      MockClient((r) async {
        fetches++;
        if (offline?.call() ?? false) throw http.ClientException('offline');
        return http.Response(
          json.encode({
            'code': '00000',
            'data': [
              _candle(_start.subtract(const Duration(hours: 1)), '99'),
              _candle(_start, '100'),
            ],
          }),
          200,
        );
      }),
    ),
    sockets,
  );

  Iterable<bool> statuses() => [
    for (final e in events)
      if (e is CryptoLiveStatus) e.connected,
  ];

  test('subscribes to the day and the hour, and reads the candles', () {
    fakeAsync((async) {
      final sub = build()
          .watch('BTCUSDT', intraday: {BarSize.hour})
          .listen(events.add);
      async.flushMicrotasks();
      final socket = sockets.opened.single;
      final asked = json.decode(socket.sent.single) as Map;
      expect(asked['op'], 'subscribe');
      expect(
        [for (final a in asked['args'] as List) (a as Map)['channel']],
        ['candle1Dutc', 'candle1H'],
      );
      // The latest candles of both are fetched, in case one was missed.
      async.elapse(_spacing);
      expect(fetches, 2);
      expect(events.whereType<CryptoLiveBars>(), hasLength(2));

      events.clear();
      socket.server
        ..add('{"event":"subscribe","arg":{"channel":"candle1H"}}')
        ..add('pong')
        ..add('{broken')
        ..add(_push('candle1H', _start, '101.5'))
        ..add(_push('candle1Dutc', DateTime.utc(2026, 12, 23), '101.5'));
      async.flushMicrotasks();
      expect(events.first, const CryptoLiveStatus(connected: true));
      final [hour, day] = events.whereType<CryptoLiveBars>().toList();
      expect((hour.size, hour.bars.single.day), (BarSize.hour, _start));
      expect(hour.bars.single.close, Decimal.parse('101.5'));
      expect(
        (day.size, day.bars.single.day),
        (BarSize.day, DateTime(2026, 12, 23)),
      );

      sub.cancel();
      async.flushMicrotasks();
      expect(socket.closed, isTrue);
      async.elapse(const Duration(minutes: 5));
      expect(sockets.opened, hasLength(1));
      expect(async.pendingTimers, isEmpty);
    });
  });

  test('reconnects after a drop, and fetches what it missed', () {
    fakeAsync((async) {
      final sub = build().watch('BTCUSDT').listen(events.add);
      async.flushMicrotasks();
      sockets.opened.single.server.add(
        _push('candle1Dutc', DateTime.utc(2026, 12, 23), '101'),
      );
      async.flushMicrotasks();
      sockets.opened.single.server.close();
      async.flushMicrotasks();
      expect(statuses(), [true, false]);
      expect(fetches, 1);
      async.elapse(const Duration(seconds: 1));
      expect(sockets.opened, hasLength(2));
      expect(fetches, 2);
      sub.cancel();
      async.flushMicrotasks();
    });
  });

  test('a silent connection is dropped; one that answers pings is kept', () {
    fakeAsync((async) {
      final sub = build().watch('BTCUSDT').listen(events.add);
      async.flushMicrotasks();
      final first = sockets.opened.single;
      for (var i = 0; i < 4; i++) {
        async.elapse(BitgetStream.pingEvery);
        expect(first.sent.last, 'ping');
        first.server.add('pong');
        async.flushMicrotasks();
      }
      expect(first.closed, isFalse);
      // No more answers, as after the computer slept.
      async.elapse(BitgetStream.pingEvery * 2);
      expect(first.closed, isTrue);
      async.elapse(const Duration(seconds: 1));
      expect(sockets.opened, hasLength(2));
      sub.cancel();
      async.elapse(_spacing);
      expect(async.pendingTimers, isEmpty);
    });
  });

  test('refused connections and failed fetches are tried less and less', () {
    fakeAsync((async) {
      sockets.refuse = true;
      var offline = false;
      final sub = build(offline: () => offline)
          .watch('BTCUSDT')
          .listen(events.add);
      async.elapse(const Duration(minutes: 5));
      expect(statuses(), everyElement(isFalse));
      // 1, 2, 4, 8, 16, then every 30 seconds.
      expect(sockets.opened.length, inInclusiveRange(12, 16));

      // Connected, but the missed candles can't be fetched: start over.
      sockets.refuse = false;
      offline = true;
      final before = sockets.opened.length;
      async.elapse(const Duration(seconds: 61));
      expect(sockets.opened.length, greaterThan(before));
      expect(sockets.opened[before].closed, isTrue);
      sub.cancel();
      async.elapse(_spacing);
      expect(async.pendingTimers, isEmpty);
    });
  });
}
