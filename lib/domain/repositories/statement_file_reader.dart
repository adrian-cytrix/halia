import 'dart:typed_data';

/// Reads the text of a PDF bank statement, on this device. Nothing is sent
/// anywhere.
abstract interface class StatementFileReader {
  /// Every page's text, one line per printed line. Empty for a scan, which
  /// has no text. Throws a `PasswordFailure` when the file is locked and
  /// [password] is missing or wrong, and another `Failure` when it can't be
  /// read.
  Future<String> readPdf(Uint8List bytes, {String? password});
}
