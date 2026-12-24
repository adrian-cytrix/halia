import 'package:injectable/injectable.dart';

import '../../domain/clock.dart';
import '../../domain/models/crypto_board.dart';
import '../../domain/models/crypto_live.dart';
import '../../domain/models/price_bar.dart';
import '../../domain/repositories/crypto_repository.dart';
import '../../domain/stocks/weekly_bars.dart';
import '../core/bitget_client.dart';
import '../core/bitget_stream.dart';

@LazySingleton(as: CryptoRepository)
final class BitgetCryptoRepository implements CryptoRepository {
  BitgetCryptoRepository(this._client, this._stream, this._clock);

  final BitgetClient _client;
  final BitgetStream _stream;
  final Clock _clock;

  @override
  Future<CryptoBoard> getBoard() async =>
      CryptoBoard(quotes: await _client.quotes(), fetchedAt: _clock.now());

  @override
  Future<List<PriceBar>> getDailyBars(String symbol) =>
      _client.dailyBars(symbol);

  @override
  Future<List<PriceBar>> getIntradayBars(String symbol, BarSize size) =>
      _client.intradayBars(symbol, size.source);

  @override
  Stream<CryptoLive> watch(String symbol, {Set<BarSize> intraday = const {}}) =>
      _stream.watch(symbol, intraday: {for (final s in intraday) s.source});
}
