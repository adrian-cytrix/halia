import 'dart:typed_data';

import 'package:flutter_ocr_native/flutter_ocr_native.dart';
import 'package:injectable/injectable.dart';

import '../../domain/failures.dart';
import '../../domain/repositories/receipt_text_reader.dart';

/// On-device OCR through the system's own engine: Windows.Media.Ocr on
/// Windows, ML Kit on Android, Vision on iOS and macOS, Tesseract on Linux.
/// Only the first page of a PDF is read. One engine is kept for the
/// life of the app.
@LazySingleton(as: ReceiptTextReader)
class OcrReceiptTextReader implements ReceiptTextReader {
  OcrReader? _reader;

  @override
  Future<String> readText(Uint8List bytes, {required bool isPdf}) async {
    final reader = _reader ??= OcrReader();
    try {
      final result = isPdf
          ? await reader.readFromPdf(bytes)
          : await reader.readFromBytes(bytes);
      // Line by line keeps a label and its figure together.
      final lines = [
        for (final block in result.blocks)
          for (final line in block.lines) line.text,
      ];
      return lines.isEmpty ? result.text : lines.join('\n');
    } on ArgumentError {
      throw const ValidationFailure("Couldn't open that file to read it.");
    } catch (e) {
      throw ServiceFailure(
        "Couldn't read text on this device (${e.runtimeType}).",
      );
    }
  }
}
