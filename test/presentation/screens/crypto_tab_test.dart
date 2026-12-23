import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/models/crypto_board.dart';
import 'package:halia/injection.dart';
import 'package:halia/presentation/bloc/stocks/crypto_market_cubit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/sample_coins.dart';
import 'harness.dart';

class _MockCryptoCubit extends MockCubit<CryptoMarketState>
    implements CryptoMarketCubit {}

void main() {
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
}
