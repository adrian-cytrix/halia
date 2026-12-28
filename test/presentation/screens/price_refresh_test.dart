import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/presentation/app/halia_app.dart';
import 'package:halia/presentation/bloc/stocks/stocks_bloc.dart';
import 'package:halia/presentation/bloc/stocks/stocks_event.dart';
import 'package:halia/presentation/bloc/stocks/stocks_state.dart';
import 'package:mocktail/mocktail.dart';

class _MockStocksBloc extends MockBloc<StocksEvent, StocksState>
    implements StocksBloc {}

void main() {
  testWidgets('coming back to the app refreshes prices once', (tester) async {
    final bloc = _MockStocksBloc();
    await tester.pumpWidget(
      BlocProvider<StocksBloc>.value(
        value: bloc,
        child: const PriceRefreshOnReturn(child: SizedBox()),
      ),
    );
    void go(List<AppLifecycleState> states) =>
        states.forEach(tester.binding.handleAppLifecycleStateChanged);

    // Losing and regaining focus alone fetches nothing.
    go([AppLifecycleState.inactive, AppLifecycleState.resumed]);
    verifyNever(() => bloc.add(const RefreshPortfolioPrices()));

    go([
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]);
    verify(() => bloc.add(const RefreshPortfolioPrices())).called(1);
  });
}
