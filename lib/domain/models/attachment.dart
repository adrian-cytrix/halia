import 'dart:typed_data';

import 'package:equatable/equatable.dart';

/// A file kept with an expense or income, such as a receipt photo or a
/// payslip PDF. The file itself lives on this device next to the database;
/// [path] is where.
class Attachment extends Equatable {
  const Attachment({
    required this.id,
    required this.ownerId,
    required this.fileName,
    required this.sizeBytes,
    required this.addedAt,
    required this.path,
  });

  final String id;

  /// The expense or income it belongs to.
  final String ownerId;

  /// The name the file had when it was attached, e.g. `payslip-nov.pdf`.
  final String fileName;
  final int sizeBytes;
  final DateTime addedAt;

  /// The stored copy on this device.
  final String path;

  /// Lower-case extension without the dot; empty when there is none.
  String get extension => extensionOf(fileName);

  bool get isImage => imageExtensions.contains(extension);

  static const imageExtensions = {'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp'};

  /// What the picker offers: photos and scans, and PDFs.
  static const pickableExtensions = [...imageExtensions, 'heic', 'pdf'];

  /// Files bigger than this are refused.
  static const maxBytes = 25 * 1024 * 1024;

  static String extensionOf(String fileName) {
    final dot = fileName.lastIndexOf('.');
    return dot < 0 || dot == fileName.length - 1
        ? ''
        : fileName.substring(dot + 1).toLowerCase();
  }

  @override
  List<Object?> get props => [id, ownerId, fileName, sizeBytes, addedAt, path];
}

/// A file the user picked that is not stored yet.
class NewAttachment extends Equatable {
  const NewAttachment({required this.fileName, required this.bytes});

  final String fileName;
  final Uint8List bytes;

  @override
  List<Object?> get props => [fileName, bytes.length];
}
