/// Statement of Account (SOA) — generic parser.
/// Handles Indian bank SOA formats: header summary block + transaction table.
/// Works on concatenated OCR text from all PDF pages.
class SoaDetails {
  /// All label → value pairs from the summary section (preserves insertion order).
  final Map<String, String> fields;

  /// Parsed transaction rows.
  final List<SoaTransaction> transactions;

  /// Raw OCR text.
  final String rawText;

  const SoaDetails({
    required this.fields,
    required this.transactions,
    required this.rawText,
  });

  // ── Convenience getters ────────────────────────────────────────────────────
  String? _find(List<String> keys) {
    for (final entry in fields.entries) {
      final k = entry.key.toLowerCase();
      if (keys.any((q) => k.contains(q))) return entry.value;
    }
    return null;
  }

  String? get accountNumber =>
      _find(['account no', 'account number', 'a/c no', 'acc no', 'acct no']);
  String? get accountHolder => _find(
      ['account holder', 'customer name', 'name', 'holder', 'account name']);
  String? get bankName => _find(['bank name', 'bank']);
  String? get branchName => _find(['branch name', 'branch']);
  String? get ifscCode => _find(['ifsc']);
  String? get accountType =>
      _find(['account type', 'a/c type', 'type of account', 'product']);
  String? get period => _find([
        'statement period',
        'period',
        'from date',
        'statement from',
        'date range'
      ]);
  String? get openingBalance => _find(['opening balance', 'open bal', 'ob']);
  String? get closingBalance =>
      _find(['closing balance', 'close bal', 'cb', 'available balance']);

  factory SoaDetails.fromText(String text) {
    final lines = text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final fields = <String, String>{};
    final transactions = <SoaTransaction>[];

    // ── Patterns ────────────────────────────────────────────────────────────
    // Label:value — colon, dash, equals, pipe separators
    final labelValueRe =
        RegExp(r'^([A-Za-z][^\n:\-=|]{1,50}?)\s*[:\-=|]\s*(.{1,120})$');

    // Date pattern for transaction rows
    final dateRe = RegExp(r'^\d{1,2}[\/\-\.]\d{1,2}[\/\-\.]\d{2,4}');

    // Transaction table header keywords
    final txHeaderRe = RegExp(r'(value\s*date|txn\s*date|trans.*date|date)',
        caseSensitive: false);
    final txDebitRe =
        RegExp(r'(debit|withdrawal|dr\.?|dr\b)', caseSensitive: false);
    final txCreditRe =
        RegExp(r'(credit|deposit|cr\.?|cr\b)', caseSensitive: false);
    final txBalanceRe = RegExp(r'balance', caseSensitive: false);

    bool inTxTable = false;
    bool headerSeen = false;

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      final lineUpper = line.toUpperCase();

      // ── Detect transaction table header ──────────────────────────────────
      if (!headerSeen &&
          txHeaderRe.hasMatch(line) &&
          txDebitRe.hasMatch(line) &&
          txCreditRe.hasMatch(line) &&
          txBalanceRe.hasMatch(line)) {
        headerSeen = true;
        inTxTable = true;
        continue;
      }

      // ── Parse transaction rows ────────────────────────────────────────────
      if (inTxTable) {
        // Stop on blank-ish separator or summary footer lines
        if (lineUpper.contains('OPENING BALANCE') ||
            lineUpper.contains('CLOSING BALANCE') ||
            lineUpper.contains('TOTAL DEBIT') ||
            lineUpper.contains('TOTAL CREDIT') ||
            lineUpper.contains('END OF STATEMENT')) {
          // Still capture as a field
          final m = labelValueRe.firstMatch(line);
          if (m != null) {
            _addField(fields, m.group(1)!.trim(), m.group(2)!.trim());
          }
          continue;
        }

        if (dateRe.hasMatch(line)) {
          final tx = SoaTransaction.tryParse(line);
          if (tx != null) {
            transactions.add(tx);
            continue;
          }
        }

        // Multi-line description continuation (no date, no amount)
        if (transactions.isNotEmpty &&
            !RegExp(r'[\d,]+\.\d{2}').hasMatch(line) &&
            line.length > 2) {
          final last = transactions.last;
          transactions[transactions.length - 1] = SoaTransaction(
            date: last.date,
            description: '${last.description} $line',
            debit: last.debit,
            credit: last.credit,
            balance: last.balance,
            refNo: last.refNo,
          );
          continue;
        }
      }

      // ── Parse label:value pairs (summary section) ─────────────────────────
      final m = labelValueRe.firstMatch(line);
      if (m != null) {
        final label = m.group(1)!.trim();
        final value = m.group(2)!.trim();
        if (label.length >= 2 &&
            !RegExp(r'^\d+$').hasMatch(label) &&
            value.isNotEmpty) {
          _addField(fields, label, value);
        }
        continue;
      }

      // ── Heuristic: two-column layout (label   value on same line) ─────────
      // e.g. "Account No.          123456789012"
      final twoColMatch =
          RegExp(r'^([A-Za-z][A-Za-z\s\.\/\(\)]{2,35})\s{2,}(.{2,80})$')
              .firstMatch(line);
      if (twoColMatch != null && !inTxTable) {
        final label = twoColMatch.group(1)!.trim();
        final value = twoColMatch.group(2)!.trim();
        if (!RegExp(r'^\d+$').hasMatch(label) && value.isNotEmpty) {
          _addField(fields, label, value);
        }
      }
    }

    // ── Heuristic tx parse if no header found ─────────────────────────────
    if (!headerSeen) {
      for (final line in lines) {
        if (dateRe.hasMatch(line)) {
          final tx = SoaTransaction.tryParse(line);
          if (tx != null) transactions.add(tx);
        }
      }
    }

    // ── Fallback: extract account number if not found ─────────────────────
    if (fields.keys.every((k) => !k.toLowerCase().contains('account'))) {
      final m = RegExp(r'\b(\d{9,18})\b').firstMatch(text);
      if (m != null) _addField(fields, 'Account No.', m.group(1)!);
    }

    // ── Fallback: extract IFSC ────────────────────────────────────────────
    if (fields.keys.every((k) => !k.toLowerCase().contains('ifsc'))) {
      final m =
          RegExp(r'\b([A-Z]{4}0[A-Z0-9]{6})\b').firstMatch(text.toUpperCase());
      if (m != null) _addField(fields, 'IFSC', m.group(1)!);
    }

    return SoaDetails(
        fields: fields, transactions: transactions, rawText: text);
  }

  static void _addField(Map<String, String> map, String label, String value) {
    var key = label;
    var idx = 2;
    while (map.containsKey(key)) {
      key = '$label ($idx)';
      idx++;
    }
    map[key] = value;
  }
}

/// A single transaction row from the statement.
class SoaTransaction {
  final String date;
  final String description;
  final String? debit;
  final String? credit;
  final String? balance;
  final String? refNo;

  const SoaTransaction({
    required this.date,
    required this.description,
    this.debit,
    this.credit,
    this.balance,
    this.refNo,
  });

  /// Tries to parse a line as a transaction row.
  /// Handles formats:
  ///   DD/MM/YYYY  Narration  Ref  Debit  Credit  Balance
  ///   DD/MM/YYYY  Narration  Amount  Dr/Cr  Balance
  static SoaTransaction? tryParse(String line) {
    final dateRe = RegExp(r'^(\d{1,2}[\/\-\.]\d{1,2}[\/\-\.]\d{2,4})\s*');
    final dateMatch = dateRe.firstMatch(line.trim());
    if (dateMatch == null) return null;

    final date = dateMatch.group(1)!;
    final rest = line.substring(dateMatch.end).trim();

    // Extract all decimal amounts (e.g. 1,23,456.78)
    final amountRe = RegExp(r'[\d,]+\.\d{2}');
    final amounts = amountRe.allMatches(rest).map((m) => m.group(0)!).toList();
    if (amounts.isEmpty) return null;

    // Description: text before first amount
    final firstAmtIdx = rest.indexOf(amountRe);
    String description =
        firstAmtIdx > 0 ? rest.substring(0, firstAmtIdx).trim() : '-';

    // Clean up ref numbers from description end
    description = description.replaceAll(RegExp(r'\s+\d{6,20}\s*$'), '').trim();
    if (description.isEmpty) description = '-';

    String? debit, credit, balance;
    final restUpper = rest.toUpperCase();

    if (amounts.length >= 3) {
      // Standard 3-column: debit | credit | balance
      final d = _parseAmt(amounts[0]);
      final c = _parseAmt(amounts[1]);
      debit = d > 0 ? amounts[0] : null;
      credit = c > 0 ? amounts[1] : null;
      balance = amounts[2];
    } else if (amounts.length == 2) {
      balance = amounts.last;
      // Check Dr/Cr marker
      if (RegExp(r'\bCR\b').hasMatch(restUpper)) {
        credit = amounts[0];
      } else {
        debit = amounts[0];
      }
    } else {
      // Single amount — likely balance only
      balance = amounts[0];
    }

    return SoaTransaction(
      date: date,
      description: description,
      debit: debit,
      credit: credit,
      balance: balance,
    );
  }

  static double _parseAmt(String s) =>
      double.tryParse(s.replaceAll(',', '')) ?? 0.0;
}
