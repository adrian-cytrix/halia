import 'dart:async';
import 'dart:typed_data';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/models/attachment.dart';
import 'package:halia/domain/repositories/attachment_repository.dart';
import 'package:halia/presentation/bloc/attachment/attachment_bloc.dart';
import 'package:mocktail/mocktail.dart';

class _MockRepo extends Mock implements AttachmentRepository {}

class _MockOpener extends Mock implements FileOpener {}

void main() {
  late _MockRepo repo;
  late _MockOpener opener;

  final receipt = Attachment(
    id: 'f1',
    ownerId: 'e1',
    fileName: 'receipt.jpg',
    sizeBytes: 10,
    addedAt: DateTime(2026, 12, 18),
    path: '/tmp/f1.jpg',
  );
  final photo = NewAttachment(
    fileName: 'photo.jpg',
    bytes: Uint8List.fromList([1, 2, 3]),
  );
  final slip = NewAttachment(
    fileName: 'slip.pdf',
    bytes: Uint8List.fromList([4]),
  );

  setUpAll(() => registerFallbackValue(Uint8List(0)));

  setUp(() {
    repo = _MockRepo();
    opener = _MockOpener();
    when(() => repo.removeStrayFiles()).thenAnswer((_) async {});
  });

  AttachmentBloc build() => AttachmentBloc(repo, opener);

  test('initial state is loading', () {
    expect(build().state, const AttachmentLoading());
  });

  blocTest<AttachmentBloc, AttachmentState>(
    'loads attachments and tidies stray files first',
    setUp: () =>
        when(() => repo.watchAttachments())
            .thenAnswer((_) => Stream.value([receipt])),
    build: build,
    act: (b) => b.add(const LoadAttachments()),
    expect: () => [
      const AttachmentLoading(),
      AttachmentLoaded([receipt]),
    ],
    verify: (_) => verify(() => repo.removeStrayFiles()).called(1),
  );

  blocTest<AttachmentBloc, AttachmentState>(
    'loads an empty list',
    setUp: () =>
        when(() => repo.watchAttachments())
            .thenAnswer((_) => Stream.value(const [])),
    build: build,
    act: (b) => b.add(const LoadAttachments()),
    expect: () => [const AttachmentLoading(), const AttachmentLoaded([])],
  );

  blocTest<AttachmentBloc, AttachmentState>(
    'still loads when tidying fails',
    setUp: () {
      when(() => repo.removeStrayFiles()).thenThrow(const StorageFailure('io'));
      when(() => repo.watchAttachments())
          .thenAnswer((_) => Stream.value([receipt]));
    },
    build: build,
    act: (b) => b.add(const LoadAttachments()),
    expect: () => [
      const AttachmentLoading(),
      AttachmentLoaded([receipt]),
    ],
  );

  blocTest<AttachmentBloc, AttachmentState>(
    'emits Error when the stream fails',
    setUp: () =>
        when(() => repo.watchAttachments())
            .thenAnswer((_) => Stream.error(const StorageFailure('boom'))),
    build: build,
    act: (b) => b.add(const LoadAttachments()),
    expect: () => [
      const AttachmentLoading(),
      const AttachmentError(StorageFailure('boom')),
    ],
  );

  blocTest<AttachmentBloc, AttachmentState>(
    'adds each picked file to the record',
    setUp: () => when(
      () => repo.addAttachment(
        ownerId: any(named: 'ownerId'),
        fileName: any(named: 'fileName'),
        bytes: any(named: 'bytes'),
      ),
    ).thenAnswer((_) async {}),
    build: build,
    act: (b) => b.add(AddAttachments('e1', [photo, slip])),
    expect: () => <AttachmentState>[],
    verify: (_) {
      verify(
        () => repo.addAttachment(
          ownerId: 'e1',
          fileName: 'photo.jpg',
          bytes: photo.bytes,
        ),
      ).called(1);
      verify(
        () => repo.addAttachment(
          ownerId: 'e1',
          fileName: 'slip.pdf',
          bytes: slip.bytes,
        ),
      ).called(1);
    },
  );

  blocTest<AttachmentBloc, AttachmentState>(
    'a refused file surfaces its failure once',
    setUp: () => when(
      () => repo.addAttachment(
        ownerId: any(named: 'ownerId'),
        fileName: any(named: 'fileName'),
        bytes: any(named: 'bytes'),
      ),
    ).thenThrow(const ValidationFailure('too big')),
    build: build,
    seed: () => AttachmentLoaded([receipt]),
    act: (b) => b.add(AddAttachments('e1', [photo])),
    expect: () => [
      AttachmentLoaded(
        [receipt],
        failure: const ValidationFailure('too big'),
        failureSeq: 1,
      ),
    ],
  );

  blocTest<AttachmentBloc, AttachmentState>(
    'deletes the chosen files and an owner\'s files',
    setUp: () {
      when(() => repo.deleteAttachment(any())).thenAnswer((_) async {});
      when(() => repo.deleteAttachmentsOf(any())).thenAnswer((_) async {});
    },
    build: build,
    act: (b) => b
      ..add(const DeleteAttachments(['f1', 'f2']))
      ..add(const DeleteAttachmentsOf('e9')),
    verify: (_) {
      verify(() => repo.deleteAttachment('f1')).called(1);
      verify(() => repo.deleteAttachment('f2')).called(1);
      verify(() => repo.deleteAttachmentsOf('e9')).called(1);
    },
  );

  blocTest<AttachmentBloc, AttachmentState>(
    'opens the stored file',
    setUp: () => when(() => opener.open(any())).thenAnswer((_) async {}),
    build: build,
    act: (b) => b.add(OpenAttachment(receipt)),
    expect: () => <AttachmentState>[],
    verify: (_) => verify(() => opener.open('/tmp/f1.jpg')).called(1),
  );

  blocTest<AttachmentBloc, AttachmentState>(
    'a file no app can open shows a failure',
    setUp: () =>
        when(() => opener.open(any()))
            .thenThrow(const ValidationFailure('No app')),
    build: build,
    seed: () => AttachmentLoaded([receipt]),
    act: (b) => b.add(OpenAttachment(receipt)),
    expect: () => [
      AttachmentLoaded(
        [receipt],
        failure: const ValidationFailure('No app'),
        failureSeq: 1,
      ),
    ],
  );

  test('lists one record\'s files and which records have files', () {
    final state = AttachmentLoaded([
      receipt,
      Attachment(
        id: 'f2',
        ownerId: 'i1',
        fileName: 'slip.pdf',
        sizeBytes: 1,
        addedAt: DateTime(2026, 12, 18),
        path: '/tmp/f2.pdf',
      ),
    ]);
    expect(state.of('e1'), [receipt]);
    expect(state.of('none'), isEmpty);
    expect(state.ownerIds, {'e1', 'i1'});
  });
}
