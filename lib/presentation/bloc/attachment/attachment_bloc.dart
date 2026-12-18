import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../domain/failures.dart';
import '../../../domain/models/attachment.dart';
import '../../../domain/repositories/attachment_repository.dart';

part 'attachment_event.dart';
part 'attachment_state.dart';

/// Receipts and payslips attached to expenses and incomes.
@Scope('session')
@injectable
class AttachmentBloc extends Bloc<AttachmentEvent, AttachmentState> {
  AttachmentBloc(this._repository, this._opener)
    : super(const AttachmentLoading()) {
    on<LoadAttachments>(_onLoad, transformer: restartable());
    on<AddAttachments>(
      (e, emit) => _write(emit, () async {
        for (final f in e.files) {
          await _repository.addAttachment(
            ownerId: e.ownerId,
            fileName: f.fileName,
            bytes: f.bytes,
          );
        }
      }),
      transformer: sequential(),
    );
    on<DeleteAttachments>(
      (e, emit) => _write(emit, () async {
        for (final id in e.ids) {
          await _repository.deleteAttachment(id);
        }
      }),
      transformer: sequential(),
    );
    on<DeleteAttachmentsOf>(
      (e, emit) =>
          _write(emit, () => _repository.deleteAttachmentsOf(e.ownerId)),
      transformer: sequential(),
    );
    on<OpenAttachment>(
      (e, emit) => _write(emit, () => _opener.open(e.attachment.path)),
    );
  }

  final AttachmentRepository _repository;
  final FileOpener _opener;
  int _failureSeq = 0;

  Future<void> _onLoad(
    LoadAttachments event,
    Emitter<AttachmentState> emit,
  ) async {
    emit(const AttachmentLoading());
    try {
      await _repository.removeStrayFiles();
    } catch (_) {
      // Tidying is best effort; the attachments themselves still load.
    }
    await emit.forEach<List<Attachment>>(
      _repository.watchAttachments(),
      onData: (a) => AttachmentLoaded(List.unmodifiable(a)),
      onError: (err, _) => AttachmentError(toFailure(err)),
    );
  }

  Future<void> _write(
    Emitter<AttachmentState> emit,
    Future<void> Function() body,
  ) async {
    try {
      await body();
    } catch (e) {
      final s = state;
      emit(
        s is AttachmentLoaded
            ? s.withFailure(toFailure(e), ++_failureSeq)
            : AttachmentError(toFailure(e)),
      );
    }
  }
}
