import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/models/market_board.dart';
import 'package:halia/injection.dart';
import 'package:halia/presentation/bloc/stocks/market_heatmap_cubit.dart';
import 'package:halia/presentation/widgets/market_heatmap.dart';
import 'package:halia/presentation/widgets/treemap.dart';
import 'package:halia/domain/money/money.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/sample_board.dart';
import 'harness.dart';

class _MockHeatmapCubit extends MockCubit<MarketHeatmapState>
    implements MarketHeatmapCubit {}

void main() {
  late _MockHeatmapCubit cubit;

  setUpAll(() {
    Harness.registerFallbacks();
    registerFallbackValue(const MarketFilter.all());
  });

  setUp(() {
    cubit = _MockHeatmapCubit();
    when(() => cubit.load()).thenAnswer((_) async {});
    getIt.registerFactory<MarketHeatmapCubit>(() => cubit);
  });
  tearDown(() => getIt.unregister<MarketHeatmapCubit>());

  Future<void> open(
    WidgetTester tester,
    MarketHeatmapState state, {
    double textScale = 1,
    bool settle = true,
    Size size = const Size(390, 844),
  }) async {
    when(() => cubit.state).thenReturn(state);
    await Harness().pump(
      tester,
      location: '/stocks',
      textScale: textScale,
      size: size,
    );
    await tester.ensureVisible(find.text('Heatmap'));
    await tester.pump();
    await tester.tap(find.text('Heatmap'));
    settle ? await tester.pumpAndSettle() : await tester.pump();
  }

  testWidgets('loads when first opened', (tester) async {
    await open(tester, const MarketHeatmapState(), settle: false);
    verify(() => cubit.load()).called(1);
    expect(find.byType(MinimalLoadingState), findsOneWidget);
  });

  testWidgets('a failed first load can be retried', (tester) async {
    await open(tester, const MarketHeatmapState(failure: NetworkFailure()));
    clearInteractions(cubit);
    expect(find.byType(MinimalErrorState), findsOneWidget);
    await tester.tap(find.text('Try again'));
    verify(() => cubit.load()).called(1);
  });

  testWidgets('an empty board says so', (tester) async {
    await open(
      tester,
      MarketHeatmapState(
        board: MarketBoard(
          status: 'Close',
          quotes: const [],
          fetchedAt: DateTime(2026),
        ),
      ),
    );
    expect(find.text('No market data'), findsOneWidget);
  });

  for (final (name, size, scale) in [
    ('phone', const Size(390, 844), 1.0),
    ('phone, large text', const Size(390, 844), 2.0),
    ('desktop', const Size(1500, 735), 1.0),
  ]) {
    testWidgets('shows breadth and a tile per traded stock: $name', (
      tester,
    ) async {
      await open(
        tester,
        MarketHeatmapState(board: sampleBoard),
        size: size,
        textScale: scale,
      );
      expect(tester.takeException(), isNull);
      expect(
        find.bySemanticsLabel('2 advancing, 1 unchanged, 1 declining'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Advance/decline ratio 2.00 · ₱24.0M traded · 1 with no trades',
        ),
        findsOneWidget,
      );
      for (final s in ['ICT', 'GLO', 'BDO', 'COL']) {
        expect(find.byKey(ValueKey(s)), findsOneWidget);
      }
      expect(find.byKey(const ValueKey('AAA')), findsNothing);
      // Area follows pesos traded.
      Size at(String s) => tester.getSize(find.byKey(ValueKey(s)));
      expect(
        at('ICT').width * at('ICT').height,
        greaterThan(at('COL').width * at('COL').height),
      );
    });
  }

  testWidgets('chips and sector names filter', (tester) async {
    await open(
      tester,
      MarketHeatmapState(board: sampleBoard),
      size: const Size(1500, 735),
    );
    await tester.tap(find.text('PSEi'));
    verify(() => cubit.filter(const MarketFilter.index())).called(1);
    // The chip, then the name over the sector's tiles.
    await tester.tap(find.text('Financials').last);
    verify(
      () => cubit.filter(const MarketFilter.sector(MarketSector.financials)),
    ).called(1);
  });

  testWidgets('refresh reloads, and a failed one keeps the map', (
    tester,
  ) async {
    await open(
      tester,
      MarketHeatmapState(board: sampleBoard, failure: const NetworkFailure()),
      size: const Size(1500, 735),
    );
    expect(find.byType(MarketHeatmap), findsOneWidget);
    expect(find.textContaining("Couldn't refresh"), findsOneWidget);
    clearInteractions(cubit);
    await tester.tap(find.bySemanticsLabel('Refresh prices'));
    verify(() => cubit.load()).called(1);
  });

  test('treemap tiles fill the area in proportion', () {
    const area = Rect.fromLTWH(10, 20, 600, 400);
    const weights = [6.0, 6.0, 4.0, 3.0, 2.0, 2.0, 1.0];
    final tiles = squarify(weights, area);
    expect(tiles, hasLength(7));
    for (final (i, r) in tiles.indexed) {
      expect(r.width * r.height, closeTo(weights[i] / 24 * 240000, 0.01));
      expect(area.inflate(0.001).expandToInclude(r), area.inflate(0.001));
      for (final other in tiles.skip(i + 1)) {
        final o = r.deflate(0.001).intersect(other.deflate(0.001));
        expect(o.width > 0 && o.height > 0, isFalse);
      }
    }
    expect(squarify(const [], area), isEmpty);
  });

  test('formats changes and totals', () {
    expect(formatChangePercent(1.9108), '+1.91%');
    expect(formatChangePercent(-0.5), '-0.50%');
    expect(formatChangePercent(-0.001), '0.00%');
    expect(formatTurnover(Decimal.parse('4523456789')), '₱4.52B');
    expect(formatTurnover(Decimal.parse('819426920')), '₱819.4M');
    expect(formatTurnover(Decimal.parse('3970.1')), '₱3,970.10');
  });

  test('tile ink stays readable on every fill, in every theme', () {
    for (final brightness in Brightness.values) {
      final c = MinimalThemeData.preset('standard', brightness).colors;
      for (var p = -6.0; p <= 6; p += 0.5) {
        final fill = heatmapFill(c, p);
        final a = heatmapInk(c, fill).computeLuminance() + 0.05;
        final b = fill.computeLuminance() + 0.05;
        expect(a > b ? a / b : b / a, greaterThan(4), reason: '$p');
      }
    }
  });
}
