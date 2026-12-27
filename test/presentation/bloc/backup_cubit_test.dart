import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/models/backup_summary.dart';
import 'package:halia/domain/repositories/backup_repository.dart';
import 'package:halia/presentation/bloc/backup/backup_cubit.dart';
import 'package:mocktail/mocktail.dart';

class _MockRepository extends Mock implements BackupRepository {}

void main() {
  late _MockRepository repo;
  final summary = BackupSummary(
    createdAt: DateTime(2026, 12, 28, 12),
    attachmentCount: 3,
  );

  setUp(() => repo = _MockRepository());

  blocTest<BackupCubit, BackupState>(
    'saves a backup',
    setUp: () => when(() => repo.saveBackup()).thenAnswer((_) async => true),
    build: () => BackupCubit(repo),
    act: (c) => c.save(),
    expect: () => const [BackupBusy(), BackupSaved()],
  );

  blocTest<BackupCubit, BackupState>(
    'a cancelled save says nothing',
    setUp: () => when(() => repo.saveBackup()).thenAnswer((_) async => false),
    build: () => BackupCubit(repo),
    act: (c) => c.save(),
    expect: () => const [BackupBusy(), BackupIdle()],
  );

  blocTest<BackupCubit, BackupState>(
    'a failed save is reported',
    setUp: () =>
        when(() => repo.saveBackup()).thenThrow(const StorageFailure('full')),
    build: () => BackupCubit(repo),
    act: (c) => c.save(),
    expect: () => [const BackupBusy(), isA<BackupFailed>()],
  );

  blocTest<BackupCubit, BackupState>(
    'opens a backup, and a second tap meanwhile does nothing',
    setUp: () => when(() => repo.openBackup()).thenAnswer((_) async => summary),
    build: () => BackupCubit(repo),
    act: (c) => Future.wait([c.open(), c.open()]),
    expect: () => [const BackupBusy(), BackupOpened(summary)],
    verify: (_) => verify(() => repo.openBackup()).called(1),
  );

  blocTest<BackupCubit, BackupState>(
    'no file picked goes back to idle',
    setUp: () => when(() => repo.openBackup()).thenAnswer((_) async => null),
    build: () => BackupCubit(repo),
    act: (c) => c.open(),
    expect: () => const [BackupBusy(), BackupIdle()],
  );

  blocTest<BackupCubit, BackupState>(
    'a file that is not a backup is reported',
    setUp: () =>
        when(() => repo.openBackup())
            .thenThrow(const ValidationFailure('Not a backup')),
    build: () => BackupCubit(repo),
    act: (c) => c.open(),
    expect: () => const [
      BackupBusy(),
      BackupFailed(ValidationFailure('Not a backup')),
    ],
  );

  blocTest<BackupCubit, BackupState>(
    'discards an opened backup',
    setUp: () => when(() => repo.discardBackup()).thenAnswer((_) async {}),
    build: () => BackupCubit(repo),
    seed: () => BackupOpened(summary),
    act: (c) => c.discard(),
    expect: () => const [BackupBusy(), BackupIdle()],
    verify: (_) => verify(() => repo.discardBackup()).called(1),
  );
}
