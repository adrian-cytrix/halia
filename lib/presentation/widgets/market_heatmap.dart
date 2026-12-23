import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/models/market_board.dart';
import '../../domain/money/money.dart';
import '../format/money_formatter.dart';
import 'treemap.dart';

/// The change, in percent, that takes the full colour.
const kHeatmapFullChange = 5.0;

/// "+1.91%", "-0.50%", "0.00%".
String formatChangePercent(double v) {
  final s = v.toStringAsFixed(2);
  if (s == '-0.00') return '0.00%';
  return '${v > 0 && s != '0.00' ? '+' : ''}$s%';
}

/// "₱4.52B", "₱819.4M", "₱3,970.10": a peso total short enough for a line.
String formatTurnover(Decimal v) {
  for (final (size, unit, digits) in [
    (Decimal.fromInt(1000000000), 'B', 2),
    (Decimal.fromInt(1000000), 'M', 1),
  ]) {
    if (v >= size) {
      return '₱${(v / size).toDecimal(scaleOnInfinitePrecision: 6).toStringAsFixed(digits)}$unit';
    }
  }
  return MoneyFormatter.format(Money.rounded(v, Currency.php));
}

/// The fill for a price change: the theme's quiet fill at zero, through to
/// its gain or loss colour at [kHeatmapFullChange]. Any move at all gets a
/// visible tint.
Color heatmapFill(MinimalColors c, double percent) {
  if (percent == 0) return c.muted;
  final strength = math.min(percent.abs() / kHeatmapFullChange, 1.0);
  return Color.lerp(
    c.muted,
    percent > 0 ? c.success : c.destructive,
    0.2 + 0.8 * strength,
  )!;
}

/// Whichever of the theme's inks reads better on [fill].
Color heatmapInk(MinimalColors c, Color fill) {
  double contrast(Color ink) {
    final a = ink.computeLuminance() + 0.05;
    final b = fill.computeLuminance() + 0.05;
    return a > b ? a / b : b / a;
  }

  return contrast(c.foreground) >= contrast(c.textInverse)
      ? c.foreground
      : c.textInverse;
}

/// Stocks as tiles: the area is the pesos traded today, the colour the
/// price change. With more than one sector the tiles are grouped, and a
/// sector's name opens it alone.
class MarketHeatmap extends StatelessWidget {
  const MarketHeatmap({
    super.key,
    required this.quotes,
    required this.height,
    required this.onStock,
    required this.onSector,
  });

  final List<MarketQuote> quotes;
  final double height;
  final ValueChanged<MarketQuote> onStock;
  final ValueChanged<MarketSector> onSector;

  static double _weight(MarketQuote q) => q.turnover.toDouble();

  @override
  Widget build(BuildContext context) {
    final bySector = <MarketSector, List<MarketQuote>>{};
    for (final q in quotes) {
      if (q.traded && q.turnover > Decimal.zero) {
        (bySector[q.sector] ??= []).add(q);
      }
    }
    final groups = [
      for (final e in bySector.entries)
        (
          sector: e.key,
          quotes: e.value..sort((a, b) => b.turnover.compareTo(a.turnover)),
          weight: e.value.fold<double>(0, (s, q) => s + _weight(q)),
        ),
    ]..sort((a, b) => b.weight.compareTo(a.weight));
    final grouped = groups.length > 1;
    final label = context.minimalTheme.text.caption.semibold;
    final header =
        MediaQuery.textScalerOf(context).scale(label.fontSize ?? 12) * 1.5 + 4;

    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, box) {
          final areas = squarify([
            for (final g in groups) g.weight,
          ], Offset.zero & box.biggest);
          final children = <Widget>[];
          for (final (i, g) in groups.indexed) {
            var area = grouped ? areas[i].deflate(2) : areas[i];
            if (area.width < 2 || area.height < 2) continue;
            if (grouped && area.height > header * 2 && area.width > 56) {
              children.add(
                Positioned.fromRect(
                  rect: Rect.fromLTWH(area.left, area.top, area.width, header),
                  child: _SectorName(
                    g.sector,
                    style: label,
                    onTap: () => onSector(g.sector),
                  ),
                ),
              );
              area = Rect.fromLTRB(
                area.left,
                area.top + header,
                area.right,
                area.bottom,
              );
            }
            final tiles = squarify([
              for (final q in g.quotes) _weight(q),
            ], area);
            for (final (j, q) in g.quotes.indexed) {
              final r = tiles[j];
              // Too small to see or press; the sector's own view shows it.
              if (r.width < 3 || r.height < 3) continue;
              children.add(
                Positioned.fromRect(
                  key: ValueKey(q.symbol),
                  rect: r.deflate(0.5),
                  child: HeatmapTile(
                    label: q.symbol,
                    changePercent: q.changePercent,
                    details:
                        '${MoneyFormatter.price(q.price)} · '
                        '${formatTurnover(q.turnover)} traded',
                    onTap: () => onStock(q),
                  ),
                ),
              );
            }
          }
          return Stack(children: children);
        },
      ),
    );
  }
}

class _SectorName extends StatelessWidget {
  const _SectorName(this.sector, {required this.style, required this.onTap});

  final MarketSector sector;
  final TextStyle style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            sector.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style.copyWith(
              color: context.minimalTheme.colors.mutedForeground,
            ),
          ),
        ),
      ),
    ),
  );
}

/// One stock or coin on a map, coloured by its price change. Hovering
/// shows [details] under the name and change.
class HeatmapTile extends StatelessWidget {
  const HeatmapTile({
    super.key,
    required this.label,
    required this.changePercent,
    required this.details,
    required this.onTap,
  });

  final String label;
  final double changePercent;
  final String details;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    final change = formatChangePercent(changePercent);
    final fill = heatmapFill(t.colors, changePercent);
    final ink = heatmapInk(t.colors, fill);
    final message = '$label  $change\n$details';
    return MinimalTooltip(
      message: message,
      waitDuration: const Duration(milliseconds: 150),
      child: Semantics(
        button: true,
        label: message,
        excludeSemantics: true,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: ColoredBox(
              color: fill,
              child: LayoutBuilder(
                builder: (context, box) => _text(context, box, change, ink),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The symbol, with the change under it where both fit; nothing where
  /// neither would be readable.
  Widget _text(
    BuildContext context,
    BoxConstraints box,
    String change,
    Color ink,
  ) {
    final text = context.minimalTheme.text;
    final big = box.maxWidth > 110 && box.maxHeight > 70;
    final symbol = (big ? text.h3 : text.caption.semibold).copyWith(color: ink);
    final under = (big ? text.bodySmall : text.caption).copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
      color: ink,
    );
    final scaler = MediaQuery.textScalerOf(context);
    Size measure(String s, TextStyle style) {
      final p = TextPainter(
        text: TextSpan(text: s, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final size = p.size;
      p.dispose();
      return size;
    }

    final s = measure(label, symbol);
    if (s.width + 4 > box.maxWidth || s.height > box.maxHeight) {
      return const SizedBox.expand();
    }
    final c = measure(change, under);
    final both =
        c.width + 4 <= box.maxWidth && s.height + c.height <= box.maxHeight;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, maxLines: 1, softWrap: false, style: symbol),
          if (both) Text(change, maxLines: 1, softWrap: false, style: under),
        ],
      ),
    );
  }
}

/// The colour scale under the map, from a full loss to a full gain.
class HeatmapLegend extends StatelessWidget {
  const HeatmapLegend({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    final style = t.text.caption.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
      color: t.colors.mutedForeground,
    );
    final full = kHeatmapFullChange.round();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('-$full%', style: style),
        const MinimalGap(MinimalSpacing.s8),
        for (var p = -kHeatmapFullChange; p <= kHeatmapFullChange; p += 1.25)
          Flexible(
            child: SizedBox(
              width: 14,
              height: 10,
              child: ColoredBox(color: heatmapFill(t.colors, p)),
            ),
          ),
        const MinimalGap(MinimalSpacing.s8),
        Text('+$full%', style: style),
      ],
    );
  }
}

/// Advances, unchanged and declines as shares of one bar, in the map's
/// colours. The figures beside it carry the numbers.
class BreadthBar extends StatelessWidget {
  const BreadthBar(this.breadth, {super.key});

  final MarketBreadth breadth;

  @override
  Widget build(BuildContext context) {
    final c = context.minimalTheme.colors;
    final parts = [
      (breadth.advances, c.success),
      (breadth.unchanged, c.borderStrong),
      (breadth.declines, c.destructive),
    ].where((p) => p.$1 > 0).toList();
    return Semantics(
      label:
          '${breadth.advances} advancing, ${breadth.unchanged} unchanged, '
          '${breadth.declines} declining',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          height: 8,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (parts.isEmpty) Expanded(child: ColoredBox(color: c.muted)),
              for (final (i, (count, color)) in parts.indexed) ...[
                if (i > 0) const SizedBox(width: 2),
                Expanded(
                  flex: count,
                  child: ColoredBox(color: color),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
