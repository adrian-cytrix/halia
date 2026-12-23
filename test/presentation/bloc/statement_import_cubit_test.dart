import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/assistant/ai_provider.dart';
import 'package:halia/domain/clock.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/ledger/statement_parser.dart';
import 'package:halia/domain/money/money.dart';
import 'package:halia/domain/repositories/assistant_repository.dart';
import 'package:halia/domain/repositories/receipt_text_reader.dart';
import 'package:halia/domain/repositories/statement_file_reader.dart';
import 'package:halia/presentation/bloc/ledger/statement_import_cubit.dart';
import 'package:mocktail/mocktail.dart';

class _Pdf extends Mock implements StatementFileReader {}

class _Ocr extends Mock implements ReceiptTextReader {}

class _Ai extends Mock implements AiReceiptReader {}

class _Settings extends Mock implements AssistantSettingsRepository {}

void main() {
  const row = '03 Nov 2026 Deposit 100.00 1,100.00';
  final bytes = Uint8List.fromList([1, 2, 3]);
  late _Pdf pdf;
  late _Ocr ocr;
  late _Ai ai;
  late _Settings settings;
  late StatementImportCubit cubit;

  setUpAll(() {
    registerFallbackValue(Uint8List(0));
    registerFallbackValue(AiProvider.claude);
  });
  setUp(() {
    pdf = _Pdf();
    ocr = _Ocr();
    ai = _Ai();
    settings = _Settings();
    when(settings.getProvider).thenAnswer((_) async => AiProvider.claude);
    when(() => settings.getModel(any())).thenAnswer((_) async => 'model');
    when(() => settings.getApiKey(any())).thenAnswer((_) async => 'key');
    cubit = StatementImportCubit(
      pdf,
      ocr,
      ai,
      settings,
      FixedClock(DateTime(2026, 12, 5)),
    );
  });
  tearDown(() => cubit.close());

  void pdfText(String text) =>
      when(() => pdf.readPdf(any(), password: any(named: 'password')))
          .thenAnswer((_) async => text);
  Future<void> read(String name, [List<int>? data]) => cubit.readFile(
    data == null ? bytes : Uint8List.fromList(data),
    fileName: name,
    currency: Currency.php,
  );

  test('reads a CSV in UTF-8, UTF-16 and Latin-1', () async {
    const csv = 'Date,Details,Amount\n2026-11-03,Café,-5.00\n';
    for (final data in [
      utf8.encode(csv),
      [
        0xFF,
        0xFE,
        for (final c in csv.codeUnits) ...[c & 0xFF, c >> 8],
      ],
      latin1.encode(csv),
    ]) {
      cubit.clear();
      await read('nov.csv', data);
      expect(cubit.state.statement!.lines.single.description, 'Café');
      expect(cubit.state.fileName, 'nov.csv');
    }
  });

  test('a photo goes through OCR, a PDF through its text', () async {
    when(() => ocr.readText(any(), isPdf: false)).thenAnswer((_) async => row);
    await read('page.jpg');
    expect(cubit.state.statement!.lines, hasLength(1));
    pdfText(row);
    await read('nov.pdf');
    expect(cubit.state.fileName, 'nov.pdf');
    verify(() => ocr.readText(any(), isPdf: false)).called(1);
  });

  test('a locked PDF waits for its password', () async {
    when(() => pdf.readPdf(any()))
        .thenThrow(const PasswordFailure(wasTried: false));
    when(() => pdf.readPdf(any(), password: 'bad'))
        .thenThrow(const PasswordFailure(wasTried: true));
    when(() => pdf.readPdf(any(), password: 'good'))
        .thenAnswer((_) async => row);
    await read('nov.pdf');
    expect(cubit.state.locked!.wasTried, isFalse);
    expect(cubit.state.failure, isNull);
    await cubit.unlock('bad');
    expect(cubit.state.locked!.wasTried, isTrue);
    await cubit.unlock('good');
    expect(cubit.state.locked, isNull);
    expect(cubit.state.statement!.lines, hasLength(1));
  });

  test('failures are told, and keep what was read before', () async {
    pdfText(row);
    await read('nov.pdf');
    for (final (name, text) in [
      ('scan.pdf', ''),
      ('letter.pdf', 'Dear customer'),
      ('book.xlsx', ''),
      ('movie.mp4', ''),
    ]) {
      pdfText(text);
      final before = cubit.state.failureSeq;
      await read(name);
      expect(cubit.state.failure, isA<ValidationFailure>(), reason: name);
      expect(cubit.state.failureSeq, before + 1);
      expect(cubit.state.reading, isFalse);
      expect(cubit.state.statement, isNotNull);
    }
  });

  test('pasted text is read too', () {
    cubit.readPasted(row, currency: Currency.php);
    expect(cubit.state.statement!.lines, hasLength(1));
  });

  group('AI', () {
    Future<void> readAi(String name) =>
        cubit.readWithAi(bytes, fileName: name, currency: Currency.php);
    void answers(String a) => when(
      () => ai.ask(
        any(),
        mimeType: any(named: 'mimeType'),
        prompt: any(named: 'prompt'),
        provider: any(named: 'provider'),
        apiKey: any(named: 'apiKey'),
        model: any(named: 'model'),
        maxTokens: any(named: 'maxTokens'),
      ),
    ).thenAnswer((_) async => a);

    test('sends the file with the key and reads the answer', () async {
      pdfText('');
      answers(
        '{"transactions":[{"date":"2026-11-03","amount":"-5.00",'
        '"description":"Fee"}]}',
      );
      await readAi('scan.pdf');
      expect(cubit.state.statement!.lines.single.description, 'Fee');
      verify(
        () => ai.ask(
          bytes,
          mimeType: 'application/pdf',
          prompt: StatementParser.aiPrompt,
          provider: AiProvider.claude,
          apiKey: 'key',
          model: 'model',
          maxTokens: any(named: 'maxTokens'),
        ),
      ).called(1);
    });

    test('never sends a locked PDF, a CSV, or without a key', () async {
      when(() => pdf.readPdf(any()))
          .thenThrow(const PasswordFailure(wasTried: false));
      await readAi('locked.pdf');
      expect(cubit.state.failure!.userMessage, contains('locked'));
      await readAi('nov.csv');
      expect(cubit.state.failure, isA<ValidationFailure>());
      when(() => settings.getApiKey(any())).thenAnswer((_) async => null);
      await readAi('photo.png');
      expect(cubit.state.failure!.userMessage, contains('API key'));
      verifyZeroInteractions(ai);
    });
  });
}
