import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/repositories/settings_repository.dart';
import 'package:halia/domain/stocks/chart_indicator.dart';
import 'package:halia/domain/stocks/market_profile.dart';
import 'package:halia/presentation/bloc/stocks/chart_indicators_cubit.dart';
import 'package:mocktail/mocktail.dart';

class _MockSettings extends Mock implements SettingsRepository {}

void main() {
  late _MockSettings settings;
  const tpo = IndicatorConfig(id: 1, kind: IndicatorKind.tpo);

  setUpAll(() => registerFallbackValue(<IndicatorKind>{}));

  setUp(() {
    settings = _MockSettings();
    when(() => settings.getChartIndicators()).thenAnswer((_) async => [tpo]);
    when(() => settings.saveChartIndicators(any())).thenAnswer((_) async {});
    when(() => settings.getChartFavourites())
        .thenAnswer((_) async => {IndicatorKind.rsi});
    when(() => settings.saveChartFavourites(any())).thenAnswer((_) async {});
  });

  ChartIndicatorsCubit build() => ChartIndicatorsCubit(settings);

  test('starts empty and not loaded', () {
    expect(build().state, const ChartIndicatorsState());
  });

  blocTest<ChartIndicatorsCubit, ChartIndicatorsState>(
    'loads the saved indicators',
    build: build,
    act: (c) => c.load(),
    expect: () => [
      const ChartIndicatorsState(
        items: [tpo],
        favourites: {IndicatorKind.rsi},
        loaded: true,
      ),
    ],
  );

  blocTest<ChartIndicatorsCubit, ChartIndicatorsState>(
    'stars and unstars a study, and saves the favourites',
    seed: () => const ChartIndicatorsState(items: [tpo], loaded: true),
    build: build,
    act: (c) async {
      await c.toggleFavourite(IndicatorKind.macd);
      await c.toggleFavourite(IndicatorKind.adx);
      await c.toggleFavourite(IndicatorKind.macd);
    },
    expect: () => [
      const ChartIndicatorsState(
        items: [tpo],
        favourites: {IndicatorKind.macd},
        loaded: true,
      ),
      const ChartIndicatorsState(
        items: [tpo],
        favourites: {IndicatorKind.macd, IndicatorKind.adx},
        loaded: true,
      ),
      const ChartIndicatorsState(
        items: [tpo],
        favourites: {IndicatorKind.adx},
        loaded: true,
      ),
    ],
    verify: (_) => verify(() => settings.saveChartFavourites(any())).called(3),
  );

  blocTest<ChartIndicatorsCubit, ChartIndicatorsState>(
    'a failed favourites save is reported, the star stays',
    setUp: () =>
        when(() => settings.saveChartFavourites(any()))
            .thenThrow(const StorageFailure('prefs')),
    seed: () => const ChartIndicatorsState(items: [tpo], loaded: true),
    build: build,
    act: (c) => c.toggleFavourite(IndicatorKind.cci),
    expect: () => [
      const ChartIndicatorsState(
        items: [tpo],
        favourites: {IndicatorKind.cci},
        loaded: true,
      ),
      const ChartIndicatorsState(
        items: [tpo],
        favourites: {IndicatorKind.cci},
        loaded: true,
        failure: StorageFailure('prefs'),
      ),
    ],
  );

  blocTest<ChartIndicatorsCubit, ChartIndicatorsState>(
    'a failed load falls back to the starter set and says so',
    setUp: () =>
        when(() => settings.getChartIndicators())
            .thenThrow(const StorageFailure('prefs')),
    build: build,
    act: (c) => c.load(),
    expect: () => [
      const ChartIndicatorsState(
        items: IndicatorConfig.starter,
        loaded: true,
        failure: StorageFailure('prefs'),
      ),
    ],
  );

  blocTest<ChartIndicatorsCubit, ChartIndicatorsState>(
    'adds several MAs with their own ids and colours, and saves',
    seed: () => const ChartIndicatorsState(items: [tpo], loaded: true),
    build: build,
    act: (c) async {
      await c.add(IndicatorKind.sma);
      await c.add(IndicatorKind.sma);
    },
    verify: (c) {
      final mas = c.state.items.skip(1).toList();
      expect([for (final m in mas) m.id], [2, 3]);
      expect(mas[0].color, isNot(mas[1].color));
      verify(() => settings.saveChartIndicators(any())).called(2);
    },
  );

  blocTest<ChartIndicatorsCubit, ChartIndicatorsState>(
    'a second TPO, Ichimoku or volume is not added',
    seed: () => const ChartIndicatorsState(items: [tpo], loaded: true),
    build: build,
    act: (c) => c.add(IndicatorKind.tpo),
    expect: () => const <ChartIndicatorsState>[],
  );

  blocTest<ChartIndicatorsCubit, ChartIndicatorsState>(
    'edits, hides and removes; out-of-range settings are not saved',
    seed: () => const ChartIndicatorsState(
      items: [
        tpo,
        IndicatorConfig(id: 2, kind: IndicatorKind.ema, length: 9),
      ],
      loaded: true,
    ),
    build: build,
    act: (c) async {
      final ema = c.state.items[1];
      await c.update(ema.copyWith(length: 0));
      await c.update(ema.copyWith(length: 21, source: PriceSource.hl2));
      await c.toggle(1);
      await c.remove(2);
    },
    verify: (c) {
      expect(c.state.items, [tpo.copyWith(visible: false)]);
      expect(c.state.visible, isEmpty);
      verify(() => settings.saveChartIndicators(any())).called(3);
    },
  );

  blocTest<ChartIndicatorsCubit, ChartIndicatorsState>(
    'a failed save keeps the change on screen and reports it',
    setUp: () =>
        when(() => settings.saveChartIndicators(any()))
            .thenThrow(const StorageFailure('prefs')),
    seed: () => const ChartIndicatorsState(items: [tpo], loaded: true),
    build: build,
    act: (c) => c.toggle(1),
    expect: () => [
      ChartIndicatorsState(items: [tpo.copyWith(visible: false)], loaded: true),
      ChartIndicatorsState(
        items: [tpo.copyWith(visible: false)],
        loaded: true,
        failure: const StorageFailure('prefs'),
      ),
    ],
  );

  test('labels and JSON round trip', () {
    const bb = IndicatorConfig(
      id: 4,
      kind: IndicatorKind.bb,
      length: 20,
      stdDev: 2.5,
      source: PriceSource.hlc3,
    );
    expect(bb.label, 'BB 20 2.5 hlc3');
    expect(IndicatorConfig.fromJson(bb.toJson()), bb);
    expect(IndicatorConfig.fromJson({'id': 1, 'kind': 'vwap'}), isNull);
    expect(
      const IndicatorConfig(id: 5, kind: IndicatorKind.ichimoku).label,
      'Ichimoku 9 26 52 26',
    );
    // The TPO's months: 3 by default (also for a TPO saved before the
    // setting existed), 1 to 36.
    const tpo = IndicatorConfig(id: 6, kind: IndicatorKind.tpo, months: 12);
    expect(tpo.label, 'TPO 12 months');
    expect(IndicatorConfig.fromJson(tpo.toJson()), tpo);
    expect(IndicatorConfig.fromJson({'id': 1, 'kind': 'tpo'})?.months, 3);
    expect(tpo.copyWith(months: 0).problem, isNotNull);
    expect(tpo.copyWith(months: 37).problem, isNotNull);
    // The TPO's own settings survive a save, and older saves get defaults.
    final custom = tpo.copyWith(
      tpoPeriod: TpoPeriod.week,
      valueArea: 80,
      rowTicks: 2,
      tpoStyle: TpoStyle.letters,
      showLevels: false,
      outsideColor: 0xFF16A34A,
      insideColor: 0xFF2563EB,
      pocColor: 0xFFDC2626,
      tpoOpacity: 55,
    );
    expect(custom.label, 'TPO 12 weeks');
    expect(IndicatorConfig.fromJson(custom.toJson()), custom);
    final old = IndicatorConfig.fromJson({'id': 1, 'kind': 'tpo'})!;
    expect(old.tpoPeriod, TpoPeriod.month);
    expect(old.valueArea, 70);
    expect(old.tpoStyle, TpoStyle.blocks);
    expect(old.showLevels, isTrue);
    expect(old.tpoOpacity, 30);
    expect(tpo.copyWith(tpoOpacity: 4).problem, isNotNull);
    expect(tpo.copyWith(tpoOpacity: 101).problem, isNotNull);
    // Ichimoku Impulse uses the Ichimoku periods, one at a time.
    const impulse = IndicatorConfig(id: 7, kind: IndicatorKind.impulse);
    expect(impulse.label, 'Impulse 9 26 52 26');
    expect(IndicatorKind.impulse.single, isTrue);
    expect(IndicatorConfig.fromJson(impulse.toJson()), impulse);
    // Row names are off unless switched on, and the switch is saved.
    expect(impulse.impulseLabels, isFalse);
    final named = impulse.copyWith(impulseLabels: true);
    expect(IndicatorConfig.fromJson(named.toJson())?.impulseLabels, isTrue);
    expect(impulse.copyWith(base: 0).problem, isNotNull);
    expect(tpo.copyWith(valueArea: 40).problem, isNotNull);
    expect(tpo.copyWith(rowTicks: -1).problem, isNotNull);
  });

  test('oscillators: defaults, labels, saved settings and checks', () {
    IndicatorConfig d(IndicatorKind k) => IndicatorConfig.defaults(k, 1, 0);
    expect(d(IndicatorKind.macd).label, 'MACD 12 26 9');
    expect(d(IndicatorKind.rsi).label, 'RSI 14');
    expect(d(IndicatorKind.stoch).label, 'Stoch 14 3 3');
    expect(d(IndicatorKind.ravi).label, 'RAVI 7 65');
    expect(d(IndicatorKind.bbPercent).label, 'BB %B 20 2');
    expect(d(IndicatorKind.squeeze).label, 'Squeeze 20 2 1.5');
    for (final k in IndicatorKind.values.where((k) => k.oscillator)) {
      expect(k.single, k == IndicatorKind.obv);
      expect(d(k).problem, isNull, reason: k.name);
      expect(IndicatorConfig.fromJson(d(k).toJson()), d(k));
    }
    final stoch = d(IndicatorKind.stoch).copyWith(smooth: 5, signal: 4);
    expect(IndicatorConfig.fromJson(stoch.toJson()), stoch);
    final sq = d(IndicatorKind.squeeze).copyWith(kcWidth: 2);
    expect(IndicatorConfig.fromJson(sq.toJson())?.kcWidth, 2);
    // Saved before oscillators existed: the new fields take defaults.
    final old = IndicatorConfig.fromJson({'id': 1, 'kind': 'sma'})!;
    expect((old.fast, old.slow, old.signal, old.smooth), (12, 26, 9, 3));
    expect(d(IndicatorKind.macd).copyWith(fast: 30).problem, isNotNull);
    expect(d(IndicatorKind.ravi).copyWith(slow: 0).problem, isNotNull);
    expect(d(IndicatorKind.stoch).copyWith(smooth: 0).problem, isNotNull);
    expect(d(IndicatorKind.squeeze).copyWith(kcWidth: 0).problem, isNotNull);
    expect(d(IndicatorKind.rsi).copyWith(length: 0).problem, isNotNull);
  });
}
