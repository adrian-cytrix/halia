import 'dart:typed_data';

import '../assistant/ai_provider.dart';

/// Reads the printed text off a receipt or payslip image or PDF, on this
/// device. Nothing is sent anywhere.
abstract interface class ReceiptTextReader {
  /// The text, top to bottom, one line per printed line. Empty when no
  /// text was found. Throws a Failure when the file can't be read.
  Future<String> readText(Uint8List bytes, {required bool isPdf});
}

/// Reads a receipt or payslip with the user's AI service and their own
/// key: the file is sent to that service. Throws a Failure on errors.
abstract interface class AiReceiptReader {
  /// The model's answer to [prompt] about the file, as text. [maxTokens]
  /// caps its length where the service asks for a cap.
  Future<String> ask(
    Uint8List bytes, {
    required String mimeType,
    required String prompt,
    required AiProvider provider,
    required String apiKey,
    required String model,
    int maxTokens = 2000,
  });
}
