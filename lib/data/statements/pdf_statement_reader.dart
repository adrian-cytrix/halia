import 'dart:io';
import 'dart:math' show max, min;
import 'dart:typed_data';

import 'package:injectable/injectable.dart';
import 'package:pdfrx_engine/pdfrx_engine.dart';

import '../../domain/failures.dart';
import '../../domain/repositories/statement_file_reader.dart';

/// PDF text through PDFium, which also opens the password-locked files
/// banks send. PDFium loads on first use, not at start-up.
@LazySingleton(as: StatementFileReader)
class PdfStatementReader implements StatementFileReader {
  @override
  Future<String> readPdf(Uint8List bytes, {String? password}) async {
    PdfDocument? doc;
    try {
      await pdfrxInitialize(tmpPath: Directory.systemTemp.path);
      doc = await PdfDocument.openData(
        bytes,
        passwordProvider: password == null
            ? null
            : createSimplePasswordProvider(password),
      );
      final pages = <String>[];
      for (final page in doc.pages) {
        final text = await page.loadText();
        if (text != null) pages.add(printedLines(text));
      }
      return pages.join('\n').trim();
    } on PdfPasswordException {
      throw PasswordFailure(wasTried: password != null);
    } on PdfException {
      throw const ValidationFailure("Couldn't open that PDF.");
    } catch (e) {
      throw ServiceFailure(
        "Couldn't read PDFs on this device (${e.runtimeType}).",
      );
    } finally {
      await doc?.dispose();
    }
  }

  /// [page]'s characters put back into printed lines, left to right. A PDF
  /// may store a table column by column, which would part a date from its
  /// amount.
  static String printedLines(PdfPageRawText page) {
    final text = page.fullText;
    final chars = <_Glyph>[
      for (var i = 0; i < text.length && i < page.charRects.length; i++)
        if (text[i].trim().isNotEmpty && page.charRects[i].isNotEmpty)
          _Glyph(i, text[i], page.charRects[i]),
    ]..sort((a, b) => b.middle.compareTo(a.middle));

    final lines = <List<_Glyph>>[];
    // The tallest glyph so far stands for its line.
    late _Glyph tallest;
    for (final g in chars) {
      if (lines.isNotEmpty && g.besides(tallest)) {
        lines.last.add(g);
        if (g.box.height > tallest.box.height) tallest = g;
      } else {
        lines.add([g]);
        tallest = g;
      }
    }

    final out = StringBuffer();
    for (final line in lines) {
      line.sort((a, b) => a.box.left.compareTo(b.box.left));
      out.write(line.first.char);
      for (var i = 1; i < line.length; i++) {
        // Characters that don't follow each other in the page's own text
        // are from different words or columns.
        if (line[i].index != line[i - 1].index + 1) out.write(' ');
        out.write(line[i].char);
      }
      out.writeln();
    }
    return out.toString();
  }
}

class _Glyph {
  const _Glyph(this.index, this.char, this.box);

  /// Where it stands in the page's text.
  final int index;
  final String char;
  final PdfRect box;

  double get middle => (box.top + box.bottom) / 2;

  /// Whether both stand on one line: they share a quarter of the shorter
  /// one's height. A comma hangs below the digits around it, but not clear
  /// of them.
  bool besides(_Glyph other) {
    final shared =
        min(box.top, other.box.top) - max(box.bottom, other.box.bottom);
    return shared >= min(box.height, other.box.height) / 4;
  }
}
