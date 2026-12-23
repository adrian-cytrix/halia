import 'dart:convert';
import 'dart:typed_data';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../domain/clock.dart';
import '../../../domain/failures.dart';
import '../../../domain/ledger/statement_parser.dart';
import '../../../domain/models/attachment.dart';
import '../../../domain/money/money.dart';
import '../../../domain/repositories/assistant_repository.dart';
import '../../../domain/repositories/receipt_text_reader.dart';
import '../../../domain/repositories/statement_file_reader.dart';

/// Reads a bank statement so the reconcile page can match it: a CSV export,
/// a PDF, a photo or pasted text, all on this device; or, when the user
/// asks, their own AI service reads the file. What was read is kept only
/// while the page is open.
@injectable
class StatementImportCubit extends Cubit<StatementImportState> {
  StatementImportCubit(
    this._pdf,
    this._ocr,
    this._ai,
    this._settings,
    this._clock,
  ) : super(const StatementImportState());

  final StatementFileReader _pdf;
  final ReceiptTextReader _ocr;
  final AiReceiptReader _ai;
  final AssistantSettingsRepository _settings;
  final Clock _clock;

  static const _tables = {'csv', 'tsv', 'txt'};

  /// What the file picker offers.
  static const extensions = [
    'csv', 'tsv', 'txt', 'pdf', ...Attachment.imageExtensions, //
  ];

  /// What the AI services take, by extension.
  static const _aiMimeTypes = {
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'gif': 'image/gif',
    'webp': 'image/webp',
    'pdf': 'application/pdf',
  };

  /// Reads [bytes] on this device. A locked PDF leaves
  /// [StatementImportState.locked] set until [unlock] opens it.
  Future<void> readFile(
    Uint8List bytes, {
    required String fileName,
    required Currency currency,
    String? password,
  }) async {
    if (state.reading) return;
    final ext = Attachment.extensionOf(fileName);
    emit(state.started(fileName));
    try {
      final String text;
      if (_tables.contains(ext)) {
        text = decodeText(bytes);
      } else if (ext == 'pdf') {
        text = await _pdf.readPdf(bytes, password: password);
        if (text.isEmpty) {
          throw const ValidationFailure(
            'This PDF is a scan with no text in it. Use a photo of each page, '
            'or read it with AI.',
          );
        }
      } else if (Attachment.imageExtensions.contains(ext)) {
        text = await _ocr.readText(bytes, isPdf: false);
      } else if (ext == 'xls' || ext == 'xlsx') {
        throw const ValidationFailure(
          'Save the spreadsheet as CSV first, then choose that file.',
        );
      } else {
        throw const ValidationFailure(
          'Choose a CSV, PDF, JPG or PNG statement.',
        );
      }
      if (isClosed) return;
      _done(
        StatementParser.parse(text, currency: currency, today: _clock.now()),
        fileName,
      );
    } on PasswordFailure catch (f) {
      if (isClosed) return;
      emit(
        state.needsPassword(
          LockedStatement(
            fileName: fileName,
            bytes: bytes,
            currency: currency,
            wasTried: f.wasTried,
          ),
        ),
      );
    } catch (e) {
      if (!isClosed) emit(state.failed(toFailure(e)));
    }
  }

  /// Tries [password] on the locked file.
  Future<void> unlock(String password) async {
    final file = state.locked;
    if (file == null) return;
    await readFile(
      file.bytes,
      fileName: file.fileName,
      currency: file.currency,
      password: password,
    );
  }

  /// Reads lines the user copied out of their statement.
  void readPasted(String text, {required Currency currency}) {
    if (state.reading) return;
    const name = 'Pasted text';
    emit(state.started(name));
    _done(
      StatementParser.parse(text, currency: currency, today: _clock.now()),
      name,
    );
  }

  /// Reads the file with the AI service chosen under Ask AI, with the
  /// user's key.
  Future<void> readWithAi(
    Uint8List bytes, {
    required String fileName,
    required Currency currency,
  }) async {
    if (state.reading) return;
    final mimeType = _aiMimeTypes[Attachment.extensionOf(fileName)];
    emit(state.started(fileName));
    try {
      if (mimeType == null) {
        throw const ValidationFailure(
          'AI reading takes JPG, PNG, WebP or PDF files.',
        );
      }
      if (mimeType == 'application/pdf') await _checkUnlocked(bytes);
      final provider = await _settings.getProvider();
      final key = await _settings.getApiKey(provider);
      if (key == null || key.isEmpty) {
        throw ValidationFailure(
          'Add your ${provider.label} API key under Ask AI first.',
        );
      }
      final answer = await _ai.ask(
        bytes,
        mimeType: mimeType,
        prompt: StatementParser.aiPrompt,
        provider: provider,
        apiKey: key,
        model: await _settings.getModel(provider),
        // A month of transactions is a long answer.
        maxTokens: 16000,
      );
      if (isClosed) return;
      _done(
        StatementParser.parseAiAnswer(answer, currency: currency),
        fileName,
      );
    } catch (e) {
      if (!isClosed) emit(state.failed(toFailure(e)));
    }
  }

  /// AI services can't open a locked PDF; say so before sending it.
  Future<void> _checkUnlocked(Uint8List bytes) async {
    try {
      await _pdf.readPdf(bytes);
    } on PasswordFailure {
      throw const ValidationFailure(
        "This PDF is locked, and AI services can't open locked files. "
        'Choose it with "Choose a file" instead, and enter its password.',
      );
    } on Failure {
      // Not readable here; the AI service may still manage.
    }
  }

  void _done(StatementReading reading, String fileName) => emit(
    reading.isEmpty
        ? state.failed(
            const ValidationFailure(
              "Couldn't find any transactions in that statement.",
            ),
          )
        : StatementImportState(
            statement: reading,
            fileName: fileName,
            failureSeq: state.failureSeq,
          ),
  );

  /// Forgets what was read, or the locked file.
  void clear() => emit(StatementImportState(failureSeq: state.failureSeq));

  /// UTF-8 or UTF-16 (which Excel writes), else Latin-1.
  static String decodeText(Uint8List b) {
    if (b.length >= 2 &&
        (b[0] == 0xFF && b[1] == 0xFE || b[0] == 0xFE && b[1] == 0xFF)) {
      final little = b[0] == 0xFF;
      return String.fromCharCodes([
        for (var i = 2; i + 1 < b.length; i += 2)
          little ? b[i] | b[i + 1] << 8 : b[i] << 8 | b[i + 1],
      ]);
    }
    try {
      return utf8.decode(b);
    } on FormatException {
      return latin1.decode(b);
    }
  }
}

/// A PDF waiting for its password.
class LockedStatement extends Equatable {
  const LockedStatement({
    required this.fileName,
    required this.bytes,
    required this.currency,
    required this.wasTried,
  });

  final String fileName;
  final Uint8List bytes;
  final Currency currency;

  /// The last password didn't open it.
  final bool wasTried;

  @override
  List<Object?> get props => [fileName, currency, wasTried];
}

class StatementImportState extends Equatable {
  const StatementImportState({
    this.reading = false,
    this.fileName = '',
    this.statement,
    this.locked,
    this.failure,
    this.failureSeq = 0,
  });

  /// A file is being read.
  final bool reading;

  /// The file being read, or the one [statement] came from.
  final String fileName;

  /// What was read; kept when reading another file fails.
  final StatementReading? statement;
  final LockedStatement? locked;

  /// The last failure, shown once by the page.
  final Failure? failure;
  final int failureSeq;

  StatementImportState started(String name) => StatementImportState(
    reading: true,
    fileName: name,
    statement: statement,
    locked: locked,
    failureSeq: failureSeq,
  );

  StatementImportState needsPassword(LockedStatement file) =>
      StatementImportState(
        statement: statement,
        locked: file,
        failureSeq: failureSeq,
      );

  StatementImportState failed(Failure f) => StatementImportState(
    statement: statement,
    failure: f,
    failureSeq: failureSeq + 1,
  );

  @override
  List<Object?> get props => [
    reading,
    fileName,
    statement,
    locked,
    failure,
    failureSeq,
  ];
}
