import 'dart:typed_data';

import 'package:bloc_test/bloc_test.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/clock.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/receipts/receipt_parser.dart';
import 'package:halia/domain/repositories/receipt_text_reader.dart';
import 'package:halia/presentation/bloc/receipt/receipt_scan_cubit.dart';
import 'package:mocktail/mocktail.dart';

class MockReader extends Mock implements ReceiptTextReader {}

void main() {
  late MockReader reader;
  final bytes = Uint8List.fromList([1, 2, 3]);
  final clock = FixedClock(DateTime(2026, 12, 18));

  setUpAll(() => registerFallbackValue(Uint8List(0)));
  setUp(() => reader = MockReader());

  ReceiptScanCubit build() => ReceiptScanCubit(reader, clock);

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
}
