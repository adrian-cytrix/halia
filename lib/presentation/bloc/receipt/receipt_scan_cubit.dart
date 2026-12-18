import 'dart:typed_data';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../domain/clock.dart';
import '../../../domain/failures.dart';
import '../../../domain/models/attachment.dart';
import '../../../domain/receipts/receipt_parser.dart';
import '../../../domain/repositories/receipt_text_reader.dart';

/// "Read receipt" on the expense and income forms: OCR on this device,
/// then the total, date and merchant picked out of the text. The form
/// fills its fields from [ReceiptScanRead] and calls [reset].
@injectable
class ReceiptScanCubit extends Cubit<ReceiptScanState> {
  ReceiptScanCubit(this._reader, this._clock) : super(const ReceiptScanIdle());

  final ReceiptTextReader _reader;
  final Clock _clock;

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
