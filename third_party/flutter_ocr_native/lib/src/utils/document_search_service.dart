/// Generic document search service.
/// Allows searching within OCR-extracted text from any document type.
class DocumentSearchService {
  /// The raw OCR text from the uploaded document.
  final String _text;

  /// All lines from the document (for line-by-line search results).
  final List<String> _lines;

  /// Source file name (optional, for display purposes).
  final String? fileName;

  /// Document type if detected.
  final String? documentType;

  DocumentSearchService({
    required String text,
    this.fileName,
    this.documentType,
  })  : _text = text,
        _lines = text.split('\n').where((l) => l.trim().isNotEmpty).toList();

  /// The full OCR text.
  String get fullText => _text;

  /// Total number of non-empty lines.
  int get lineCount => _lines.length;

  /// Total character count.
  int get charCount => _text.length;

  /// Total word count.
  int get wordCount =>
      _text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;

  /// Search for a query string in the document.
  /// Returns list of [SearchMatch] with context.
  List<SearchMatch> search(
    String query, {
    bool caseSensitive = false,
    bool wholeWord = false,
    bool useRegex = false,
  }) {
    if (query.isEmpty) return [];

    final matches = <SearchMatch>[];
    Pattern pattern;

    if (useRegex) {
      try {
        pattern = RegExp(query, caseSensitive: caseSensitive);
      } catch (_) {
        // Invalid regex, treat as literal
        pattern = caseSensitive
            ? query
            : RegExp(RegExp.escape(query), caseSensitive: false);
      }
    } else if (wholeWord) {
      final escaped = RegExp.escape(query);
      pattern = RegExp(r'\b' + escaped + r'\b', caseSensitive: caseSensitive);
    } else {
      pattern = caseSensitive
          ? query
          : RegExp(RegExp.escape(query), caseSensitive: false);
    }

    for (int lineIndex = 0; lineIndex < _lines.length; lineIndex++) {
      final line = _lines[lineIndex];
      final lineMatches = pattern.allMatches(line);

      for (final match in lineMatches) {
        matches.add(SearchMatch(
          lineNumber: lineIndex + 1,
          lineText: line,
          matchStart: match.start,
          matchEnd: match.end,
          matchedText: line.substring(match.start, match.end),
          contextBefore: lineIndex > 0 ? _lines[lineIndex - 1] : null,
          contextAfter:
              lineIndex < _lines.length - 1 ? _lines[lineIndex + 1] : null,
        ));
      }
    }

    return matches;
  }

  /// Find all occurrences of a pattern and return count.
  int countMatches(String query, {bool caseSensitive = false}) {
    if (query.isEmpty) return 0;
    final pattern = caseSensitive
        ? query
        : RegExp(RegExp.escape(query), caseSensitive: false);
    return pattern.allMatches(_text).length;
  }

  /// Extract all values matching a label pattern.
  /// E.g., "Account Number", "Name", etc.
  /// Looks for patterns like "Label: Value" or "Label - Value".
  Map<String, String> extractLabelValues({List<String>? targetLabels}) {
    final results = <String, String>{};
    final labelValueRe = RegExp(
      r'^([A-Za-z][A-Za-z\s\.\/\(\)]{1,40}?)\s*[:\-=|]\s*(.{1,150})$',
    );

    for (final line in _lines) {
      final match = labelValueRe.firstMatch(line.trim());
      if (match != null) {
        final label = match.group(1)!.trim();
        final value = match.group(2)!.trim();

        if (targetLabels == null || targetLabels.isEmpty) {
          // Return all label-value pairs
          results[label] = value;
        } else {
          // Only return if label matches any target
          final labelLower = label.toLowerCase();
          for (final target in targetLabels) {
            if (labelLower.contains(target.toLowerCase())) {
              results[label] = value;
              break;
            }
          }
        }
      }
    }

    return results;
  }

  /// Find specific field value by label keywords.
  /// Searches for common patterns like "Account No:", "Account Number -", etc.
  String? findFieldValue(List<String> labelKeywords) {
    final labelValueRe = RegExp(
      r'^([A-Za-z][A-Za-z\s\.\/\(\)]{1,40}?)\s*[:\-=|]\s*(.{1,150})$',
    );

    for (final line in _lines) {
      final match = labelValueRe.firstMatch(line.trim());
      if (match != null) {
        final label = match.group(1)!.trim().toLowerCase();
        for (final keyword in labelKeywords) {
          if (label.contains(keyword.toLowerCase())) {
            return match.group(2)!.trim();
          }
        }
      }
    }
    return null;
  }

  /// Extract all numbers from the document.
  List<ExtractedNumber> extractNumbers({bool includeDecimals = true}) {
    final results = <ExtractedNumber>[];
    final pattern =
        includeDecimals ? RegExp(r'[\d,]+\.?\d*') : RegExp(r'\b\d+\b');

    for (int i = 0; i < _lines.length; i++) {
      final line = _lines[i];
      final matches = pattern.allMatches(line);

      for (final match in matches) {
        final numStr = match.group(0)!;
        final parsed = double.tryParse(numStr.replaceAll(',', ''));
        if (parsed != null && parsed > 0) {
          results.add(ExtractedNumber(
            value: parsed,
            originalText: numStr,
            lineNumber: i + 1,
            lineText: line,
          ));
        }
      }
    }

    return results;
  }

  /// Extract all dates from the document.
  List<ExtractedDate> extractDates() {
    final results = <ExtractedDate>[];

    // Common date patterns
    final patterns = [
      // DD/MM/YYYY or DD-MM-YYYY
      RegExp(r'\b(\d{1,2})[\/\-\.](\d{1,2})[\/\-\.](\d{2,4})\b'),
      // YYYY-MM-DD
      RegExp(r'\b(\d{4})[\/\-\.](\d{1,2})[\/\-\.](\d{1,2})\b'),
      // DD Mon YYYY or DD Month YYYY
      RegExp(
          r'\b(\d{1,2})\s+(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*\s+(\d{2,4})\b',
          caseSensitive: false),
    ];

    for (int i = 0; i < _lines.length; i++) {
      final line = _lines[i];
      for (final pattern in patterns) {
        final matches = pattern.allMatches(line);
        for (final match in matches) {
          results.add(ExtractedDate(
            originalText: match.group(0)!,
            lineNumber: i + 1,
            lineText: line,
          ));
        }
      }
    }

    return results;
  }

  /// Get lines containing specific keywords.
  List<SearchMatch> findLinesContaining(List<String> keywords,
      {bool matchAll = false}) {
    final results = <SearchMatch>[];

    for (int i = 0; i < _lines.length; i++) {
      final line = _lines[i];
      final lineLower = line.toLowerCase();

      bool matches;
      if (matchAll) {
        matches = keywords.every((k) => lineLower.contains(k.toLowerCase()));
      } else {
        matches = keywords.any((k) => lineLower.contains(k.toLowerCase()));
      }

      if (matches) {
        results.add(SearchMatch(
          lineNumber: i + 1,
          lineText: line,
          matchStart: 0,
          matchEnd: line.length,
          matchedText: line,
          contextBefore: i > 0 ? _lines[i - 1] : null,
          contextAfter: i < _lines.length - 1 ? _lines[i + 1] : null,
        ));
      }
    }

    return results;
  }

  /// Highlight search results in HTML format (for rich text display).
  String highlightInText(String query, {bool caseSensitive = false}) {
    if (query.isEmpty) return _text;

    final pattern = RegExp(
      RegExp.escape(query),
      caseSensitive: caseSensitive,
    );

    return _text.replaceAllMapped(pattern, (match) {
      return '<mark>${match.group(0)}</mark>';
    });
  }
}

/// Represents a search match with context.
class SearchMatch {
  /// 1-based line number.
  final int lineNumber;

  /// The full line containing the match.
  final String lineText;

  /// Start position of match within the line.
  final int matchStart;

  /// End position of match within the line.
  final int matchEnd;

  /// The matched text itself.
  final String matchedText;

  /// Previous line for context (if available).
  final String? contextBefore;

  /// Next line for context (if available).
  final String? contextAfter;

  const SearchMatch({
    required this.lineNumber,
    required this.lineText,
    required this.matchStart,
    required this.matchEnd,
    required this.matchedText,
    this.contextBefore,
    this.contextAfter,
  });

  /// Text before the match on the same line.
  String get textBefore => lineText.substring(0, matchStart);

  /// Text after the match on the same line.
  String get textAfter => lineText.substring(matchEnd);
}

/// Represents an extracted number.
class ExtractedNumber {
  final double value;
  final String originalText;
  final int lineNumber;
  final String lineText;

  const ExtractedNumber({
    required this.value,
    required this.originalText,
    required this.lineNumber,
    required this.lineText,
  });
}

/// Represents an extracted date.
class ExtractedDate {
  final String originalText;
  final int lineNumber;
  final String lineText;

  const ExtractedDate({
    required this.originalText,
    required this.lineNumber,
    required this.lineText,
  });
}
