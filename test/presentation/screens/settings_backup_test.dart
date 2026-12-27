import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/models/backup_summary.dart';
import 'package:halia/presentation/bloc/backup/backup_cubit.dart';
import 'package:halia/presentation/router/routes.dart';
import 'package:mocktail/mocktail.dart';

import 'harness.dart';

void main() {
  setUpAll(Harness.registerFallbacks);

  final opened = BackupOpened(
    BackupSummary(createdAt: DateTime(2026, 12, 28, 9, 5), attachmentCount: 2),
  );

  Future<Harness> settings(
    WidgetTester tester, [
    List<BackupState> states = const [],
  ]) async {
    final h = Harness();
    when(() => h.backup.save()).thenAnswer((_) async {});
    when(() => h.backup.open()).thenAnswer((_) async {});
    when(() => h.backup.discard()).thenAnswer((_) async {});
    when(() => h.session.restoreBackup()).thenAnswer((_) async {});
    await h.pump(tester);
    whenListen(
      h.backup,
      Stream.fromIterable(states),
      initialState: const BackupIdle(),
    );
    await h.push(tester, Routes.settings.name);
    return h;
  }

  testWidgets('back up and restore start from Settings', (tester) async {
    final h = await settings(tester);
    await tester.ensureVisible(find.text('Restore a backup'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back up my data'));
    await tester.tap(find.text('Restore a backup'));
    verify(() => h.backup.save()).called(1);
    verify(() => h.backup.open()).called(1);
  });

  testWidgets('asks before replacing the data, then restores', (tester) async {
    final h = await settings(tester, [opened]);
    expect(find.text('Replace the data on this device?'), findsOneWidget);
    expect(find.textContaining('28 Dec 2026, 9:05 AM'), findsOneWidget);
    expect(find.textContaining('2 receipts and payslips'), findsOneWidget);
    verifyNever(() => h.session.restoreBackup());
    await tester.tap(find.text('Replace'));
    await tester.pumpAndSettle();
    verify(() => h.session.restoreBackup()).called(1);
  });

  testWidgets('cancelling keeps the data', (tester) async {
    final h = await settings(tester, [opened]);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    verifyNever(() => h.session.restoreBackup());
    verify(() => h.backup.discard()).called(1);
  });

  testWidgets('says why a file cannot be used', (tester) async {
    await settings(tester, const [
      BackupFailed(ValidationFailure('Not a backup')),
    ]);
    expect(find.text('Not a backup'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 10));
  });

  testWidgets('a notice shows once the app opens', (tester) async {
    await Harness().pump(tester, notice: 'Backup restored.', settle: false);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Backup restored.'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 10));
    expect(find.text('Backup restored.'), findsNothing);
  });
}
