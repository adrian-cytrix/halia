import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/repositories/settings_repository.dart';
import 'package:halia/domain/stocks/weekly_bars.dart';
import 'package:halia/presentation/bloc/stocks/chart_intervals_cubit.dart';
import 'package:mocktail/mocktail.dart';

class _MockSettings extends Mock implements SettingsRepository {}

void main() {
  late _MockSettings settings;
  const one = {BarSize.hour};

  setUpAll(() => registerFallbackValue(<BarSize>{}));
  setUp(() {
    settings = _MockSettings();
    when(() => settings.getChartIntervals()).thenAnswer((_) async => one);
    when(() => settings.saveChartIntervals(any())).thenAnswer((_) async {});
  });

  ChartIntervalsCubit build() => ChartIntervalsCubit(settings);

  test('starts with the usual ones, before anything is read', () {
    expect(build().state.favourites, BarSize.starters);
  });

  blocTest<ChartIntervalsCubit, ChartIntervalsState>(
    'loads the saved ones',
    build: build,
    act: (c) => c.load(),
    expect: () => [const ChartIntervalsState(favourites: one)],
  );

  blocTest<ChartIntervalsCubit, ChartIntervalsState>(
    'keeps the usual ones when they cannot be read',
    setUp: () =>
        when(() => settings.getChartIntervals())
            .thenThrow(const StorageFailure('disk')),
    build: build,
    act: (c) => c.load(),
    expect: () => [
      isA<ChartIntervalsState>()
          .having((s) => s.favourites, 'favourites', BarSize.starters)
          .having((s) => s.failure, 'failure', isA<StorageFailure>()),
    ],
  );

  blocTest<ChartIntervalsCubit, ChartIntervalsState>(
    'adds, takes out, and saves each time',
    build: build,
    seed: () => const ChartIntervalsState(favourites: one),
    act: (c) async {
      await c.toggle(BarSize.line);
      await c.toggle(BarSize.hour);
      await c.toggle(BarSize.line);
    },
    expect: () => const [
      ChartIntervalsState(favourites: {BarSize.hour, BarSize.line}),
      ChartIntervalsState(favourites: {BarSize.line}),
      ChartIntervalsState(favourites: {}),
    ],
    verify: (_) => verify(() => settings.saveChartIntervals(any())).called(3),
  );

  blocTest<ChartIntervalsCubit, ChartIntervalsState>(
    'a failed save keeps the change and says so',
    setUp: () =>
        when(() => settings.saveChartIntervals(any()))
            .thenThrow(const StorageFailure('disk')),
    build: build,
    seed: () => const ChartIntervalsState(favourites: one),
    act: (c) => c.toggle(BarSize.line),
    expect: () => [
      const ChartIntervalsState(favourites: {BarSize.hour, BarSize.line}),
      isA<ChartIntervalsState>()
          .having((s) => s.favourites.length, 'favourites', 2)
          .having((s) => s.failure, 'failure', isA<StorageFailure>()),
    ],
  );
}
