import 'package:equatable/equatable.dart';

import '../stocks/weekly_bars.dart';
import 'price_bar.dart';

/// What a coin's live prices report while its chart is open.
sealed class CryptoLive extends Equatable {
  const CryptoLive();
}

/// The latest [bars] of [size], oldest first: usually just the one still
/// trading, or a run of them after connecting, to fill in what was missed.
final class CryptoLiveBars extends CryptoLive {
  const CryptoLiveBars(this.size, this.bars);

  final BarSize size;
  final List<PriceBar> bars;

  @override
  List<Object?> get props => [size, bars];
}

/// Prices started coming in ([connected]), or stopped until the next try.
final class CryptoLiveStatus extends CryptoLive {
  const CryptoLiveStatus({required this.connected});

  final bool connected;

  @override
  List<Object?> get props => [connected];
}
