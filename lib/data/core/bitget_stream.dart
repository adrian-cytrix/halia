import 'dart:async';
import 'dart:convert';

import 'package:injectable/injectable.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../domain/models/crypto_live.dart';
import '../../domain/stocks/weekly_bars.dart';
import 'bitget_client.dart';

/// Opens WebSockets; replaced in tests.
@lazySingleton
class SocketOpener {
  WebSocketChannel open(Uri url) => WebSocketChannel.connect(url);
}

/// A pair's live candles from Bitget's public WebSocket, which needs no
/// account or key. Reconnects by itself for as long as it is listened to.
@lazySingleton
class BitgetStream {
  BitgetStream(this._client, this._sockets);

  final BitgetClient _client;
  final SocketOpener _sockets;

  static final url = Uri.parse('wss://ws.bitget.com/v2/ws/public');

  /// Bitget wants a "ping" every 30 seconds and answers "pong".
  static const pingEvery = Duration(seconds: 25);

  /// Longest wait between two tries to connect.
  static const maxWait = Duration(seconds: 30);

  static const _connectTimeout = Duration(seconds: 15);

  /// The daily candle of [symbol], and its [intraday] ones.
  /// Every time it connects, the latest candles are fetched too, so none
  /// is missing after a dropped connection or a sleeping computer.
  Stream<CryptoLive> watch(String symbol, {Set<BarSize> intraday = const {}}) {
    late final StreamController<CryptoLive> out;
    var stopped = false;
    // Ends the current connection, or the wait for the next one.
    void Function()? interrupt;

    Future<void> run() async {
      var wait = const Duration(seconds: 1);
      while (!stopped) {
        final worked = await _connection(
          symbol,
          [BarSize.day, ...intraday],
          (e) => stopped ? null : out.add(e),
          (stop) => interrupt = stop,
        );
        if (stopped) return;
        out.add(const CryptoLiveStatus(connected: false));
        if (worked) wait = const Duration(seconds: 1);
        final pause = Completer<void>();
        final timer = Timer(wait, pause.complete);
        interrupt = () {
          timer.cancel();
          if (!pause.isCompleted) pause.complete();
        };
        await pause.future;
        wait = wait * 2 > maxWait ? maxWait : wait * 2;
      }
    }

    out = StreamController<CryptoLive>(
      onListen: () => unawaited(run()),
      onCancel: () {
        stopped = true;
        interrupt?.call();
      },
    );
    return out.stream;
  }

  /// One connection, from opening to its end; whether it gave any prices.
  Future<bool> _connection(
    String symbol,
    List<BarSize> sizes,
    void Function(CryptoLive) add,
    void Function(void Function() stop) onStop,
  ) async {
    final done = Completer<void>();
    void end() {
      if (!done.isCompleted) done.complete();
    }

    onStop(end);
    final WebSocketChannel socket;
    try {
      socket = _sockets.open(url);
    } catch (_) {
      return false;
    }
    var worked = false;
    var heard = true;
    Timer? ping;
    final messages = socket.stream.listen(
      (message) {
        heard = true;
        final live = parse(message);
        if (live == null) return;
        if (!worked) {
          worked = true;
          add(const CryptoLiveStatus(connected: true));
        }
        add(live);
      },
      // The try after this one is the answer to an error.
      onError: (Object _) => end(),
      onDone: end,
    );
    try {
      await Future.any([socket.ready.timeout(_connectTimeout), done.future]);
      if (!done.isCompleted) {
        socket.sink.add(
          json.encode({
            'op': 'subscribe',
            'args': [
              for (final s in sizes)
                {'instType': 'SPOT', 'channel': _channels[s], 'instId': symbol},
            ],
          }),
        );
        ping = Timer.periodic(pingEvery, (_) {
          // Nothing since the last ping, not even its answer: it's dead.
          if (!heard) return end();
          heard = false;
          socket.sink.add('ping');
        });
        for (final s in sizes) {
          unawaited(_catchUp(symbol, s, done, add));
        }
        await done.future;
      }
    } catch (_) {
      // Refused or timed out: reported as not connected, then tried again.
    } finally {
      end();
      ping?.cancel();
      unawaited(messages.cancel());
      unawaited(socket.sink.close().then((_) {}, onError: (Object _) {}));
    }
    return worked;
  }

  /// Fetches the latest candles of [size]; without them the connection
  /// starts over, as a gap could be left behind.
  Future<void> _catchUp(
    String symbol,
    BarSize size,
    Completer<void> done,
    void Function(CryptoLive) add,
  ) async {
    try {
      final bars = await _client.latestBars(symbol, size);
      if (!done.isCompleted) add(CryptoLiveBars(size, bars));
    } catch (_) {
      if (!done.isCompleted) done.complete();
    }
  }

  static const _channels = {
    BarSize.second: 'candle1s',
    BarSize.minute: 'candle1m',
    BarSize.threeMinutes: 'candle3m',
    BarSize.fiveMinutes: 'candle5m',
    BarSize.fifteenMinutes: 'candle15m',
    BarSize.thirtyMinutes: 'candle30m',
    BarSize.hour: 'candle1H',
    BarSize.fourHours: 'candle4H',
    // Cut at midnight UTC, like the history.
    BarSize.sixHours: 'candle6Hutc',
    BarSize.twelveHours: 'candle12Hutc',
    BarSize.day: 'candle1Dutc',
  };

  /// A candle message → its bars; null for anything else ("pong", the
  /// answer to a subscription, a message that can't be read).
  static CryptoLiveBars? parse(Object? message) {
    if (message is! String || !message.startsWith('{')) return null;
    final Object? body;
    try {
      body = json.decode(message);
    } on FormatException {
      return null;
    }
    if (body is! Map || body['data'] is! List) return null;
    final arg = body['arg'];
    final channel = arg is Map ? arg['channel'] : null;
    for (final MapEntry(key: size, value: name) in _channels.entries) {
      if (name != channel) continue;
      final bars = BitgetClient.parseBars(
        body['data'] as List,
        intraday: size.intraday,
      )..sort((a, b) => a.day.compareTo(b.day));
      return bars.isEmpty ? null : CryptoLiveBars(size, bars);
    }
    return null;
  }
}
