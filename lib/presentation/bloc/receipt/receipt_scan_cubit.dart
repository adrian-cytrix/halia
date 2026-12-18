import 'dart:typed_data';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../domain/assistant/ai_provider.dart';
import '../../../domain/clock.dart';
import '../../../domain/failures.dart';
import '../../../domain/models/attachment.dart';
import '../../../domain/receipts/receipt_parser.dart';
import '../../../domain/repositories/assistant_repository.dart';
import '../../../domain/repositories/receipt_text_reader.dart';

/// "Read a receipt" on the expense and income forms: OCR on this device,
/// then the total, date and merchant picked out of the text; or, when the
/// user asks, their own AI service reads the file. The form fills its
/// fields from [ReceiptScanRead] and calls [reset].
@injectable
class ReceiptScanCubit extends Cubit<ReceiptScanState> {
  ReceiptScanCubit(this._reader, this._ai, this._settings, this._clock)
    : super(const ReceiptScanIdle());

  final ReceiptTextReader _reader;
  final AiReceiptReader _ai;
  final AssistantSettingsRepository _settings;
  final Clock _clock;

  /// What the AI services take, by extension.
  static const _aiMimeTypes = {
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'gif': 'image/gif',
    'webp': 'image/webp',
    'pdf': 'application/pdf',
  };

  /// Whether [fileName] is something OCR can read.
  static bool canRead(String fileName) {
    final ext = Attachment.extensionOf(fileName);
    return ext == 'pdf' || Attachment.imageExtensions.contains(ext);
  }

  Future<void> scan(Uint8List bytes, {required String fileName}) async {
    if (state is ReceiptScanReading) return;
    if (!canRead(fileName)) {
      emit(
        const ReceiptScanFailed(
          ValidationFailure('Only photos (JPG, PNG) and PDFs can be read.'),
        ),
      );
      return;
    }
    emit(ReceiptScanReading(fileName));
    try {
      final text = await _reader.readText(
        bytes,
        isPdf: Attachment.extensionOf(fileName) == 'pdf',
      );
      emit(ReceiptScanRead(ReceiptParser.parse(text, today: _clock.now())));
    } catch (e) {
      emit(ReceiptScanFailed(toFailure(e)));
    }
  }

  /// Reads the file with the AI service chosen under Ask AI, with the
  /// user's key, and picks the best of [categories] too.
  Future<void> scanWithAi(
    Uint8List bytes, {
    required String fileName,
    required List<String> categories,
  }) async {
    if (state is ReceiptScanReading) return;
    final mimeType = _aiMimeTypes[Attachment.extensionOf(fileName)];
    if (mimeType == null) {
      emit(
        const ReceiptScanFailed(
          ValidationFailure('AI reading takes JPG, PNG, WebP or PDF files.'),
        ),
      );
      return;
    }
    emit(ReceiptScanReading(fileName));
    try {
      final AiProvider provider = await _settings.getProvider();
      final key = await _settings.getApiKey(provider);
      if (key == null || key.isEmpty) {
        throw ValidationFailure(
          'Add your ${provider.label} API key under Ask AI first.',
        );
      }
      final answer = await _ai.ask(
        bytes,
        mimeType: mimeType,
        prompt: ReceiptParser.aiPrompt(categories),
        provider: provider,
        apiKey: key,
        model: await _settings.getModel(provider),
      );
      emit(
        ReceiptScanRead(
          ReceiptParser.parseAiAnswer(
            answer,
            today: _clock.now(),
            categories: categories,
          ),
        ),
      );
    } catch (e) {
      emit(ReceiptScanFailed(toFailure(e)));
    }
  }

  void reset() => emit(const ReceiptScanIdle());
}

sealed class ReceiptScanState extends Equatable {
  const ReceiptScanState();

  @override
  List<Object?> get props => [];
}

final class ReceiptScanIdle extends ReceiptScanState {
  const ReceiptScanIdle();
}

final class ReceiptScanReading extends ReceiptScanState {
  const ReceiptScanReading(this.fileName);

  final String fileName;

  @override
  List<Object?> get props => [fileName];
}

/// Done; [reading] can be empty when nothing useful was printed.
final class ReceiptScanRead extends ReceiptScanState {
  const ReceiptScanRead(this.reading);

  final ReceiptReading reading;

  @override
  List<Object?> get props => [reading];
}

final class ReceiptScanFailed extends ReceiptScanState {
  const ReceiptScanFailed(this.failure);

  final Failure failure;

  @override
  List<Object?> get props => [failure];
}
