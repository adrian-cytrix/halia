import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/stocks/chart_indicator.dart';
import '../../domain/stocks/indicator_plots.dart';
import '../../domain/stocks/indicators.dart';
import '../../domain/stocks/market_profile.dart';
import '../../domain/stocks/order_flow.dart';
import '../../domain/stocks/plot_style.dart';
import '../../domain/stocks/weekly_bars.dart';
import '../bloc/stocks/chart_indicators_cubit.dart';
import '../icons.dart';
import '../stock_chart_web/chart_readout.dart';
import 'stock_charts.dart';

/// TradingView-style indicator controls for the stock chart: a list of
/// what's on the chart (each with show/hide, settings and remove) and a
/// sheet to add more.

/// Opens the Indicators sheet: add an indicator, or manage those on the
/// chart.
Future<void> openIndicatorsSheet(BuildContext context) {
  final cubit = context.read<ChartIndicatorsCubit>();
  return showMinimalSheet<void>(
    context,
    title: 'Indicators',
    builder: (_) =>
        BlocProvider.value(value: cubit, child: const _IndicatorsSheet()),
  );
}

/// Opens the settings of the indicator with [id], as on TradingView:
/// Inputs, Style and Visibility tabs. Changes show on the chart as they
/// are made; Cancel puts back what was there when the sheet opened.
Future<void> openIndicatorSettings(BuildContext context, int id) {
  final cubit = context.read<ChartIndicatorsCubit>();
  final config = cubit.state.items.where((i) => i.id == id).firstOrNull;
  if (config == null) return Future.value();
  return showMinimalSheet<void>(
    context,
    title: config.kind.title,
    width: 420,
    leading: MinimalSheetAction(
      'Cancel',
      onPressed: () {
        if (cubit.state.items.any((i) => i.id == id)) cubit.update(config);
        Navigator.of(context).maybePop();
      },
    ),
    trailing: const MinimalSheetAction('Ok', isDefaultAction: true),
    builder: (_) => BlocProvider.value(
      value: cubit,
      child: _IndicatorSettings(id: id),
    ),
  );
}

/// The Indicators menu, as on TradingView: a search box, then Favourites
/// and the study groups (Overlay, Momentum, ...), each opening its
/// studies. A star adds a study to Favourites; a tap adds it to the chart.
class _IndicatorsSheet extends HookWidget {
  const _IndicatorsSheet();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ChartIndicatorsCubit>().state;
    final cubit = context.read<ChartIndicatorsCubit>();
    final query = useState('');
    // The open group; null shows the list of groups. Favourites is the
    // first "group".
    final open = useState<StudyGroup?>(null);
    final favouritesOpen = useState(false);
    final t = context.minimalTheme;

    Widget study(IndicatorKind kind) {
      final taken = kind.single && state.items.any((i) => i.kind == kind);
      final starred = state.favourites.contains(kind);
      return MinimalListTile(
        title: kind.title,
        subtitle: taken ? 'Already on the chart' : null,
        icon: LucideIcons.plus,
        enabled: !taken,
        trailing: Semantics(
          container: true,
          button: true,
          label: starred
              ? 'Remove ${kind.title} from favourites'
              : 'Add ${kind.title} to favourites',
          excludeSemantics: true,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => cubit.toggleFavourite(kind),
              child: Padding(
                padding: MinimalInsets.all8,
                child: Icon(
                  LucideIcons.star,
                  size: 18,
                  // A starred study's star is filled in amber.
                  color: starred ? t.warning : t.mutedForeground,
                ),
              ),
            ),
          ),
        ),
        onTap: taken
            ? null
            : () async {
                final id = await cubit.add(kind);
                if (id != null &&
                    kind != IndicatorKind.tpo &&
                    context.mounted) {
                  await openIndicatorSettings(context, id);
                }
              },
      );
    }

    final q = query.value.trim().toLowerCase();
    final List<Widget> body;
    if (q.isNotEmpty) {
      final found = [
        for (final k in IndicatorKind.values)
          if (k.title.toLowerCase().contains(q) ||
              k.short.toLowerCase().contains(q) ||
              k.group.label.toLowerCase().contains(q))
            k,
      ];
      body = [
        MinimalSectionHeader('Results', count: '${found.length}'),
        if (found.isEmpty)
          const MinimalEmptyState(
            icon: LucideIcons.search,
            title: 'No studies match',
          )
        else
          MinimalListSection(children: [for (final k in found) study(k)]),
      ];
    } else if (favouritesOpen.value || open.value != null) {
      final kinds = favouritesOpen.value
          ? [
              for (final k in IndicatorKind.values)
                if (state.favourites.contains(k)) k,
            ]
          : open.value!.kinds;
      body = [
        MinimalListSection(
          children: [
            MinimalListTile(
              title: favouritesOpen.value ? 'Favourites' : open.value!.label,
              icon: LucideIcons.chevronLeft,
              onTap: () {
                favouritesOpen.value = false;
                open.value = null;
              },
            ),
          ],
        ),
        if (kinds.isEmpty)
          const MinimalEmptyState(
            icon: LucideIcons.star,
            title: 'No favourites yet',
            body: 'Star a study to keep it here.',
          )
        else
          MinimalListSection(children: [for (final k in kinds) study(k)]),
      ];
    } else {
      body = [
        MinimalListSection(
          children: [
            MinimalListTile(
              title: 'Favourites',
              icon: LucideIcons.star,
              meta: '${state.favourites.length}',
              chevron: true,
              onTap: () => favouritesOpen.value = true,
            ),
            for (final g in StudyGroup.values)
              MinimalListTile(
                title: g.label,
                icon: _groupIcon(g),
                meta: '${g.kinds.length}',
                chevron: true,
                onTap: () => open.value = g,
              ),
          ],
        ),
        MinimalSectionHeader('On the chart', count: '${state.items.length}'),
        if (state.items.isEmpty)
          const MinimalEmptyState(
            icon: LucideIcons.chartLine,
            title: 'No indicators',
            body: 'Add one from a group above.',
          )
        else
          Padding(
            padding: MinimalInsets.horizontal16Vertical8,
            child: IndicatorChips(items: state.items),
          ),
      ];
    }

    return ListView(
      shrinkWrap: true,
      children: [
        Padding(
          padding: MinimalInsets.horizontal16Vertical8,
          child: MinimalTextField(
            hint: 'Search studies, e.g. MACD',
            icon: LucideIcons.search,
            onChanged: (v) => query.value = v,
          ),
        ),
        ...body,
        const MinimalGap(MinimalSpacing.s8),
      ],
    );
  }

  static IconData _groupIcon(StudyGroup g) => switch (g) {
    StudyGroup.overlay => LucideIcons.chartSpline,
    StudyGroup.momentum => LucideIcons.gauge,
    StudyGroup.oscillators => LucideIcons.activity,
    StudyGroup.volume => LucideIcons.chartColumn,
    StudyGroup.candlePatterns => LucideIcons.chartCandlestick,
    StudyGroup.orderflow => LucideIcons.chartBarBig,
  };
}

/// One row per indicator: its colour, its name and settings, and buttons
/// to hide or show it, open its settings and remove it. Shown over the
/// chart, as on TradingView, and in the Indicators sheet.
class IndicatorChips extends StatelessWidget {
  const IndicatorChips({super.key, required this.items});

  final List<IndicatorConfig> items;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    final cubit = context.read<ChartIndicatorsCubit>();
    return Wrap(
      spacing: MinimalSpacing.s16,
      runSpacing: 0,
      children: [
        for (final c in items)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (_, color) in indicatorLegend(c).take(3))
                Padding(
                  padding: const EdgeInsets.only(right: 2),
                  child: SizedBox(
                    width: 8,
                    height: 8,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              const MinimalGap(MinimalSpacing.s4),
              Flexible(
                child: Text(
                  c.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.text.caption.copyWith(
                    color: c.visible ? t.foreground : t.mutedForeground,
                    decoration: c.visible ? null : TextDecoration.lineThrough,
                  ),
                ),
              ),
              MinimalIconButton(
                c.visible ? LucideIcons.eye : LucideIcons.eyeOff,
                label: c.visible ? 'Hide ${c.label}' : 'Show ${c.label}',
                size: MinimalButtonSize.small,
                onPressed: () => cubit.toggle(c.id),
              ),
              MinimalIconButton(
                LucideIcons.settings,
                label: '${c.label} settings',
                size: MinimalButtonSize.small,
                onPressed: () => openIndicatorSettings(context, c.id),
              ),
              MinimalIconButton(
                LucideIcons.x,
                label: 'Remove ${c.label}',
                size: MinimalButtonSize.small,
                onPressed: () => cubit.remove(c.id),
              ),
            ],
          ),
      ],
    );
  }
}

/// The settings of one indicator. Each valid change is applied (and
/// saved) straight away; a value out of range shows why and isn't saved.
class _IndicatorSettings extends HookWidget {
  const _IndicatorSettings({required this.id});

  final int id;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ChartIndicatorsCubit>();
    final config = context.select<ChartIndicatorsCubit, IndicatorConfig?>(
      (c) => c.state.items.where((i) => i.id == id).firstOrNull,
    );
    final error = useState<String?>(null);
    final tab = useState(0);
    // Counts presses of Defaults, which start the number fields over.
    final resets = useState(0);
    if (config == null) {
      return const MinimalEmptyState(
        icon: LucideIcons.chartLine,
        title: 'This indicator was removed',
      );
    }

    void apply(IndicatorConfig next) {
      error.value = next.problem;
      if (next.problem == null) cubit.update(next);
    }

    Widget number(
      String label,
      num start,
      IndicatorConfig Function(num v) change, {
      bool decimal = false,
    }) => _NumberField(
      label: label,
      start: start,
      decimal: decimal,
      onChanged: (v) => apply(change(v)),
    );

    final kind = config.kind;
    final t = context.minimalTheme;
    final plots = IndicatorPlots.of(config);
    Widget check(String label, bool value, ValueChanged<bool> onChanged) => Row(
      children: [
        MinimalCheckbox(value: value, label: label, onChanged: onChanged),
        const MinimalGap(MinimalSpacing.s8),
        // The name toggles it too; the checkbox already says it.
        Expanded(
          child: ExcludeSemantics(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(!value),
              child: Text(label, style: t.text.body),
            ),
          ),
        ),
      ],
    );

    final List<Widget> inputs = [
      if (kind.hasSource) ...[
        number(
          'Length',
          config.length,
          (v) => config.copyWith(length: v.toInt()),
        ),
        const MinimalGap(MinimalSpacing.s12),
        MinimalSelect<PriceSource>(
          label: 'Source',
          value: config.source,
          options: [
            for (final s in PriceSource.values) MinimalSelectOption(s, s.label),
          ],
          onChanged: (s) => apply(config.copyWith(source: s)),
        ),
        const MinimalGap(MinimalSpacing.s12),
      ],
      if (kind.hasLength &&
          !kind.hasSource &&
          kind != IndicatorKind.volume) ...[
        number(
          switch (kind) {
            IndicatorKind.stoch => '%K length',
            IndicatorKind.stochRsi => 'RSI length',
            IndicatorKind.supertrend => 'ATR length',
            _ => 'Length',
          },
          config.length,
          (v) => config.copyWith(length: v.toInt()),
        ),
        const MinimalGap(MinimalSpacing.s12),
      ],
      if (kind.hasFastSlow) ...[
        number(
          switch (kind) {
            IndicatorKind.macd => 'Fast length',
            IndicatorKind.raviTk => 'Tenkan (conversion) length',
            _ => 'Fast MA length',
          },
          config.fast,
          (v) => config.copyWith(fast: v.toInt()),
        ),
        const MinimalGap(MinimalSpacing.s12),
        number(
          switch (kind) {
            IndicatorKind.macd => 'Slow length',
            IndicatorKind.raviTk => 'Kijun (base) length',
            _ => 'Slow MA length',
          },
          config.slow,
          (v) => config.copyWith(slow: v.toInt()),
        ),
        const MinimalGap(MinimalSpacing.s12),
      ],
      if (kind == IndicatorKind.stochRsi) ...[
        number(
          'Stochastic length',
          config.fast,
          (v) => config.copyWith(fast: v.toInt()),
        ),
        const MinimalGap(MinimalSpacing.s12),
      ],
      if (kind == IndicatorKind.keltner ||
          kind == IndicatorKind.supertrend) ...[
        number(
          kind == IndicatorKind.keltner ? 'Multiplier (ATR)' : 'Factor',
          config.kcWidth,
          (v) => config.copyWith(kcWidth: v.toDouble()),
          decimal: true,
        ),
        const MinimalGap(MinimalSpacing.s12),
      ],
      if (kind == IndicatorKind.psar) ...[
        number(
          'Step',
          config.step,
          (v) => config.copyWith(step: v.toDouble()),
          decimal: true,
        ),
        const MinimalGap(MinimalSpacing.s12),
        number(
          'Maximum',
          config.maxStep,
          (v) => config.copyWith(maxStep: v.toDouble()),
          decimal: true,
        ),
        const MinimalGap(MinimalSpacing.s12),
      ],
      if (kind == IndicatorKind.patterns) ...[
        Text(
          'Marks these on the candles: '
          '${[for (final p in CandlePattern.values) p.title].join(', ')}. '
          'Green arrows under a candle are bullish, red ones over it '
          'bearish, grey dots neither.',
          style: t.text.caption.copyWith(color: t.mutedForeground),
        ),
        const MinimalGap(MinimalSpacing.s12),
        Row(
          children: [
            Expanded(child: Text('Pattern names', style: t.text.label)),
            MinimalSwitch(
              value: config.impulseLabels,
              label: 'Pattern names',
              onChanged: (v) => apply(config.copyWith(impulseLabels: v)),
            ),
          ],
        ),
        const MinimalGap(MinimalSpacing.s12),
      ],
      if (kind == IndicatorKind.stoch || kind == IndicatorKind.stochRsi) ...[
        number(
          '%K smoothing',
          config.smooth,
          (v) => config.copyWith(smooth: v.toInt()),
        ),
        const MinimalGap(MinimalSpacing.s12),
      ],
      if (kind == IndicatorKind.rsi) ...[
        number(
          'MA length',
          config.signal,
          (v) => config.copyWith(signal: v.toInt()),
        ),
        const MinimalGap(MinimalSpacing.s12),
      ],
      if (kind == IndicatorKind.macd ||
          kind == IndicatorKind.stoch ||
          kind == IndicatorKind.stochRsi) ...[
        number(
          kind == IndicatorKind.macd ? 'Signal smoothing' : '%D smoothing',
          config.signal,
          (v) => config.copyWith(signal: v.toInt()),
        ),
        const MinimalGap(MinimalSpacing.s12),
      ],
      if (kind == IndicatorKind.bb ||
          kind == IndicatorKind.bbPercent ||
          kind == IndicatorKind.squeeze) ...[
        number(
          kind == IndicatorKind.squeeze ? 'BB std dev' : 'Std dev',
          config.stdDev,
          (v) => config.copyWith(stdDev: v.toDouble()),
          decimal: true,
        ),
        const MinimalGap(MinimalSpacing.s12),
      ],
      if (kind == IndicatorKind.squeeze) ...[
        number(
          'Keltner width (ATR)',
          config.kcWidth,
          (v) => config.copyWith(kcWidth: v.toDouble()),
          decimal: true,
        ),
        const MinimalGap(MinimalSpacing.s4),
        Text(
          'Bars above zero show momentum up (bright while it grows), '
          'below zero down. The dots on the zero line are black while '
          'the Bollinger bands sit inside the Keltner channel (a '
          'squeeze), grey once it fires, and blue otherwise.',
          style: t.text.caption.copyWith(color: t.mutedForeground),
        ),
        const MinimalGap(MinimalSpacing.s12),
      ],
      if (kind.isRavi) ...[
        number(
          'Squeeze dots length',
          config.length,
          (v) => config.copyWith(length: v.toInt()),
        ),
        const MinimalGap(MinimalSpacing.s12),
        number(
          'BB std dev',
          config.stdDev,
          (v) => config.copyWith(stdDev: v.toDouble()),
          decimal: true,
        ),
        const MinimalGap(MinimalSpacing.s4),
        Text(
          'Columns are green while the fast line is above the slow one and '
          'red below it, bright while the gap widens. The dots on the zero '
          'line are Squeeze Pro dots (Keltner channels of 1, 1.5 and 2 '
          'average ranges): yellow for the tightest squeeze, red for a '
          'normal one, orange for a loose one, green once it fires, and '
          'blue otherwise.',
          style: t.text.caption.copyWith(color: t.mutedForeground),
        ),
        const MinimalGap(MinimalSpacing.s12),
      ],
      if (kind.oscillator) ...[
        Text(
          'Drawn in its own pane under the chart (TradingView chart only).',
          style: t.text.caption.copyWith(color: t.mutedForeground),
        ),
        const MinimalGap(MinimalSpacing.s12),
      ],
      if (kind.hasIchimokuPeriods) ...[
        number(
          'Conversion line (Tenkan)',
          config.conversion,
          (v) => config.copyWith(conversion: v.toInt()),
        ),
        const MinimalGap(MinimalSpacing.s12),
        number(
          'Base line (Kijun)',
          config.base,
          (v) => config.copyWith(base: v.toInt()),
        ),
        const MinimalGap(MinimalSpacing.s12),
        number(
          'Leading span B',
          config.spanB,
          (v) => config.copyWith(spanB: v.toInt()),
        ),
        const MinimalGap(MinimalSpacing.s12),
        number(
          'Displacement',
          config.displacement,
          (v) => config.copyWith(displacement: v.toInt()),
        ),
        const MinimalGap(MinimalSpacing.s12),
      ],
      if (kind == IndicatorKind.volume) ...[
        number(
          'Volume MA length',
          config.length,
          (v) => config.copyWith(length: v.toInt()),
        ),
        const MinimalGap(MinimalSpacing.s12),
      ],
      if (kind == IndicatorKind.tpo) ...[
        Text('Each profile covers', style: t.text.label),
        const MinimalGap(MinimalSpacing.s8),
        MinimalSegmentedButton<TpoPeriod>(
          value: config.tpoPeriod,
          small: true,
          segments: [
            for (final p in TpoPeriod.values) MinimalButtonSegment(p, p.label),
          ],
          onChanged: (p) => apply(config.copyWith(tpoPeriod: p)),
        ),
        const MinimalGap(MinimalSpacing.s12),
        number(
          'Profiles shown',
          config.months,
          (v) => config.copyWith(months: v.toInt()),
        ),
        const MinimalGap(MinimalSpacing.s4),
        Text(
          'The latest weeks, months, quarters or years each get their '
          'own profile over their own candles. A letter is a day; in a '
          'quarter it is a week, and in a year a month. On candles '
          'under a day, a letter in a week or month is one candle, or '
          'half an hour when they are shorter than that.',
          style: t.text.caption.copyWith(color: t.mutedForeground),
        ),
        const MinimalGap(MinimalSpacing.s12),
        number(
          'Value area (%)',
          config.valueArea,
          (v) => config.copyWith(valueArea: v.toInt()),
        ),
        const MinimalGap(MinimalSpacing.s12),
        number(
          'Ticks per row (0 = auto)',
          config.rowTicks,
          (v) => config.copyWith(rowTicks: v.toInt()),
        ),
        const MinimalGap(MinimalSpacing.s12),
      ],
      if (kind.usesLower) ...[
        MinimalSelect<BarSize?>(
          label: 'Made from',
          value: config.lower,
          options: [
            const MinimalSelectOption(null, 'Automatic'),
            for (final s in lowerTimeframes)
              MinimalSelectOption(s, '${s.adjective} candles'),
          ],
          onChanged: (s) => apply(config.copyWith(lower: () => s)),
        ),
        const MinimalGap(MinimalSpacing.s4),
        Text(
          'An estimate: each shorter candle counts as buying when it closed '
          'up, and as selling when it closed down. Shorter ones are more '
          'exact but go back less far. Automatic is used where your choice '
          "doesn't fit the chart's timeframe. Stocks only have daily "
          'candles, so there it works on weekly and longer charts.',
          style: t.text.caption.copyWith(color: t.mutedForeground),
        ),
        const MinimalGap(MinimalSpacing.s12),
      ],
      if (kind == IndicatorKind.cvd) ...[
        MinimalSelect<DeltaReset>(
          label: 'Starts from zero again',
          value: config.deltaReset,
          options: [
            for (final r in DeltaReset.values) MinimalSelectOption(r, r.label),
          ],
          onChanged: (r) => apply(config.copyWith(deltaReset: r)),
        ),
        const MinimalGap(MinimalSpacing.s12),
      ],
      if (kind == IndicatorKind.footprint) ...[
        number(
          'Ticks per row (0 = auto)',
          config.rowTicks,
          (v) => config.copyWith(rowTicks: v.toInt()),
        ),
        const MinimalGap(MinimalSpacing.s12),
        number(
          'Imbalance (%, 0 = off)',
          config.imbalance,
          (v) => config.copyWith(imbalance: v.toInt()),
        ),
        const MinimalGap(MinimalSpacing.s4),
        Text(
          'Marks a row in bold where one side is at least this much of the '
          'other side, compared diagonally.',
          style: t.text.caption.copyWith(color: t.mutedForeground),
        ),
        const MinimalGap(MinimalSpacing.s12),
      ],
      if (kind == IndicatorKind.impulse) ...[
        Text(
          'Five rows of blocks under the candles, with the volume: Tenkan '
          'slope, Kijun slope, Chikou against the price '
          'displacement bars back, and price against the cloud. Lime is '
          'up, red is down, blue is neither.',
          style: t.text.caption.copyWith(color: t.mutedForeground),
        ),
        const MinimalGap(MinimalSpacing.s12),
        Row(
          children: [
            Expanded(child: Text('Row names', style: t.text.label)),
            MinimalSwitch(
              value: config.impulseLabels,
              label: 'Row names',
              onChanged: (v) => apply(config.copyWith(impulseLabels: v)),
            ),
          ],
        ),
      ],
    ];

    final List<Widget> style = [
      for (final p in plots)
        _PlotStyleRow(
          key: ValueKey('plot-${p.id}-${resets.value}'),
          plot: p,
          style: config.styles[p.id] ?? const PlotStyle(),
          onChanged: (st) => apply(config.withStyle(p.id, st)),
        ),
      if (kind == IndicatorKind.tpo) ...[
        Text('Style', style: t.text.label),
        const MinimalGap(MinimalSpacing.s8),
        MinimalSegmentedButton<TpoStyle>(
          value: config.tpoStyle,
          small: true,
          segments: [
            for (final s in TpoStyle.values) MinimalButtonSegment(s, s.label),
          ],
          onChanged: (s) => apply(config.copyWith(tpoStyle: s)),
        ),
        const MinimalGap(MinimalSpacing.s12),
        MinimalSlider(
          label: 'Opacity',
          value: config.tpoOpacity / 100,
          min: 0.05,
          max: 1,
          divisions: 19,
          format: (v) => v.toStringAsFixed(2),
          onChanged: (v) =>
              apply(config.copyWith(tpoOpacity: (v * 100).round())),
        ),
        const MinimalGap(MinimalSpacing.s12),
        Row(
          children: [
            Expanded(
              child: Text(
                'Value area, POC, VAH and VAL lines',
                style: t.text.label,
              ),
            ),
            MinimalSwitch(
              value: config.showLevels,
              label: 'Value area, POC, VAH and VAL lines',
              onChanged: (v) => apply(config.copyWith(showLevels: v)),
            ),
          ],
        ),
        const MinimalGap(MinimalSpacing.s16),
        for (final (label, value, change)
            in <(String, int, IndicatorConfig Function(int))>[
              (
                'Outside the value area',
                config.outsideColor,
                (c) => config.copyWith(outsideColor: c),
              ),
              (
                'Inside the value area',
                config.insideColor,
                (c) => config.copyWith(insideColor: c),
              ),
              (
                'Point of control',
                config.pocColor,
                (c) => config.copyWith(pocColor: c),
              ),
            ]) ...[
          Text(label, style: t.text.label),
          const MinimalGap(MinimalSpacing.s8),
          MinimalColorPicker(
            value: Color(value),
            swatches: [for (final c in IndicatorConfig.palette) Color(c)],
            areaHeight: 80,
            onChanged: (c) => apply(change(c.toARGB32())),
          ),
          const MinimalGap(MinimalSpacing.s12),
        ],
      ],
      if (kind == IndicatorKind.footprint) ...[
        check(
          'Outline the point of control',
          config.showLevels,
          (v) => apply(config.copyWith(showLevels: v)),
        ),
        const MinimalGap(MinimalSpacing.s16),
        for (final (label, value, change)
            in <(String, int, IndicatorConfig Function(int))>[
              (
                'Buying',
                config.insideColor,
                (c) => config.copyWith(insideColor: c),
              ),
              (
                'Selling',
                config.outsideColor,
                (c) => config.copyWith(outsideColor: c),
              ),
            ]) ...[
          Text(label, style: t.text.label),
          const MinimalGap(MinimalSpacing.s8),
          MinimalColorPicker(
            value: Color(value),
            swatches: [for (final c in IndicatorConfig.palette) Color(c)],
            areaHeight: 80,
            onChanged: (c) => apply(change(c.toARGB32())),
          ),
          const MinimalGap(MinimalSpacing.s12),
        ],
      ],
      if (plots.isEmpty &&
          kind != IndicatorKind.tpo &&
          kind != IndicatorKind.footprint)
        Text(
          'This indicator has no lines to style.',
          style: t.text.caption.copyWith(color: t.mutedForeground),
        ),
      if (plots.isNotEmpty) ...[
        const MinimalGap(MinimalSpacing.s8),
        Text('Output values', style: t.text.label),
        const MinimalGap(MinimalSpacing.s8),
        MinimalSelect<int>(
          label: 'Precision',
          value: config.precision,
          options: [
            const MinimalSelectOption(-1, 'Default'),
            for (var d = 0; d <= 8; d++) MinimalSelectOption(d, '$d'),
          ],
          onChanged: (d) => apply(config.copyWith(precision: d)),
        ),
        const MinimalGap(MinimalSpacing.s12),
        check(
          'Labels on price scale',
          config.scaleLabels,
          (v) => apply(config.copyWith(scaleLabels: v)),
        ),
      ],
    ];

    final List<Widget> visibility = [
      Text(
        'The timeframes it shows on.',
        style: t.text.caption.copyWith(color: t.mutedForeground),
      ),
      const MinimalGap(MinimalSpacing.s12),
      for (final (label, on, change)
          in <(String, bool, IndicatorConfig Function(bool))>[
            (
              'Bars under a day (crypto)',
              config.onIntraday,
              (v) => config.copyWith(onIntraday: v),
            ),
            ('Daily bars', config.onDaily, (v) => config.copyWith(onDaily: v)),
            (
              'Weekly bars',
              config.onWeekly,
              (v) => config.copyWith(onWeekly: v),
            ),
            (
              'Monthly bars',
              config.onMonthly,
              (v) => config.copyWith(onMonthly: v),
            ),
            (
              'Quarterly bars',
              config.onQuarterly,
              (v) => config.copyWith(onQuarterly: v),
            ),
          ]) ...[
        check(label, on, (v) => apply(change(v))),
        const MinimalGap(MinimalSpacing.s8),
      ],
    ];

    return Padding(
      padding: MinimalInsets.screen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: MinimalTabBar(
                  tabs: const ['Inputs', 'Style', 'Visibility'],
                  selectedIndex: tab.value,
                  onChanged: (i) => tab.value = i,
                ),
              ),
              MinimalButton(
                'Defaults',
                size: MinimalButtonSize.small,
                variant: MinimalButtonVariant.ghost,
                onPressed: () {
                  error.value = null;
                  resets.value++;
                  cubit.update(config.withDefaultStyle());
                },
              ),
            ],
          ),
          const MinimalGap(MinimalSpacing.s16),
          ...switch (tab.value) {
            0 => inputs,
            1 => style,
            _ => visibility,
          },
          if (error.value case final e?) ...[
            Text(
              e,
              style: context.minimalTheme.text.caption.copyWith(
                color: context.minimalTheme.destructive,
              ),
            ),
            const MinimalGap(MinimalSpacing.s12),
          ],
        ],
      ),
    );
  }
}

/// One plot in the Style tab, as on TradingView: shown or not, its colour,
/// width and line style, how it is drawn, its price line, and where a level
/// sits.
class _PlotStyleRow extends HookWidget {
  const _PlotStyleRow({
    super.key,
    required this.plot,
    required this.style,
    required this.onChanged,
  });

  final PlotDef plot;
  final PlotStyle style;
  final ValueChanged<PlotStyle> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    final open = useState(false);
    final look = plot.look(style);
    final name = plot.name;
    final lined =
        plot.role != PlotRole.fill &&
        (plot.role == PlotRole.level ||
            look.type == PlotType.line ||
            look.type == PlotType.step ||
            look.type == PlotType.area);
    return Padding(
      padding: const EdgeInsets.only(bottom: MinimalSpacing.s12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              MinimalCheckbox(
                value: look.visible,
                label: name,
                onChanged: (v) => onChanged(style.copyWith(visible: v)),
              ),
              const MinimalGap(MinimalSpacing.s8),
              Expanded(
                child: ExcludeSemantics(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () =>
                        onChanged(style.copyWith(visible: !look.visible)),
                    child: Text(name, style: t.text.body),
                  ),
                ),
              ),
              if (plot.level case final v?) ...[
                SizedBox(
                  width: 88,
                  child: _NumberField(
                    label: 'Value of $name',
                    hideLabel: true,
                    start: v,
                    decimal: true,
                    onChanged: (v) =>
                        onChanged(style.copyWith(level: v.toDouble())),
                  ),
                ),
                const MinimalGap(MinimalSpacing.s8),
              ],
              Semantics(
                container: true,
                button: true,
                label: 'Colour and line of $name',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => open.value = !open.value,
                  child: Padding(
                    padding: const EdgeInsets.all(MinimalSpacing.s4),
                    child: SizedBox(
                      width: 28,
                      height: 18,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Color(look.color),
                          borderRadius: BorderRadius.circular(3),
                          border: Border.all(color: t.border),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (open.value) ...[
            const MinimalGap(MinimalSpacing.s8),
            MinimalColorPicker(
              value: Color(look.color),
              swatches: [for (final c in IndicatorConfig.palette) Color(c)],
              areaHeight: 80,
              onChanged: (c) => onChanged(style.copyWith(color: c.toARGB32())),
            ),
            if (plot.role != PlotRole.fill) ...[
              const MinimalGap(MinimalSpacing.s8),
              MinimalSegmentedButton<int>(
                value: look.width.round().clamp(1, 4),
                small: true,
                segments: const [
                  MinimalButtonSegment(1, '1 px'),
                  MinimalButtonSegment(2, '2 px'),
                  MinimalButtonSegment(3, '3 px'),
                  MinimalButtonSegment(4, '4 px'),
                ],
                onChanged: (w) =>
                    onChanged(style.copyWith(width: w.toDouble())),
              ),
            ],
            if (lined) ...[
              const MinimalGap(MinimalSpacing.s8),
              MinimalSegmentedButton<LineDash>(
                value: look.dash,
                small: true,
                segments: [
                  for (final d in LineDash.values)
                    MinimalButtonSegment(d, d.label),
                ],
                onChanged: (d) => onChanged(style.copyWith(dash: d)),
              ),
            ],
          ],
          if (plot.role == PlotRole.series) ...[
            const MinimalGap(MinimalSpacing.s8),
            Row(
              children: [
                Expanded(
                  child: MinimalSelect<PlotType>(
                    label: 'Plot type',
                    value: look.type,
                    options: [
                      for (final p in PlotType.values)
                        MinimalSelectOption(p, p.label),
                    ],
                    onChanged: (p) => onChanged(style.copyWith(type: p)),
                  ),
                ),
                const MinimalGap(MinimalSpacing.s12),
                MinimalCheckbox(
                  value: look.priceLine,
                  label: 'Price line of $name',
                  onChanged: (v) => onChanged(style.copyWith(priceLine: v)),
                ),
                const MinimalGap(MinimalSpacing.s4),
                Text('Price line', style: t.text.caption),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _NumberField extends HookWidget {
  const _NumberField({
    required this.label,
    required this.start,
    required this.onChanged,
    this.decimal = false,
    this.hideLabel = false,
  });

  final String label;
  final num start;
  final bool decimal;

  /// Only screen readers get the label: the row already says it.
  final bool hideLabel;
  final ValueChanged<num> onChanged;

  @override
  Widget build(BuildContext context) {
    final controller = useTextEditingController(
      text: decimal && start != start.roundToDouble()
          ? '$start'
          : '${start.toInt()}',
    );
    final bad = useState(false);
    final field = MinimalTextField(
      label: hideLabel ? null : label,
      controller: controller,
      keyboardType: TextInputType.numberWithOptions(
        decimal: decimal,
        signed: hideLabel,
      ),
      invalid: bad.value,
      onChanged: (text) {
        final v = decimal ? double.tryParse(text) : int.tryParse(text);
        bad.value = v == null;
        if (v != null) onChanged(v);
      },
    );
    return hideLabel ? Semantics(label: label, child: field) : field;
  }
}

/// The indicator legend drawn in the chart's top-left corner, as on
/// TradingView: one compact line per indicator with its colour, name and
/// settings, and small buttons to hide, edit or remove it. It sits on the
/// chart's white paper, so it uses the chart's own ink.
///
/// With a [readout], a first line shows the open, high, low and close of
/// bar [index] (the bar under the crosshair, or the latest), and each
/// overlay indicator's values follow its name.
///
/// As on TradingView, an arrow under the indicators folds them away
/// ([collapsed]), leaving a small button with their count that opens them
/// again; [onCollapsedChanged] reports the arrow's taps.
class ChartIndicatorLegend extends StatelessWidget {
  const ChartIndicatorLegend({
    super.key,
    required this.items,
    this.readout,
    this.notes = const {},
    this.index,
    this.decimals = 2,
    this.collapsed = false,
    this.onCollapsedChanged,
  });

  final List<IndicatorConfig> items;
  final ChartReadout? readout;

  /// What to say after an indicator's values, by its id.
  final Map<int, String> notes;
  final int? index;

  /// Whether the indicator lines are folded away.
  final bool collapsed;
  final ValueChanged<bool>? onCollapsedChanged;

  /// Decimals a price on this chart shows.
  final int decimals;

  /// A volume as 1.25M, 830.5K.
  static String compact(double v) {
    for (final (size, unit) in [(1e9, 'B'), (1e6, 'M'), (1e3, 'K')]) {
      if (v.abs() >= size) return '${(v / size).toStringAsFixed(2)}$unit';
    }
    // Coins trade in fractions.
    return v == v.roundToDouble() || v.abs() >= 100
        ? v.toStringAsFixed(0)
        : v.toStringAsPrecision(3);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    final cubit = context.read<ChartIndicatorsCubit>();
    final text = t.text.caption.copyWith(fontSize: 11, height: 1.2);
    Widget tap(IconData icon, String label, VoidCallback onTap) => Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Icon(icon, size: 13, color: CandleInk.muted),
          ),
        ),
      ),
    );

    final readout = this.readout;
    final at = index;
    final values = text.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    String price(double v) => v.toStringAsFixed(decimals);
    final fold = onCollapsedChanged;
    final folded = fold != null && collapsed && items.isNotEmpty;
    Widget foldButton() => DecoratedBox(
      decoration: BoxDecoration(
        color: CandleInk.paper.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Semantics(
        button: true,
        label: folded ? 'Show indicator legend' : 'Hide indicator legend',
        excludeSemantics: true,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => fold!(!folded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    folded ? LucideIcons.chevronDown : LucideIcons.chevronUp,
                    size: 13,
                    color: CandleInk.muted,
                  ),
                  if (folded) ...[
                    const SizedBox(width: 2),
                    Text(
                      '${items.length}',
                      style: values.copyWith(color: CandleInk.muted),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (readout != null && at != null) _ohlc(readout, at, text, values),
        if (!folded)
          for (final c in items)
            DecoratedBox(
              decoration: BoxDecoration(
                color: CandleInk.paper.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final (_, color) in indicatorLegend(c).take(3))
                      Padding(
                        padding: const EdgeInsets.only(right: 2),
                        child: SizedBox(
                          width: 7,
                          height: 7,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: color,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(width: 4),
                    Text(
                      c.label,
                      style: text.copyWith(
                        color: c.visible ? CandleInk.ink : CandleInk.muted,
                        decoration: c.visible
                            ? null
                            : TextDecoration.lineThrough,
                      ),
                    ),
                    if (readout != null && at != null && c.visible)
                      for (final (j, v) in readout.valuesOf(c.id, at).indexed)
                        if (v != null)
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: Text(
                              switch (c.kind) {
                                IndicatorKind.volume => compact(v),
                                IndicatorKind.footprint when j == 0 =>
                                  'Δ ${v > 0 ? '+' : ''}${compact(v)}',
                                IndicatorKind.footprint => 'Vol ${compact(v)}',
                                _ => price(v),
                              },
                              style: values.copyWith(
                                color: _valueColor(c, j, v),
                              ),
                            ),
                          ),
                    if (notes[c.id] case final note? when c.visible)
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: Text(
                          note,
                          style: text.copyWith(color: CandleInk.muted),
                        ),
                      ),
                    const SizedBox(width: 2),
                    tap(
                      c.visible ? LucideIcons.eye : LucideIcons.eyeOff,
                      c.visible ? 'Hide ${c.label}' : 'Show ${c.label}',
                      () => cubit.toggle(c.id),
                    ),
                    tap(
                      LucideIcons.settings,
                      '${c.label} settings',
                      () => openIndicatorSettings(context, c.id),
                    ),
                    tap(
                      LucideIcons.x,
                      'Remove ${c.label}',
                      () => cubit.remove(c.id),
                    ),
                  ],
                ),
              ),
            ),
        if (fold != null && items.isNotEmpty) foldButton(),
      ],
    );
  }

  /// The colour of an indicator's [j]th value, [v]: its line's colour.
  static Color _valueColor(IndicatorConfig c, int j, double v) {
    if (c.kind == IndicatorKind.footprint) {
      return j > 0
          ? CandleInk.muted
          : Color(v < 0 ? c.outsideColor : c.insideColor);
    }
    // The readout's values in order, by the plot that draws each.
    final ids = switch (c.kind) {
      IndicatorKind.ichimoku => const [
        'tenkan',
        'kijun',
        'spanA',
        'spanB',
        'lagging',
      ],
      IndicatorKind.bb ||
      IndicatorKind.keltner ||
      IndicatorKind.donchian => const ['basis', 'upper', 'lower'],
      IndicatorKind.volume => const ['volume', 'ma'],
      _ => const <String>[],
    };
    if (j < ids.length) {
      final look = IndicatorPlots.look(c, ids[j]);
      if (c.kind == IndicatorKind.volume &&
          j == 0 &&
          !(look?.customColor ?? false)) {
        return CandleInk.muted;
      }
      if (look != null) return Color(look.color);
    }
    final legend = indicatorLegend(c);
    return j < legend.length
        ? legend[j].$2
        : Color(IndicatorPlots.mainColor(c));
  }

  /// O, H, L and C of bar [i], then its change from the bar before.
  Widget _ohlc(ChartReadout r, int i, TextStyle label, TextStyle value) {
    final b = r.history[i];
    final close = b.close.toDouble();
    final prev = i > 0 ? r.history[i - 1].close.toDouble() : null;
    final change = prev == null ? null : close - prev;
    final ink = change == null || change == 0
        ? CandleInk.muted
        : change > 0
        ? CandleInk.up
        : CandleInk.down;
    String p(double v) => v.toStringAsFixed(decimals);
    final parts = <InlineSpan>[
      for (final (name, v) in [
        ('O', b.open.toDouble()),
        ('H', b.high.toDouble()),
        ('L', b.low.toDouble()),
        ('C', close),
      ]) ...[
        TextSpan(
          text: '$name ',
          style: label.copyWith(color: CandleInk.muted),
        ),
        TextSpan(
          text: '${p(v)}  ',
          style: value.copyWith(color: ink),
        ),
      ],
      if (change != null && prev != 0)
        TextSpan(
          text:
              '${change >= 0 ? '+' : '−'}${p(change.abs())} '
              '(${change >= 0 ? '+' : '−'}'
              '${(change.abs() / prev! * 100).toStringAsFixed(2)}%)',
          style: value.copyWith(color: ink),
        ),
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        color: CandleInk.paper.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Text.rich(TextSpan(children: parts)),
      ),
    );
  }
}
