import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/models/crypto_board.dart';
import 'package:halia/injection.dart';
import 'package:halia/presentation/bloc/stocks/crypto_market_cubit.dart';
import 'package:halia/presentation/widgets/market_heatmap.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/sample_coins.dart';
import 'harness.dart';

class _MockCryptoCubit extends MockCubit<CryptoMarketState>
    implements CryptoMarketCubit {}

void main() {
  setUpAll(() => registerFallbackValue(CryptoView.list));
  late _MockCryptoCubit cubit;

  setUpAll(Harness.registerFallbacks);
  setUp(() {
    cubit = _MockCryptoCubit();
    when(() => cubit.load()).thenAnswer((_) async {});
    getIt.registerFactory<CryptoMarketCubit>(() => cubit);
  });
  tearDown(() => getIt.unregister<CryptoMarketCubit>());

  Future<void> open(
    WidgetTester tester,
    CryptoMarketState state, {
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
    await tester.ensureVisible(find.text('Crypto'));
    await tester.pump();
    await tester.tap(find.text('Crypto'));
    settle ? await tester.pumpAndSettle() : await tester.pump();
  }

  testWidgets('loads when first opened', (tester) async {
    await open(tester, const CryptoMarketState(), settle: false);
    verify(() => cubit.load()).called(1);
    expect(find.byType(MinimalLoadingState), findsOneWidget);
  });

  testWidgets('a failed first load can be retried', (tester) async {
    await open(tester, const CryptoMarketState(failure: NetworkFailure()));
    clearInteractions(cubit);
    await tester.tap(find.text('Try again'));
    verify(() => cubit.load()).called(1);
  });

  testWidgets('lists coins in USDT, with no peso trade button', (tester) async {
    await open(tester, CryptoMarketState(board: sampleCoins));
    expect(find.text('Crypto on Bitget'), findsOneWidget);
    expect(find.text('BTC'), findsOneWidget);
    expect(find.text('97,123.45'), findsOneWidget);
    expect(find.text('0.00000853'), findsOneWidget);
    expect(find.text('+0.32%'), findsOneWidget);
    expect(find.text('Bitcoin · 519.1M traded'), findsOneWidget);
    expect(find.bySemanticsLabel('New trade'), findsNothing);
    await tester.tap(find.text('Losers'));
    verify(() => cubit.sort(CryptoSort.losers)).called(1);
    clearInteractions(cubit);
    await tester.tap(find.bySemanticsLabel('Refresh prices'));
    verify(() => cubit.load()).called(1);
  });

  testWidgets('a long list shows 50 coins at a time', (tester) async {
    await open(
      tester,
      CryptoMarketState(
        board: CryptoBoard(
          fetchedAt: DateTime(2026, 12, 23),
          quotes: [
            for (var i = 0; i < 60; i++) coin('C$i', turnover: '${900000 - i}'),
          ],
        ),
      ),
    );
    expect(find.text('C49'), findsOneWidget);
    expect(find.text('C50'), findsNothing);
    await tester.ensureVisible(find.text('Show more'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show more'));
    await tester.pumpAndSettle();
    expect(find.text('C59'), findsOneWidget);
    expect(find.text('Show more'), findsNothing);
  });

  testWidgets('a search with no match says so', (tester) async {
    await open(tester, CryptoMarketState(board: sampleCoins, query: 'zzz'));
    expect(find.text('No coins found'), findsOneWidget);
  });

  testWidgets('fits a small phone at large text', (tester) async {
    await open(
      tester,
      CryptoMarketState(board: sampleCoins),
      textScale: 2,
      size: const Size(320, 640),
    );
    expect(tester.takeException(), isNull);
  });

  for (final (name, size, scale) in [
    ('phone', const Size(390, 844), 1.0),
    ('small phone, large text', const Size(320, 640), 2.0),
    ('desktop', const Size(1500, 735), 1.0),
  ]) {
    testWidgets('heatmap has a tile per coin by USDT traded: $name', (
      tester,
    ) async {
      await open(
        tester,
        CryptoMarketState(board: sampleCoins, view: CryptoView.heatmap),
        size: size,
        textScale: scale,
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(MinimalSearchField), findsNothing);
      expect(
        find.bySemanticsLabel('3 advancing, 0 unchanged, 2 declining'),
        findsOneWidget,
      );
      double area(String s) {
        final size = tester.getSize(find.byKey(ValueKey(s)));
        return size.width * size.height;
      }

      expect(area('BTCUSDT'), greaterThan(area('ETHUSDT')));
      expect(area('ETHUSDT'), greaterThan(area('SOLUSDT')));
      // Too little traded to see.
      expect(find.byKey(const ValueKey('TINYUSDT')), findsNothing);
    });
  }

  testWidgets('switches to the heatmap, and hides BTC and ETH', (tester) async {
    await open(tester, CryptoMarketState(board: sampleCoins));
    // The tab bar's own Heatmap comes first.
    await tester.tap(find.text('Heatmap').last);
    verify(() => cubit.show(CryptoView.heatmap)).called(1);
    await tester.pumpWidget(const SizedBox());
    await open(
      tester,
      CryptoMarketState(board: sampleCoins, view: CryptoView.heatmap),
    );
    await tester.tap(find.text('Without BTC and ETH'));
    verify(() => cubit.hideMajors(true)).called(1);
  });

  testWidgets('a tile opens the coin chart', (tester) async {
    await open(
      tester,
      CryptoMarketState(board: sampleCoins, view: CryptoView.heatmap),
      size: const Size(1500, 735),
    );
    final tile = tester.widget<HeatmapTile>(
      find.descendant(
        of: find.byKey(const ValueKey('BTCUSDT')),
        matching: find.byType(HeatmapTile),
      ),
    );
    expect(tile.label, 'BTC');
    expect(tile.details, 'Bitcoin · 97,123.45 USDT · 519.1M traded');
    final context = tester.element(find.byKey(const ValueKey('BTCUSDT')));
    final router = GoRouter.of(context);
    await tester.tap(find.byKey(const ValueKey('BTCUSDT')));
    expect(
      router.routerDelegate.currentConfiguration.last.matchedLocation,
      '/crypto/BTCUSDT/chart',
    );
  });

  testWidgets('an empty board has no map', (tester) async {
    await open(
      tester,
      CryptoMarketState(
        view: CryptoView.heatmap,
        board: CryptoBoard(quotes: const [], fetchedAt: DateTime(2026)),
      ),
    );
    expect(find.text('No coins to map'), findsOneWidget);
  });
}
