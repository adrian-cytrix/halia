import 'dart:typed_data';

/// Reads the printed text off a receipt or payslip image or PDF, on this
/// device. Nothing is sent anywhere.
abstract interface class ReceiptTextReader {
  /// The text, top to bottom, one line per printed line. Empty when no
  /// text was found. Throws a Failure when the file can't be read.
  Future<String> readText(Uint8List bytes, {required bool isPdf});
}
