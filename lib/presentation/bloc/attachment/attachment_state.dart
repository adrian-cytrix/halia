part of 'attachment_bloc.dart';

sealed class AttachmentState extends Equatable {
  const AttachmentState();

  @override
  List<Object?> get props => [];
}

final class AttachmentLoading extends AttachmentState {
  const AttachmentLoading();
}

final class AttachmentLoaded extends AttachmentState {
  const AttachmentLoaded(this.attachments, {this.failure, this.failureSeq = 0});

  /// Oldest first.
  final List<Attachment> attachments;

  /// The last write or open that failed, shown once by the UI.
  final Failure? failure;
  final int failureSeq;

  List<Attachment> of(String ownerId) => [
    for (final a in attachments)
      if (a.ownerId == ownerId) a,
  ];

  /// Ids of the expenses and incomes that have files.
  Set<String> get ownerIds => {for (final a in attachments) a.ownerId};

  AttachmentLoaded withFailure(Failure f, int seq) =>
      AttachmentLoaded(attachments, failure: f, failureSeq: seq);

  @override
  List<Object?> get props => [attachments, failure, failureSeq];
}

final class AttachmentError extends AttachmentState {
  const AttachmentError(this.failure);

  final Failure failure;

  @override
  List<Object?> get props => [failure];
}
