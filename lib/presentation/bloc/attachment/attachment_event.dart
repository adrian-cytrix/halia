part of 'attachment_bloc.dart';

sealed class AttachmentEvent extends Equatable {
  const AttachmentEvent();

  @override
  List<Object?> get props => [];
}

final class LoadAttachments extends AttachmentEvent {
  const LoadAttachments();
}

/// Stores [files] with the expense or income [ownerId].
final class AddAttachments extends AttachmentEvent {
  const AddAttachments(this.ownerId, this.files);

  final String ownerId;
  final List<NewAttachment> files;

  @override
  List<Object?> get props => [ownerId, files];
}

final class DeleteAttachments extends AttachmentEvent {
  const DeleteAttachments(this.ids);

  final List<String> ids;

  @override
  List<Object?> get props => [ids];
}

/// Removes every file of a deleted expense or income.
final class DeleteAttachmentsOf extends AttachmentEvent {
  const DeleteAttachmentsOf(this.ownerId);

  final String ownerId;

  @override
  List<Object?> get props => [ownerId];
}

/// Opens the file in the device's app for its type.
final class OpenAttachment extends AttachmentEvent {
  const OpenAttachment(this.attachment);

  final Attachment attachment;

  @override
  List<Object?> get props => [attachment];
}
