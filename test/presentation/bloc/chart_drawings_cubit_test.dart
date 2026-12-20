import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/repositories/settings_repository.dart';
import 'package:halia/domain/stocks/chart_drawing.dart';
import 'package:halia/presentation/bloc/stocks/chart_drawings_cubit.dart';
import 'package:mocktail/mocktail.dart';

class _MockSettings extends Mock implements SettingsRepository {}

const _line = ChartDrawing(
  id: 'a',
  kind: DrawingKind.trend,
  points: [DrawingPoint('2026-12-01', 3.4), DrawingPoint('2026-12-18', 3.27)],
  color: '#2962FF',
);
const _level = ChartDrawing(
  id: 'b',
  kind: DrawingKind.horizontal,
  points: [DrawingPoint('2026-12-10', 3.5)],
  color: '#2962FF',
);

void main() {
  late _MockSettings settings;
  setUpAll(() {
    registerFallbackValue(<ChartDrawing>[]);
    registerFallbackValue(DrawingMagnet.off);
  });
  setUp(() {
    settings = _MockSettings();
    when(() => settings.saveChartDrawings(any(), any()))
        .thenAnswer((_) async {});
    when(() => settings.getChartMagnet())
        .thenAnswer((_) async => DrawingMagnet.off);
    when(() => settings.saveChartMagnet(any())).thenAnswer((_) async {});
  });

  blocTest<ChartDrawingsCubit, ChartDrawingsState>(
    'loads the stock\'s drawings',
    build: () {
      when(() => settings.getChartDrawings('NIKL'))
          .thenAnswer((_) async => const [_line]);
      return ChartDrawingsCubit(settings);
    },
    act: (c) => c.load('NIKL'),
    expect: () => const [
      ChartDrawingsState(symbol: 'NIKL'),
      ChartDrawingsState(symbol: 'NIKL', items: [_line], loaded: true),
    ],
  );

  blocTest<ChartDrawingsCubit, ChartDrawingsState>(
    'a stock with no drawings loads empty',
    build: () {
      when(() => settings.getChartDrawings('COL'))
          .thenAnswer((_) async => const []);
      return ChartDrawingsCubit(settings);
    },
    act: (c) => c.load('COL'),
    expect: () => const [
      ChartDrawingsState(symbol: 'COL'),
      ChartDrawingsState(symbol: 'COL', loaded: true),
    ],
  );

  blocTest<ChartDrawingsCubit, ChartDrawingsState>(
    'a failed load still opens the chart, with the failure',
    build: () {
      when(() => settings.getChartDrawings(any()))
          .thenThrow(const StorageFailure('disk'));
      return ChartDrawingsCubit(settings);
    },
    act: (c) => c.load('NIKL'),
    expect: () => [
      const ChartDrawingsState(symbol: 'NIKL'),
      isA<ChartDrawingsState>()
          .having((s) => s.loaded, 'loaded', isTrue)
          .having((s) => s.failure, 'failure', isA<StorageFailure>()),
    ],
  );

  blocTest<ChartDrawingsCubit, ChartDrawingsState>(
    'changes from the chart are saved for that stock',
    build: () => ChartDrawingsCubit(settings),
    seed: () =>
        const ChartDrawingsState(symbol: 'NIKL', items: [_line], loaded: true),
    act: (c) => c.replace(const [_line, _level]),
    expect: () => const [
      ChartDrawingsState(symbol: 'NIKL', items: [_line, _level], loaded: true),
    ],
    verify: (_) =>
        verify(() => settings.saveChartDrawings('NIKL', const [_line, _level]))
            .called(1),
  );

  blocTest<ChartDrawingsCubit, ChartDrawingsState>(
    'a failed save keeps the drawings and reports it',
    build: () {
      when(() => settings.saveChartDrawings(any(), any()))
          .thenThrow(const StorageFailure('disk'));
      return ChartDrawingsCubit(settings);
    },
    seed: () => const ChartDrawingsState(symbol: 'NIKL', loaded: true),
    act: (c) => c.replace(const [_level]),
    expect: () => [
      const ChartDrawingsState(symbol: 'NIKL', items: [_level], loaded: true),
      isA<ChartDrawingsState>()
          .having((s) => s.items, 'items', const [_level])
          .having((s) => s.failure, 'failure', isA<StorageFailure>()),
    ],
  );

  test(
    'drawings round-trip through the page\'s JSON; bad entries are dropped',
    () {
      expect(ChartDrawing.fromJson(_line.toJson()), _line);
      expect(ChartDrawing.fromJson(_level.toJson()), _level);
      expect(
        ChartDrawing.fromJson({'id': 'x', 'kind': 'arrow', 'points': []}),
        isNull,
      );
      // A trend line needs two points.
      expect(
        ChartDrawing.fromJson({
          'id': 'x',
          'kind': 'trend',
          'points': [
            {'t': '2026-12-01', 'p': 3.4},
          ],
        }),
        isNull,
      );
      // An odd colour falls back to blue.
      expect(
        ChartDrawing.fromJson({..._level.toJson(), 'color': 'url(x)'})!.color,
        '#2962FF',
      );
    },
  );

  test('a Fibonacci extension takes three points; menu options are kept', () {
    const ext = ChartDrawing(
      id: 'e',
      kind: DrawingKind.fibExt,
      points: [
        DrawingPoint('2026-10-01', 3.2),
        DrawingPoint('2026-11-02', 4.1),
        DrawingPoint('2026-12-01', 3.6),
      ],
      color: '#787B86',
      options: {'oneColor'},
    );
    expect(ChartDrawing.fromJson(ext.toJson()), ext);
    expect(ext.toJson()['opts'], {'oneColor': true});
    // Two points are not enough for an extension.
    expect(
      ChartDrawing.fromJson({
        ...ext.toJson(),
        'points': (ext.toJson()['points']! as List).take(2).toList(),
      }),
      isNull,
    );
    final line = ChartDrawing.fromJson({
      ..._line.toJson(),
      'opts': {'extendRight': true, 'extendLeft': false, 'bogus': true},
    })!;
    expect(line.options, {'extendRight'});
    // No options: no 'opts' key, as before.
    expect(_line.toJson().containsKey('opts'), isFalse);
  });

  blocTest<ChartDrawingsCubit, ChartDrawingsState>(
    'loads the saved magnet mode with the drawings',
    build: () {
      when(() => settings.getChartDrawings('NIKL'))
          .thenAnswer((_) async => const [_line]);
      when(() => settings.getChartMagnet())
          .thenAnswer((_) async => DrawingMagnet.strong);
      return ChartDrawingsCubit(settings);
    },
    act: (c) => c.load('NIKL'),
    expect: () => const [
      ChartDrawingsState(symbol: 'NIKL'),
      ChartDrawingsState(
        symbol: 'NIKL',
        items: [_line],
        loaded: true,
        magnet: DrawingMagnet.strong,
      ),
    ],
  );

  blocTest<ChartDrawingsCubit, ChartDrawingsState>(
    'a new magnet mode is shown and saved',
    build: () => ChartDrawingsCubit(settings),
    seed: () =>
        const ChartDrawingsState(symbol: 'NIKL', items: [_line], loaded: true),
    act: (c) => c.setMagnet(DrawingMagnet.weak),
    expect: () => const [
      ChartDrawingsState(
        symbol: 'NIKL',
        items: [_line],
        loaded: true,
        magnet: DrawingMagnet.weak,
      ),
    ],
    verify: (_) =>
        verify(() => settings.saveChartMagnet(DrawingMagnet.weak)).called(1),
  );

  blocTest<ChartDrawingsCubit, ChartDrawingsState>(
    'a failed magnet save keeps the mode and reports it',
    build: () {
      when(() => settings.saveChartMagnet(any()))
          .thenThrow(const StorageFailure('disk'));
      return ChartDrawingsCubit(settings);
    },
    seed: () => const ChartDrawingsState(symbol: 'NIKL', loaded: true),
    act: (c) => c.setMagnet(DrawingMagnet.strong),
    expect: () => [
      const ChartDrawingsState(
        symbol: 'NIKL',
        loaded: true,
        magnet: DrawingMagnet.strong,
      ),
      isA<ChartDrawingsState>()
          .having((s) => s.magnet, 'magnet', DrawingMagnet.strong)
          .having((s) => s.failure, 'failure', isA<StorageFailure>()),
    ],
  );
}
