import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/models/crypto_board.dart';
import '../../domain/money/money.dart';
import '../bloc/stocks/crypto_market_cubit.dart';
import '../format/money_formatter.dart';
import '../icons.dart';
import 'adaptive.dart';
import 'market_heatmap.dart';
import 'treemap.dart';

/// Most coins drawn: past these a tile is too small to see.
const _maxTiles = 100;

/// "519.1M", an amount of USDT short enough for a line.
String formatUsdt(Decimal v) {
  for (final (zeros, unit) in [(9, 'B'), (6, 'M'), (3, 'K')]) {
    if (v >= Decimal.one.shift(zeros)) {
      return '${v.shift(-zeros).toStringAsFixed(1)}$unit';
    }
  }
  return v.toStringAsFixed(0);
}

/// The coins on one map, with how many rose and fell. The area is the
/// USDT traded in 24 hours, the colour the price change.
class CryptoHeatmapView extends StatelessWidget {
  const CryptoHeatmapView({
    super.key,
    required this.state,
    required this.onHideMajors,
    required this.onCoin,
    required this.status,
  });

  final CryptoMarketState state;
  final ValueChanged<bool> onHideMajors;
  final ValueChanged<CryptoQuote> onCoin;

  /// When the prices are from, or that they are being refreshed.
  final String status;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    final quiet = t.text.caption.copyWith(color: t.colors.mutedForeground);
    final coins = state.mapped;
    final breadth = cryptoBreadth(coins);
    final turnover = coins.fold(Decimal.zero, (s, q) => s + q.turnover);
    final tiles = [
      for (final q in coins.take(_maxTiles))
        if (q.turnover > Decimal.zero) q,
    ];
    final size = MediaQuery.sizeOf(context);
    final height = size.width >= Breakpoints.rail
        ? (size.height - 408).clamp(360.0, 720.0)
        : (size.width * 1.35).clamp(360.0, 560.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: MinimalInsets.horizontal16Vertical8,
          child: MinimalChipRow(
            children: [
              for (final (label, hide) in [
                ('All coins', false),
                ('Without BTC and ETH', true),
              ])
                MinimalChip(
                  label,
                  selected: state.hideMajors == hide,
                  onPressed: () => onHideMajors(hide),
                ),
            ],
          ),
        ),
        Padding(
          padding: MinimalInsets.horizontal16Vertical8,
          child: MinimalStatRow.joined(
            children: [
              MinimalStat(
                label: 'Advances',
                value: '${breadth.advances}',
                tone: MinimalTone.success,
              ),
              MinimalStat(label: 'Unchanged', value: '${breadth.unchanged}'),
              MinimalStat(
                label: 'Declines',
                value: '${breadth.declines}',
                tone: MinimalTone.destructive,
              ),
            ],
          ),
        ),
        Padding(
          padding: MinimalInsets.horizontal16Vertical8,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BreadthBar(breadth),
              const MinimalGap(MinimalSpacing.s8),
              Text(
                [
                  if (breadth.ratio case final r?)
                    'Advance/decline ratio ${r.toStringAsFixed(2)}',
                  '${formatUsdt(turnover)} USDT traded',
                  'Stablecoins left out',
                ].join(' · '),
                style: quiet,
              ),
            ],
          ),
        ),
        if (tiles.isEmpty)
          const MinimalEmptyState(
            icon: LucideIcons.chartCandlestick,
            title: 'No coins to map',
            body: 'Nothing has traded in the last 24 hours.',
          )
        else
          Padding(
            padding: MinimalInsets.horizontal16Vertical8,
            child: SizedBox(
              height: height,
              child: _Map(tiles, onCoin: onCoin),
            ),
          ),
        Padding(
          padding: MinimalInsets.horizontal16Vertical8,
          child: Wrap(
            spacing: MinimalSpacing.s16,
            runSpacing: MinimalSpacing.s8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const HeatmapLegend(),
              Text('Size: USDT traded in 24 hours', style: quiet),
              if (coins.length > _maxTiles)
                Text('$_maxTiles most traded coins shown', style: quiet),
              Text(status, style: quiet),
            ],
          ),
        ),
      ],
    );
  }
}

class _Map extends StatelessWidget {
  const _Map(this.coins, {required this.onCoin});

  /// Most traded first.
  final List<CryptoQuote> coins;
  final ValueChanged<CryptoQuote> onCoin;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final areas = squarify([
        for (final q in coins) q.turnover.toDouble(),
      ], Offset.zero & box.biggest);
      return Stack(
        children: [
          for (final (i, q) in coins.indexed)
            if (areas[i].width >= 3 && areas[i].height >= 3)
              Positioned.fromRect(
                key: ValueKey(q.symbol),
                rect: areas[i].deflate(0.5),
                child: HeatmapTile(
                  label: q.coin,
                  changePercent: q.changePercent,
                  details: [
                    if (q.name.isNotEmpty && q.name != q.coin) q.name,
                    '${MoneyFormatter.plainPrice(q.price)} USDT',
                    '${formatUsdt(q.turnover)} traded',
                  ].join(' · '),
                  onTap: () => onCoin(q),
                ),
              ),
        ],
      );
    },
  );
}
