import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/stocks/chart_market.dart';
import '../../domain/stocks/weekly_bars.dart';
import '../bloc/stocks/chart_intervals_cubit.dart';
import '../icons.dart';
import 'toggle_rows.dart';

/// "5m", "4h", "1D": an interval as Bitget and TradingView write it, with a
/// small m for minutes and a capital M for months.
String intervalLabel(BarSize size) => switch (size) {
  BarSize.line => 'Time',
  BarSize.second => '1s',
  BarSize.minute => '1m',
  BarSize.twoMinutes => '2m',
  BarSize.threeMinutes => '3m',
  BarSize.fiveMinutes => '5m',
  BarSize.fifteenMinutes => '15m',
  BarSize.thirtyMinutes => '30m',
  BarSize.hour => '1h',
  BarSize.twoHours => '2h',
  BarSize.fourHours => '4h',
  BarSize.sixHours => '6h',
  BarSize.eightHours => '8h',
  BarSize.twelveHours => '12h',
  BarSize.day => '1D',
  BarSize.threeDays => '3D',
  BarSize.week => '1W',
  BarSize.month => '1M',
  BarSize.quarter => '3M',
};

/// "5 minutes", or what the line is.
String _spoken(BarSize size) =>
    size == BarSize.line ? 'Time, a line of the price' : size.label;

/// The favourite intervals side by side, and a button for all of them.
class IntervalPicker extends StatelessWidget {
  const IntervalPicker({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final BarSize selected;
  final ValueChanged<BarSize> onSelected;

  @override
  Widget build(BuildContext context) {
    final favourites = context.watch<ChartIntervalsCubit>().state.favourites;
    final shown = [
      for (final s in BarSize.of(ChartMarket.crypto))
        if (favourites.contains(s)) s,
    ];
    final other = !favourites.contains(selected);
    return Wrap(
      spacing: MinimalSpacing.s4,
      runSpacing: MinimalSpacing.s4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (shown.isNotEmpty)
          ToggleRows<BarSize>(
            selected: selected,
            items: [
              for (final s in shown)
                MinimalToggleItem(
                  s,
                  label: intervalLabel(s),
                  semanticLabel: '${s.adjective} timeframe',
                ),
            ],
            onSelected: onSelected,
          ),
        // Named after the interval on the chart when it isn't a favourite.
        MinimalButton(
          other ? intervalLabel(selected) : 'More',
          icon: LucideIcons.chevronDown,
          size: MinimalButtonSize.small,
          variant: other
              ? MinimalButtonVariant.secondary
              : MinimalButtonVariant.ghost,
          onPressed: () => _open(context),
        ),
      ],
    );
  }

  Future<void> _open(BuildContext context) async {
    final cubit = context.read<ChartIntervalsCubit>();
    final picked = await showMinimalSheet<BarSize>(
      context,
      title: 'Select interval',
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: _IntervalSheet(selected: selected),
      ),
    );
    if (picked != null) onSelected(picked);
  }
}

/// Every interval in a grid. A tap picks one and closes the sheet; while
/// editing, it adds it to the favourites or takes it out.
class _IntervalSheet extends HookWidget {
  const _IntervalSheet({required this.selected});

  final BarSize selected;

  static const _columns = 4;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    final state = context.watch<ChartIntervalsCubit>().state;
    final editing = useState(false);

    Widget tile(BarSize size) {
      final starred = state.favourites.contains(size);
      final on = editing.value ? starred : size == selected;
      return Semantics(
        container: true,
        button: true,
        selected: on,
        label: editing.value
            ? '${_spoken(size)}, ${starred ? 'remove from' : 'add to'} favourites'
            : _spoken(size),
        excludeSemantics: true,
        onTap: () => _tap(context, size, editing: editing.value),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _tap(context, size, editing: editing.value),
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: MinimalInsets.all8,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on ? t.primary : t.muted,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (editing.value) ...[
                    Icon(
                      starred ? LucideIcons.check : LucideIcons.plus,
                      size: 12,
                      color: on ? t.primaryForeground : t.mutedForeground,
                    ),
                    const MinimalGap(MinimalSpacing.s4),
                  ],
                  Flexible(
                    child: Text(
                      intervalLabel(size),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.text.label.copyWith(
                        color: on ? t.primaryForeground : t.foreground,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final sizes = BarSize.of(ChartMarket.crypto);
    return ListView(
      shrinkWrap: true,
      padding: MinimalInsets.screen,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                editing.value
                    ? 'Tap the ones to keep beside the chart.'
                    : 'How much time one candle covers.',
                style: t.text.caption.copyWith(color: t.mutedForeground),
              ),
            ),
            MinimalButton(
              editing.value ? 'Done' : 'Edit',
              size: MinimalButtonSize.small,
              variant: MinimalButtonVariant.ghost,
              onPressed: () => editing.value = !editing.value,
            ),
          ],
        ),
        const MinimalGap(MinimalSpacing.s8),
        for (var row = 0; row < sizes.length; row += _columns)
          Padding(
            padding: const EdgeInsets.only(bottom: MinimalSpacing.s8),
            child: Row(
              children: [
                for (var i = row; i < row + _columns; i++) ...[
                  if (i > row) const MinimalGap(MinimalSpacing.s8),
                  Expanded(
                    child: i < sizes.length
                        ? tile(sizes[i])
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ),
        if (state.failure case final f?)
          Text(
            "Couldn't save the favourites: ${f.userMessage}",
            style: t.text.caption.copyWith(color: t.destructive),
          ),
      ],
    );
  }

  void _tap(BuildContext context, BarSize size, {required bool editing}) {
    if (editing) {
      context.read<ChartIntervalsCubit>().toggle(size);
    } else {
      Navigator.of(context).pop(size);
    }
  }
}
