import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/repositories/session_gateway.dart';
import 'package:halia/injection.dart';
import 'package:halia/presentation/app/halia_app.dart';
import 'package:halia/presentation/bloc/session/session_cubit.dart';
import 'package:minimal_ui/minimal_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockGateway extends Mock implements SessionGateway {}

void main() {
  late _MockGateway gateway;

  setUp(() {
    gateway = _MockGateway();
    when(() => gateway.close()).thenAnswer((_) async {});
    getIt
      ..registerSingleton<SessionGateway>(gateway)
      ..registerSingleton<SessionCubit>(SessionCubit(gateway));
  });

  tearDown(() => getIt.reset());

  testWidgets('HaliaApp shows a loading state while the database opens', (
    tester,
  ) async {
    await tester.pumpWidget(const HaliaApp());
    expect(find.byType(MinimalLoadingState), findsOneWidget);
    expect(find.text('Opening Halia…'), findsOneWidget);
  });

  testWidgets('HaliaApp shows a retry state when the database cannot open', (
    tester,
  ) async {
    when(() => gateway.open()).thenThrow(const StorageFailure('open'));
    await tester.pumpWidget(const HaliaApp());
    await getIt<SessionCubit>().start();
    await tester.pumpAndSettle();
    expect(find.byType(MinimalErrorState), findsOneWidget);
  });
}
