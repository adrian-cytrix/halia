import 'dart:typed_data';

import 'package:bloc_test/bloc_test.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/assistant/ai_provider.dart';
import 'package:halia/domain/clock.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/receipts/receipt_parser.dart';
import 'package:halia/domain/repositories/assistant_repository.dart';
import 'package:halia/domain/repositories/receipt_text_reader.dart';
import 'package:halia/presentation/bloc/receipt/receipt_scan_cubit.dart';
import 'package:mocktail/mocktail.dart';

class MockReader extends Mock implements ReceiptTextReader {}

class MockAi extends Mock implements AiReceiptReader {}

class MockSettings extends Mock implements AssistantSettingsRepository {}

void main() {
  late MockReader reader;
  late MockAi ai;
  late MockSettings settings;
  final bytes = Uint8List.fromList([1, 2, 3]);
  final clock = FixedClock(DateTime(2026, 12, 18));

  setUpAll(() {
    registerFallbackValue(Uint8List(0));
    registerFallbackValue(AiProvider.claude);
  });
  setUp(() {
    reader = MockReader();
    ai = MockAi();
    settings = MockSettings();
    when(() => settings.getProvider())
        .thenAnswer((_) async => AiProvider.claude);
    when(() => settings.getModel(any()))
        .thenAnswer((_) async => 'claude-haiku-5-5');
    when(() => settings.getApiKey(any()))
        .thenAnswer((_) async => 'sk-ant-test');
  });

  ReceiptScanCubit build() => ReceiptScanCubit(reader, ai, settings, clock);

  void aiAnswers(String answer) => when(
    () => ai.ask(
      any(),
      mimeType: any(named: 'mimeType'),
      prompt: any(named: 'prompt'),
      provider: any(named: 'provider'),
      apiKey: any(named: 'apiKey'),
      model: any(named: 'model'),
    ),
  ).thenAnswer((_) async => answer);

  test('starts idle', () {
    expect(build().state, const ReceiptScanIdle());
  });

  blocTest<ReceiptScanCubit, ReceiptScanState>(
    'reads a photo and picks out the total and date',
    setUp: () =>
        when(() => reader.readText(any(), isPdf: false))
            .thenAnswer((_) async => 'Shop\n12/01/2026\nTOTAL 99.50'),
    build: build,
    act: (c) => c.scan(bytes, fileName: 'receipt.JPG'),
    expect: () => [
      const ReceiptScanReading('receipt.JPG'),
      ReceiptScanRead(
        ReceiptReading(
          total: Decimal.parse('99.50'),
          date: DateTime(2026, 12, 1),
          merchant: 'Shop',
        ),
      ),
    ],
  );

  blocTest<ReceiptScanCubit, ReceiptScanState>(
    'reads a PDF as a PDF',
    setUp: () =>
        when(() => reader.readText(any(), isPdf: true))
            .thenAnswer((_) async => ''),
    build: build,
    act: (c) => c.scan(bytes, fileName: 'payslip.pdf'),
    expect: () => [
      const ReceiptScanReading('payslip.pdf'),
      const ReceiptScanRead(ReceiptReading()),
    ],
    verify: (_) => verify(() => reader.readText(any(), isPdf: true)).called(1),
  );

  blocTest<ReceiptScanCubit, ReceiptScanState>(
    'an OCR failure becomes a failed state',
    setUp: () =>
        when(() => reader.readText(any(), isPdf: false))
            .thenThrow(const ServiceFailure('no engine')),
    build: build,
    act: (c) => c.scan(bytes, fileName: 'r.png'),
    expect: () => [
      const ReceiptScanReading('r.png'),
      isA<ReceiptScanFailed>().having(
        (s) => s.failure.userMessage,
        'message',
        'no engine',
      ),
    ],
  );

  blocTest<ReceiptScanCubit, ReceiptScanState>(
    'a file OCR cannot read is refused without reading',
    build: build,
    act: (c) => c.scan(bytes, fileName: 'notes.heic'),
    expect: () => [isA<ReceiptScanFailed>()],
    verify: (_) =>
        verifyNever(() => reader.readText(any(), isPdf: any(named: 'isPdf'))),
  );

  blocTest<ReceiptScanCubit, ReceiptScanState>(
    'reset goes back to idle',
    build: build,
    seed: () => const ReceiptScanRead(ReceiptReading()),
    act: (c) => c.reset(),
    expect: () => [const ReceiptScanIdle()],
  );

  group('with AI', () {
    blocTest<ReceiptScanCubit, ReceiptScanState>(
      'sends the photo with the saved key and model, and keeps a known category',
      setUp: () => aiAnswers(
        '```json\n{"total": "1,250.75", "date": "2026-12-01", '
        '"merchant": "Mercury Drug", "category": "Health"}\n```',
      ),
      build: build,
      act: (c) => c.scanWithAi(
        bytes,
        fileName: 'r.jpg',
        categories: const ['Food', 'Health'],
      ),
      expect: () => [
        const ReceiptScanReading('r.jpg'),
        ReceiptScanRead(
          ReceiptReading(
            total: Decimal.parse('1250.75'),
            date: DateTime(2026, 12, 1),
            merchant: 'Mercury Drug',
            category: 'Health',
          ),
        ),
      ],
      verify: (_) => verify(
        () => ai.ask(
          bytes,
          mimeType: 'image/jpeg',
          prompt: any(named: 'prompt', that: contains('"Health"')),
          provider: AiProvider.claude,
          apiKey: 'sk-ant-test',
          model: 'claude-haiku-5-5',
        ),
      ).called(1),
    );

    blocTest<ReceiptScanCubit, ReceiptScanState>(
      'drops a category the user does not have and a future date',
      setUp: () => aiAnswers(
        '{"total": null, "date": "2027-01-05", "merchant": null, '
        '"category": "Gadgets"}',
      ),
      build: build,
      act: (c) =>
          c.scanWithAi(bytes, fileName: 'r.pdf', categories: const ['Food']),
      expect: () => [
        const ReceiptScanReading('r.pdf'),
        const ReceiptScanRead(ReceiptReading()),
      ],
    );

    blocTest<ReceiptScanCubit, ReceiptScanState>(
      'without a key it says where to add one',
      setUp: () =>
          when(() => settings.getApiKey(any())).thenAnswer((_) async => null),
      build: build,
      act: (c) => c.scanWithAi(bytes, fileName: 'r.png', categories: const []),
      expect: () => [
        const ReceiptScanReading('r.png'),
        isA<ReceiptScanFailed>().having(
          (s) => s.failure.userMessage,
          'message',
          contains('API key under Ask AI'),
        ),
      ],
    );

    blocTest<ReceiptScanCubit, ReceiptScanState>(
      'a service error becomes a failed state',
      setUp: () => when(
        () => ai.ask(
          any(),
          mimeType: any(named: 'mimeType'),
          prompt: any(named: 'prompt'),
          provider: any(named: 'provider'),
          apiKey: any(named: 'apiKey'),
          model: any(named: 'model'),
        ),
      ).thenThrow(const NetworkFailure()),
      build: build,
      act: (c) => c.scanWithAi(bytes, fileName: 'r.png', categories: const []),
      expect: () => [
        const ReceiptScanReading('r.png'),
        isA<ReceiptScanFailed>(),
      ],
    );

    blocTest<ReceiptScanCubit, ReceiptScanState>(
      'a BMP is refused before anything is sent',
      build: build,
      act: (c) => c.scanWithAi(bytes, fileName: 'r.bmp', categories: const []),
      expect: () => [isA<ReceiptScanFailed>()],
      verify: (_) => verifyNever(() => settings.getApiKey(any())),
    );
  });
}
