/// Loan Account Statement parser.
/// Handles Housing Finance / NBFC loan statement formats like Aptus, HDFC Home Loans, etc.
/// Extracts loan details, disbursements, charges, and EMI transaction history.
class LoanStatementDetails {
  /// All extracted label → value pairs from the statement.
  final Map<String, String> fields;

  /// Disbursement entries (date → amount).
  final List<DisbursementEntry> disbursements;

  /// Initial charges breakdown.
  final List<ChargeEntry> initialCharges;

  /// EMI/Payment transaction history.
  final List<LoanTransaction> transactions;

  /// Raw OCR text.
  final String rawText;

  const LoanStatementDetails({
    required this.fields,
    required this.disbursements,
    required this.initialCharges,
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

  // Customer Info
  String? get companyName => _find([
        'aptus',
        'housing finance',
        'hdfc',
        'lic housing',
        'pnb housing',
        'bajaj'
      ]);
  String? get customerName => _find(['name', 'customer', 'borrower']);
  String? get correspondenceAddress =>
      _find(['correspondence address', 'address']);
  String? get phone => _find(['ph', 'phone', 'mobile', 'contact']);
  String? get loanAccountNumber => _find(
      ['loan a/c', 'loan account', 'account no', 'a/c number', 'loan no']);
  String? get coApplicantName =>
      _find(['coapplicant', 'co-applicant', 'co applicant']);

  // Loan Details
  String? get branch => _find(['branch']);
  String? get product => _find(['product', 'loan type', 'scheme']);
  String? get sanctionDate => _find(['sanction date', 'sanction dt']);
  String? get interestRateType => _find(['interest rate type', 'rate type']);
  String? get tenure => _find(['tenure']);
  String? get remainingTenure => _find(['remaining tenure', 'balance tenure']);
  String? get rateOfInterest =>
      _find(['roi', 'rate of interest', 'interest rate']);
  String? get frequency => _find(['frequency', 'repayment frequency']);
  String? get instalmentPeriod =>
      _find(['instal period', 'instalment period', 'emi period']);
  String? get emiAmount =>
      _find(['emi amount', 'emi amt', 'instalment amount']);
  String? get annualPercentageRate => _find(['annual percentage', 'apr']);

  // Financial Summary
  String? get amtSanctioned =>
      _find(['amt sanctioned', 'sanctioned amount', 'loan amount']);
  String? get amtFinanced => _find(['amt financed', 'financed amount']);
  String? get amtDisbursed =>
      _find(['amt disbursed', 'disbursed amount', 'total disbursed']);
  String? get adjustedNetOff => _find(['adjusted net off', 'net off']);
  String? get futurePrincipal =>
      _find(['future principal', 'future prin', 'outstanding principal']);
  String? get instalmentOverdue =>
      _find(['installment overdue', 'instalment overdue', 'emi overdue']);
  String? get preEmiOverdue => _find(['pre-emi overdue', 'preemi overdue']);
  String? get otherOverdues =>
      _find(['other over dues', 'other overdues', 'other charges']);
  String? get gstOverdue => _find(['gst overdue', 'gst due']);
  String? get legalCharges => _find(['legal charges']);
  String? get unadjustedAmount => _find(['unadjusted amount', 'unadjusted']);
  String? get netReceivable =>
      _find(['net receivable', 'total receivable', 'amount due']);
  String? get preEmiPaid => _find(['pre-emi paid', 'preemi paid']);
  String? get status => _find(['status']);
  String? get csPremium => _find(['cs premium', 'credit shield']);
  String? get giPremium => _find(['gi premium', 'general insurance']);

  // Property Details
  String? get propertyAddress => _find(['property address']);

  // Statement Period
  String? get statementPeriod => _find(['statement from', 'period', 'from']);
  String? get statementDate => _find(['date']);

  // Totals from transaction summary
  String? get totalDueForRepayment => _findTotal('due for repayment');
  String? get totalInterestPaid => _findTotal('interest paid');
  String? get totalPrincipalPaid => _findTotal('principal paid');
  String? get totalODC => _findTotal('odc');
  String? get totalBounceDue => _findTotal('bounce due');

  String? _findTotal(String key) {
    // Look for "Total" row values
    for (final tx in transactions) {
      if (tx.particulars.toLowerCase().contains('total')) {
        return null; // Handle in transaction totals
      }
    }
    return null;
  }

  /// Total disbursed amount calculated from disbursement entries.
  double get totalDisbursedAmount {
    return disbursements.fold(0.0, (sum, d) => sum + d.amount);
  }

  /// Total initial charges.
  double get totalInitialCharges {
    return initialCharges.fold(0.0, (sum, c) => sum + c.amount);
  }

  /// Total interest paid from transactions.
  double get totalInterestPaidAmount {
    return transactions.fold(0.0, (sum, tx) => sum + (tx.interestPaid ?? 0));
  }

  /// Total principal paid from transactions.
  double get totalPrincipalPaidAmount {
    return transactions.fold(0.0, (sum, tx) => sum + (tx.principalPaid ?? 0));
  }

  factory LoanStatementDetails.fromText(String text) {
    final lines = text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final fields = <String, String>{};
    final disbursements = <DisbursementEntry>[];
    final initialCharges = <ChargeEntry>[];
    final transactions = <LoanTransaction>[];

    // ── Patterns ────────────────────────────────────────────────────────────

    // Label:value or Label - value patterns
    final labelValueRe = RegExp(
      r'^([A-Za-z][A-Za-z\s\.\/\(\)\-]{1,50}?)\s*[:\-]\s*(.{1,200})$',
    );

    // Date pattern DD/MM/YYYY
    final dateRe = RegExp(r'^\d{1,2}[\/\-]\d{1,2}[\/\-]\d{2,4}');

    // Amount pattern (with commas and decimals)
    final amountRe = RegExp(r'[\d,]+\.?\d*');

    // Disbursement section detection
    final disbHeaderRe =
        RegExp(r'disb.*date|disbursement', caseSensitive: false);

    // Initial charges section detection
    final chargesHeaderRe =
        RegExp(r'initial\s*charges|charge\s*name', caseSensitive: false);

    // Transaction table header detection
    final txHeaderRe = RegExp(
      r'(date.*particulars|particulars.*due\s*for|due\s*for.*repayment)',
      caseSensitive: false,
    );

    bool inDisbSection = false;
    bool inChargesSection = false;
    bool inTxTable = false;

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      final lineUpper = line.toUpperCase();

      // Skip header/footer lines
      if (lineUpper.contains('HEAD OFFICE') ||
          lineUpper.contains('TEL :') ||
          lineUpper.contains('FAX :') ||
          lineUpper.contains('EMAIL :') ||
          lineUpper.contains('THIS IS SYSTEM GENERATED')) {
        continue;
      }

      // ── Detect section headers ──────────────────────────────────────────

      if (disbHeaderRe.hasMatch(line) && lineUpper.contains('AMT')) {
        inDisbSection = true;
        inChargesSection = false;
        inTxTable = false;
        continue;
      }

      if (chargesHeaderRe.hasMatch(line)) {
        inDisbSection = false;
        inChargesSection = true;
        inTxTable = false;
        continue;
      }

      if (txHeaderRe.hasMatch(line) ||
          (lineUpper.contains('DATE') &&
              lineUpper.contains('PARTICULARS') &&
              lineUpper.contains('REPAYMENT'))) {
        inDisbSection = false;
        inChargesSection = false;
        inTxTable = true;
        continue;
      }

      // ── Parse disbursement entries ────────────────────────────────────────
      if (inDisbSection && dateRe.hasMatch(line)) {
        final parts = line.split(RegExp(r'\s+'));
        if (parts.length >= 2) {
          final date = parts[0];
          final amtMatch = amountRe.allMatches(line).lastOrNull;
          if (amtMatch != null) {
            final amt = _parseAmount(amtMatch.group(0)!);
            if (amt > 0) {
              disbursements.add(DisbursementEntry(date: date, amount: amt));
            }
          }
        }
        continue;
      }

      // ── Parse initial charges ─────────────────────────────────────────────
      if (inChargesSection) {
        // Look for charge name followed by amount
        final amounts = amountRe.allMatches(line).toList();
        if (amounts.isNotEmpty) {
          final lastAmt = _parseAmount(amounts.last.group(0)!);
          if (lastAmt > 0) {
            // Extract charge name (text before the amount)
            final amtStart = amounts.last.start;
            String chargeName = line.substring(0, amtStart).trim();
            // Clean up charge name
            chargeName = chargeName
                .replaceAll(
                    RegExp(r'\(Incl\.?\s*of\s*GST\)', caseSensitive: false), '')
                .replaceAll(RegExp(r'[:\-]$'), '')
                .trim();
            if (chargeName.length > 2) {
              initialCharges
                  .add(ChargeEntry(name: chargeName, amount: lastAmt));
            }
          }
        }
        // Check if we're leaving charges section
        if (lineUpper.contains('DATE') && lineUpper.contains('PARTICULARS')) {
          inChargesSection = false;
          inTxTable = true;
        }
        continue;
      }

      // ── Parse transaction rows ────────────────────────────────────────────
      if (inTxTable && dateRe.hasMatch(line)) {
        final tx = LoanTransaction.tryParse(line, lines, i);
        if (tx != null) {
          transactions.add(tx);
        }
        continue;
      }

      // ── Parse Total row ───────────────────────────────────────────────────
      if (lineUpper.startsWith('TOTAL')) {
        final amounts =
            amountRe.allMatches(line).map((m) => m.group(0)!).toList();
        if (amounts.isNotEmpty) {
          _addField(fields, 'Total Due for Repayment',
              amounts.isNotEmpty ? amounts[0] : '-');
          _addField(fields, 'Total Interest Paid',
              amounts.length > 1 ? amounts[1] : '-');
          _addField(fields, 'Total Principal Paid',
              amounts.length > 2 ? amounts[2] : '-');
          _addField(fields, 'Total ODC', amounts.length > 3 ? amounts[3] : '-');
        }
        inTxTable = false;
        continue;
      }

      // ── Parse label:value pairs ───────────────────────────────────────────
      final m = labelValueRe.firstMatch(line);
      if (m != null && !inTxTable) {
        final label = m.group(1)!.trim();
        var value = m.group(2)!.trim();

        // Skip if label is a date or just numbers
        if (dateRe.hasMatch(label) || RegExp(r'^\d+$').hasMatch(label))
          continue;

        // Handle multi-line addresses
        if (label.toLowerCase().contains('address')) {
          // Collect following lines that look like address continuation
          final addressLines = [value];
          for (int j = i + 1; j < lines.length && j < i + 10; j++) {
            final nextLine = lines[j].trim();
            if (nextLine.startsWith(':') ||
                (nextLine.length < 60 &&
                    !nextLine.contains(':') &&
                    !dateRe.hasMatch(nextLine) &&
                    !labelValueRe.hasMatch(nextLine))) {
              addressLines.add(nextLine.replaceFirst(':', '').trim());
            } else {
              break;
            }
          }
          value = addressLines.where((l) => l.isNotEmpty).join(', ');
        }

        if (label.length >= 2 && value.isNotEmpty) {
          _addField(fields, label, value);
        }
        continue;
      }

      // ── Two-column layout parsing ─────────────────────────────────────────
      // Handle lines like "Branch : DHARMAPURI    Amt Sanctioned : 1479134.00"
      final colonParts = line.split(RegExp(r'\s{2,}'));
      for (final part in colonParts) {
        final partMatch = labelValueRe.firstMatch(part.trim());
        if (partMatch != null) {
          final label = partMatch.group(1)!.trim();
          final value = partMatch.group(2)!.trim();
          if (label.length >= 2 &&
              value.isNotEmpty &&
              !dateRe.hasMatch(label)) {
            _addField(fields, label, value);
          }
        }
      }
    }

    // ── Extract company name from first line ────────────────────────────────
    for (final line in lines.take(5)) {
      if (line.toLowerCase().contains('housing finance') ||
          line.toLowerCase().contains('home loan') ||
          line.toLowerCase().contains('ltd')) {
        if (!fields.containsKey('Company')) {
          _addField(fields, 'Company', line.trim());
        }
        break;
      }
    }

    // ── Extract statement period from header ────────────────────────────────
    for (final line in lines.take(10)) {
      final periodMatch = RegExp(
        r'(?:statement|account)\s*(?:from)?\s*(\d{1,2}[\/\-]\d{1,2}[\/\-]\d{2,4})\s*(?:to)\s*(\d{1,2}[\/\-]\d{1,2}[\/\-]\d{2,4})',
        caseSensitive: false,
      ).firstMatch(line);
      if (periodMatch != null) {
        _addField(fields, 'Statement Period',
            '${periodMatch.group(1)} to ${periodMatch.group(2)}');
        break;
      }
    }

    // ── Extract loan account number if not found ────────────────────────────
    if (!fields.keys.any((k) => k.toLowerCase().contains('loan'))) {
      final loanNoMatch = RegExp(r'\b([A-Z]{2,6}\d{6,12})\b').firstMatch(text);
      if (loanNoMatch != null) {
        _addField(fields, 'Loan A/C Number', loanNoMatch.group(1)!);
      }
    }

    return LoanStatementDetails(
      fields: fields,
      disbursements: disbursements,
      initialCharges: initialCharges,
      transactions: transactions,
      rawText: text,
    );
  }

  static void _addField(Map<String, String> map, String label, String value) {
    // Normalize label
    label = label.trim();
    if (label.isEmpty || value.isEmpty) return;

    // Avoid duplicates
    var key = label;
    var idx = 2;
    while (map.containsKey(key)) {
      // If same value, skip
      if (map[key] == value) return;
      key = '$label ($idx)';
      idx++;
    }
    map[key] = value;
  }

  static double _parseAmount(String s) {
    return double.tryParse(s.replaceAll(',', '').replaceAll('-', '')) ?? 0.0;
  }
}

/// A disbursement entry.
class DisbursementEntry {
  final String date;
  final double amount;

  const DisbursementEntry({required this.date, required this.amount});

  String get formattedAmount => amount.toStringAsFixed(2);
}

/// An initial charge entry.
class ChargeEntry {
  final String name;
  final double amount;

  const ChargeEntry({required this.name, required this.amount});

  String get formattedAmount => amount.toStringAsFixed(2);
}

/// A loan transaction row (EMI due, payment, penalty, etc.).
class LoanTransaction {
  final String date;
  final String particulars;
  final double? dueForRepayment;
  final double? interestPaid;
  final double? principalPaid;
  final double? odcDue;
  final double? odcPaid;
  final double? bounceDue;
  final double? bouncePaid;
  final double? otherDue;
  final double? otherPaid;
  final double? futurePrincipal;
  final double? runningBalance;
  final String? npaCategory;

  const LoanTransaction({
    required this.date,
    required this.particulars,
    this.dueForRepayment,
    this.interestPaid,
    this.principalPaid,
    this.odcDue,
    this.odcPaid,
    this.bounceDue,
    this.bouncePaid,
    this.otherDue,
    this.otherPaid,
    this.futurePrincipal,
    this.runningBalance,
    this.npaCategory,
  });

  /// Whether this is a payment transaction (credit).
  bool get isPayment => particulars.toLowerCase().contains('payment');

  /// Whether this is a due/debit transaction.
  bool get isDue => particulars.toLowerCase().contains('due');

  /// Whether this is a penalty/charge.
  bool get isPenalty =>
      particulars.toLowerCase().contains('penal') ||
      particulars.toLowerCase().contains('delayed') ||
      particulars.toLowerCase().contains('bounce') ||
      particulars.toLowerCase().contains('dishonour');

  /// Transaction type for display.
  String get transactionType {
    if (isPayment) return 'Payment';
    if (isPenalty) return 'Penalty/Charge';
    if (isDue) return 'EMI Due';
    return 'Other';
  }

  /// Primary amount for this transaction.
  double get primaryAmount {
    if (isPayment) return (interestPaid ?? 0) + (principalPaid ?? 0);
    if (isDue) return dueForRepayment ?? 0;
    return odcDue ?? bounceDue ?? 0;
  }

  static LoanTransaction? tryParse(
      String line, List<String> allLines, int lineIndex) {
    final dateRe = RegExp(r'^(\d{1,2}[\/\-]\d{1,2}[\/\-]\d{2,4})');
    final dateMatch = dateRe.firstMatch(line.trim());
    if (dateMatch == null) return null;

    final date = dateMatch.group(1)!;
    var rest = line.substring(dateMatch.end).trim();

    // Extract all amounts from the line
    final amountRe = RegExp(r'[\d,]+\.?\d*');
    final amounts = amountRe.allMatches(rest).map((m) => m.group(0)!).toList();

    // Extract particulars (text before first numeric value)
    String particulars = rest;
    final firstAmtMatch = amountRe.firstMatch(rest);
    if (firstAmtMatch != null) {
      particulars = rest.substring(0, firstAmtMatch.start).trim();
    }

    // Clean up particulars - remove embedded amounts like "(Rs.28585.00/-)"
    particulars = particulars
        .replaceAll(RegExp(r'\(Rs\.?[\d,\.]+\/?-?\)', caseSensitive: false), '')
        .replaceAll(
            RegExp(r'\(ENACH\s*Amt[\d,\.]+\/?-?\)', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    // Handle multi-line particulars
    if (lineIndex + 1 < allLines.length) {
      final nextLine = allLines[lineIndex + 1].trim();
      // If next line doesn't start with date and isn't a header, it might be continuation
      if (!dateRe.hasMatch(nextLine) &&
          !nextLine.toUpperCase().contains('TOTAL') &&
          nextLine.length < 50 &&
          !nextLine.contains(':')) {
        // Check if it looks like text continuation (not just numbers)
        if (RegExp(r'[A-Za-z]').hasMatch(nextLine)) {
          particulars = '$particulars $nextLine';
        }
      }
    }

    if (particulars.isEmpty) particulars = '-';

    // Parse amounts based on position
    // Column order: Due for Repayment, Interest Paid, Principal Paid, ODC Due, ODC Paid,
    //               Bounce Due, Bounce Paid, Other Due, Other Paid, Future Prin, Running Balance

    double? dueForRepayment, interestPaid, principalPaid;
    double? odcDue, odcPaid, bounceDue, bouncePaid;
    double? otherDue, otherPaid, futurePrincipal, runningBalance;

    if (amounts.isNotEmpty) {
      // The last amount is typically Running Balance
      // Second to last is typically Future Principal

      final particularsLower = particulars.toLowerCase();

      if (particularsLower.contains('due for instalment') ||
          particularsLower.contains('due for pre-emi')) {
        // Due entry: first amount is due for repayment, last two are future prin and balance
        dueForRepayment = _parseAmt(amounts[0]);
        if (amounts.length >= 3) {
          futurePrincipal = _parseAmt(amounts[amounts.length - 2]);
          runningBalance = _parseAmt(amounts.last);
        } else if (amounts.length == 2) {
          runningBalance = _parseAmt(amounts.last);
        }
      } else if (particularsLower.contains('payment')) {
        // Payment entry: first amount is interest paid, second is principal paid
        if (amounts.length >= 1) interestPaid = _parseAmt(amounts[0]);
        if (amounts.length >= 2) principalPaid = _parseAmt(amounts[1]);
        if (amounts.length >= 3)
          futurePrincipal = _parseAmt(amounts[amounts.length - 2]);
        if (amounts.length >= 2) runningBalance = _parseAmt(amounts.last);
      } else if (particularsLower.contains('delayed') ||
          particularsLower.contains('penal') ||
          particularsLower.contains('overdue')) {
        // ODC/Penalty entry
        if (amounts.length >= 1) odcDue = _parseAmt(amounts[0]);
        if (amounts.length >= 3) {
          futurePrincipal = _parseAmt(amounts[amounts.length - 2]);
          runningBalance = _parseAmt(amounts.last);
        }
      } else if (particularsLower.contains('bounce') ||
          particularsLower.contains('dishonour')) {
        // Bounce charge
        if (amounts.length >= 1) bounceDue = _parseAmt(amounts[0]);
        if (amounts.length >= 3) {
          futurePrincipal = _parseAmt(amounts[amounts.length - 2]);
          runningBalance = _parseAmt(amounts.last);
        }
      } else {
        // Generic: try to extract what we can
        if (amounts.length >= 2) {
          runningBalance = _parseAmt(amounts.last);
          futurePrincipal = _parseAmt(amounts[amounts.length - 2]);
        }
      }
    }

    return LoanTransaction(
      date: date,
      particulars: particulars,
      dueForRepayment: dueForRepayment,
      interestPaid: interestPaid,
      principalPaid: principalPaid,
      odcDue: odcDue,
      odcPaid: odcPaid,
      bounceDue: bounceDue,
      bouncePaid: bouncePaid,
      otherDue: otherDue,
      otherPaid: otherPaid,
      futurePrincipal: futurePrincipal,
      runningBalance: runningBalance,
    );
  }

  static double? _parseAmt(String s) {
    if (s == '-' || s.isEmpty) return null;
    final val = double.tryParse(s.replaceAll(',', ''));
    return (val != null && val > 0) ? val : null;
  }
}
