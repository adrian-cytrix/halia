/// Smart Document Search - Universal intelligent search for ALL OCR documents.
///
/// Supports all document types:
/// - **KYC Documents**: Aadhaar, PAN, Passport, Voter ID, Driving License
/// - **Financial Documents**: Bank SOA, Loan Statement, Cheque
/// - **Vehicle Documents**: RC, Insurance
///
/// Understands natural language queries and returns structured answers.
///
/// Example queries:
/// - "name" → Returns actual name from any document
/// - "aadhaar number" → Returns: "1234 5678 9012"
/// - "pan" → Returns: "ABCDE1234F"
/// - "passport number" → Returns passport number
/// - "voter id" / "epic" → Returns EPIC number
/// - "license number" → Returns DL number
/// - "loan amount" → Returns: "₹14,79,134.00"
/// - "EMI" → Returns EMI amount
/// - "cheque number" → Returns cheque number
/// - "registration number" → Returns vehicle registration
class SmartDocumentSearch {
  final String _text;
  final Map<String, String> _extractedFields;
  final String? _documentType;

  SmartDocumentSearch({
    required String text,
    Map<String, String>? extractedFields,
    String? documentType,
  })  : _text = text,
        _extractedFields = extractedFields ?? {},
        _documentType = documentType;

  /// Process a natural language query and return structured answer.
  SmartSearchResult query(String userQuery) {
    final q = userQuery.toLowerCase().trim();

    // Remove common question words
    final cleanQuery = q
        .replaceAll(
            RegExp(
                r"^(what is |what's |show |get |find |tell me |give me |display )"),
            '')
        .replaceAll(RegExp(r'\?$'), '')
        .trim();

    // Try to match against known field patterns
    final result = _matchFieldQuery(cleanQuery);
    if (result != null) return result;

    // Try fuzzy matching against extracted fields
    final fuzzyResult = _fuzzyMatchFields(cleanQuery);
    if (fuzzyResult != null) return fuzzyResult;

    // Fall back to text search
    return _textSearch(cleanQuery);
  }

  /// Match query against known field patterns.
  SmartSearchResult? _matchFieldQuery(String query) {
    // Universal patterns for ALL document types
    final patterns = <List<String>, List<String>>{
      // ══════════════════════════════════════════════════════════════════════
      // COMMON PATTERNS (All Documents)
      // ══════════════════════════════════════════════════════════════════════

      // Name patterns (universal)
      [
        'name',
        'customer name',
        'account holder',
        'borrower',
        'applicant name',
        'holder name',
        'card holder',
        'full name',
        'payee',
        'beneficiary'
      ]: [
        'Name',
        'Customer Name',
        'Account Holder',
        'Borrower',
        'name',
        'customer',
        'Full Name',
        'Card Holder',
        'Payee Name',
        'Beneficiary'
      ],

      // Father's name patterns
      [
        'father',
        'father name',
        "father's name",
        's/o',
        'son of',
        'd/o',
        'daughter of',
        'w/o',
        'wife of',
        'guardian'
      ]: [
        'Father',
        'Father Name',
        "Father's Name",
        'S/O',
        'fatherName',
        'Guardian',
        'D/O',
        'W/O',
        'Husband Name'
      ],

      // Date of Birth patterns
      ['dob', 'date of birth', 'birth date', 'birthday', 'born']: [
        'DOB',
        'Date of Birth',
        'Birth Date',
        'dob',
        'dateOfBirth',
        'YOB',
        'Year of Birth'
      ],

      // Gender patterns
      ['gender', 'sex']: ['Gender', 'Sex', 'gender', 'MALE', 'FEMALE'],

      // Address patterns
      [
        'address',
        'correspondence address',
        'property address',
        'residential address',
        'permanent address',
        'current address',
        'communication address'
      ]: [
        'Address',
        'Correspondence Address',
        'Property Address',
        'address',
        'Permanent Address',
        'Current Address',
        'Communication Address'
      ],

      // Phone patterns
      [
        'phone',
        'mobile',
        'contact',
        'phone number',
        'mobile number',
        'contact number',
        'cell'
      ]: [
        'Phone',
        'Mobile',
        'Contact',
        'Ph',
        'phone',
        'Mobile No',
        'Contact No'
      ],

      // Email patterns
      ['email', 'email id', 'e-mail', 'mail']: [
        'Email',
        'Email ID',
        'E-mail',
        'email'
      ],

      // ══════════════════════════════════════════════════════════════════════
      // AADHAAR CARD PATTERNS
      // ══════════════════════════════════════════════════════════════════════

      [
        'aadhaar',
        'aadhar',
        'aadhaar number',
        'aadhar number',
        'aadhaar no',
        'uid',
        'uidai',
        'aadhaar card',
        'aadhar card'
      ]: [
        'Aadhaar',
        'Aadhaar Number',
        'UID',
        'Aadhaar No',
        'aadhaarNumber',
        'Aadhaar Card Number',
        'UIDAI Number'
      ],

      ['vid', 'virtual id', 'virtual aadhaar']: [
        'VID',
        'Virtual ID',
        'Virtual Aadhaar'
      ],

      // ══════════════════════════════════════════════════════════════════════
      // PAN CARD PATTERNS
      // ══════════════════════════════════════════════════════════════════════

      [
        'pan',
        'pan number',
        'pan no',
        'pan card',
        'permanent account',
        'permanent account number',
        'income tax pan'
      ]: [
        'PAN',
        'PAN Number',
        'PAN No',
        'panNumber',
        'Permanent Account Number'
      ],

      // ══════════════════════════════════════════════════════════════════════
      // PASSPORT PATTERNS
      // ══════════════════════════════════════════════════════════════════════

      ['passport', 'passport number', 'passport no', 'travel document']: [
        'Passport Number',
        'Passport No',
        'passportNumber',
        'Passport',
        'Document No'
      ],

      ['nationality', 'country', 'country of issue', 'place of issue']: [
        'Nationality',
        'Country',
        'Country of Issue',
        'Place of Issue',
        'nationality'
      ],

      ['place of birth', 'birth place', 'pob']: [
        'Place of Birth',
        'Birth Place',
        'POB',
        'placeOfBirth'
      ],

      ['issue date', 'date of issue', 'doi']: [
        'Issue Date',
        'Date of Issue',
        'DOI',
        'issueDate'
      ],

      [
        'expiry',
        'expiry date',
        'date of expiry',
        'doe',
        'valid till',
        'valid upto',
        'validity'
      ]: [
        'Expiry Date',
        'Date of Expiry',
        'DOE',
        'Valid Till',
        'Valid Upto',
        'Validity',
        'expiryDate',
        'validTill'
      ],

      // ══════════════════════════════════════════════════════════════════════
      // VOTER ID / EPIC PATTERNS
      // ══════════════════════════════════════════════════════════════════════

      [
        'voter',
        'voter id',
        'epic',
        'epic number',
        'voter id number',
        'election card',
        'electoral card',
        'voter card'
      ]: [
        'Voter ID',
        'EPIC',
        'EPIC Number',
        'voterId',
        'Voter ID Number',
        'Electoral Photo ID',
        'Election Card Number'
      ],

      ['constituency', 'assembly', 'ac', 'polling station', 'part number']: [
        'Constituency',
        'Assembly',
        'AC',
        'Polling Station',
        'Part Number',
        'Part No'
      ],

      // ══════════════════════════════════════════════════════════════════════
      // DRIVING LICENSE PATTERNS
      // ══════════════════════════════════════════════════════════════════════

      [
        'license',
        'licence',
        'dl',
        'driving license',
        'dl number',
        'driving licence',
        'driver license'
      ]: [
        'Driving License',
        'License Number',
        'DL Number',
        'dlNumber',
        'DL No',
        'Driving Licence Number',
        'License No'
      ],

      [
        'license type',
        'vehicle class',
        'cov',
        'class of vehicle',
        'vehicle category'
      ]: [
        'License Type',
        'Vehicle Class',
        'COV',
        'Class of Vehicle',
        'Vehicle Category',
        'Authorization',
        'Authorisation'
      ],

      ['blood group', 'blood type']: [
        'Blood Group',
        'Blood Type',
        'bloodGroup'
      ],

      ['rto', 'rto code', 'issuing authority', 'issuing office']: [
        'RTO',
        'RTO Code',
        'Issuing Authority',
        'Issuing Office',
        'Authority'
      ],

      // ══════════════════════════════════════════════════════════════════════
      // CHEQUE PATTERNS
      // ══════════════════════════════════════════════════════════════════════

      ['cheque', 'cheque number', 'cheque no', 'check', 'check number']: [
        'Cheque Number',
        'Cheque No',
        'chequeNumber',
        'Check Number',
        'Cheque'
      ],

      ['micr', 'micr code', 'micr number']: [
        'MICR',
        'MICR Code',
        'MICR Number',
        'micrCode'
      ],

      ['ifsc', 'ifsc code', 'bank code']: [
        'IFSC',
        'IFSC Code',
        'ifscCode',
        'Bank Code'
      ],

      ['bank', 'bank name', 'branch', 'branch name', 'branch code']: [
        'Bank',
        'Bank Name',
        'Branch',
        'Branch Name',
        'Branch Code',
        'bankName'
      ],

      ['amount in words', 'rupees']: [
        'Amount in Words',
        'Rupees',
        'amountInWords'
      ],

      // ══════════════════════════════════════════════════════════════════════
      // BANK STATEMENT / SOA PATTERNS
      // ══════════════════════════════════════════════════════════════════════

      ['account number', 'account no', 'a/c number', 'a/c no', 'bank account']:
          [
        'Account Number',
        'Account No',
        'A/C Number',
        'accountNumber',
        'Bank Account Number',
        'Savings Account',
        'Current Account'
      ],

      [
        'balance',
        'closing balance',
        'available balance',
        'ledger balance',
        'current balance'
      ]: [
        'Balance',
        'Closing Balance',
        'Available Balance',
        'Ledger Balance',
        'closingBalance',
        'Current Balance',
        'Net Balance'
      ],

      ['statement period', 'period', 'from date', 'to date', 'statement date']:
          [
        'Statement Period',
        'Period',
        'From Date',
        'To Date',
        'Statement Date',
        'Date Range',
        'Transaction Period'
      ],

      ['debit', 'total debit', 'withdrawal', 'total withdrawal']: [
        'Debit',
        'Total Debit',
        'Withdrawal',
        'Total Withdrawal',
        'totalDebit'
      ],

      ['credit', 'total credit', 'deposit', 'total deposit']: [
        'Credit',
        'Total Credit',
        'Deposit',
        'Total Deposit',
        'totalCredit'
      ],

      // ══════════════════════════════════════════════════════════════════════
      // LOAN STATEMENT PATTERNS
      // ══════════════════════════════════════════════════════════════════════

      ['loan number', 'loan no', 'loan account', 'loan a/c', 'loan id']: [
        'Loan A/C',
        'Loan Account',
        'Loan No',
        'loanAccountNumber',
        'Loan Account Number',
        'Loan ID',
        'Agreement Number'
      ],

      [
        'amount',
        'loan amount',
        'sanctioned amount',
        'disbursed amount',
        'total amount',
        'principal'
      ]: [
        'Amount',
        'Loan Amount',
        'Amt Sanctioned',
        'Amt Disbursed',
        'Total Amount',
        'amtSanctioned',
        'Principal Amount',
        'Sanctioned Amount'
      ],

      [
        'emi',
        'emi amount',
        'instalment',
        'installment',
        'monthly emi',
        'monthly instalment'
      ]: [
        'EMI',
        'EMI Amount',
        'Instalment Amount',
        'emiAmount',
        'Monthly EMI',
        'EMI Per Month',
        'Instalment'
      ],

      ['interest', 'interest rate', 'roi', 'rate of interest', 'rate']: [
        'Interest Rate',
        'ROI',
        'Rate of Interest',
        'rateOfInterest',
        'Interest',
        'Rate',
        'Interest %'
      ],

      ['tenure', 'loan tenure', 'duration', 'loan period', 'term']: [
        'Tenure',
        'Loan Tenure',
        'Period',
        'tenure',
        'Duration',
        'Term',
        'Loan Term'
      ],

      [
        'outstanding',
        'future principal',
        'remaining',
        'principal outstanding',
        'pos'
      ]: [
        'Outstanding',
        'Future Principal',
        'Remaining',
        'Principal Outstanding',
        'POS',
        'Outstanding Principal',
        'Balance Outstanding'
      ],

      ['sanction date', 'loan date', 'disbursement date', 'agreement date']: [
        'Sanction Date',
        'Loan Date',
        'Disbursement Date',
        'sanctionDate',
        'Agreement Date',
        'Date of Sanction'
      ],

      ['maturity', 'maturity date', 'end date', 'last emi date']: [
        'Maturity Date',
        'End Date',
        'Last EMI Date',
        'maturityDate',
        'Loan End Date'
      ],

      [
        'co-applicant',
        'coapplicant',
        'co applicant',
        'joint holder',
        'co-borrower'
      ]: [
        'Co-Applicant',
        'CoApplicant',
        'Co Applicant',
        'Joint Holder',
        'coApplicantName',
        'Co-Borrower',
        'Co Borrower'
      ],

      ['property', 'property address', 'security', 'collateral']: [
        'Property',
        'Property Address',
        'Security',
        'Collateral',
        'Asset'
      ],

      // ══════════════════════════════════════════════════════════════════════
      // VEHICLE RC PATTERNS
      // ══════════════════════════════════════════════════════════════════════

      [
        'registration',
        'registration number',
        'vehicle number',
        'reg no',
        'vehicle registration',
        'rc number'
      ]: [
        'Registration Number',
        'Vehicle Number',
        'Reg No',
        'registrationNumber',
        'Vehicle Registration',
        'RC Number',
        'Registration No'
      ],

      ['chassis', 'chassis number', 'chassis no']: [
        'Chassis Number',
        'Chassis No',
        'chassisNumber',
        'Chassis'
      ],

      ['engine', 'engine number', 'engine no']: [
        'Engine Number',
        'Engine No',
        'engineNumber',
        'Engine'
      ],

      ['owner', 'owner name', 'registered owner']: [
        'Owner',
        'Owner Name',
        'Registered Owner',
        'ownerName',
        'Vehicle Owner'
      ],

      ['make', 'manufacturer', 'maker', 'company']: [
        'Make',
        'Manufacturer',
        'Maker',
        'Company',
        'maker'
      ],

      ['model', 'vehicle model', 'variant']: [
        'Model',
        'Vehicle Model',
        'Variant',
        'model'
      ],

      ['fuel', 'fuel type', 'fuel used']: [
        'Fuel',
        'Fuel Type',
        'Fuel Used',
        'fuelType'
      ],

      ['color', 'colour', 'vehicle color']: [
        'Color',
        'Colour',
        'Vehicle Color',
        'color'
      ],

      ['seating', 'seating capacity', 'seats']: [
        'Seating Capacity',
        'Seats',
        'seatingCapacity',
        'No of Seats'
      ],

      ['registration date', 'reg date', 'date of registration']: [
        'Registration Date',
        'Reg Date',
        'Date of Registration',
        'registrationDate'
      ],

      ['fitness', 'fitness valid', 'fitness upto', 'fitness expiry']: [
        'Fitness Valid',
        'Fitness Upto',
        'Fitness Expiry',
        'fitnessValidTill'
      ],

      ['insurance', 'insurance valid', 'insurance upto', 'insurance expiry']: [
        'Insurance Valid',
        'Insurance Upto',
        'Insurance Expiry',
        'insuranceValidTill'
      ],

      ['puc', 'pollution', 'pucc', 'emission']: [
        'PUC',
        'PUCC',
        'Pollution Valid',
        'Emission',
        'pucValidTill'
      ],

      // ══════════════════════════════════════════════════════════════════════
      // STATUS / GENERAL PATTERNS
      // ══════════════════════════════════════════════════════════════════════

      ['status', 'loan status', 'account status', 'document status']: [
        'Status',
        'Loan Status',
        'Account Status',
        'status',
        'Document Status'
      ],

      ['date', 'transaction date']: ['Date', 'Transaction Date', 'date'],
    };

    // Check each pattern
    for (final entry in patterns.entries) {
      final queryPatterns = entry.key;
      final fieldKeys = entry.value;

      // Check if query matches any pattern
      if (queryPatterns.any((p) => query.contains(p) || p.contains(query))) {
        // Try to find matching field
        for (final key in fieldKeys) {
          // Check in extracted fields
          if (_extractedFields.containsKey(key)) {
            return SmartSearchResult(
              query: query,
              fieldName: key,
              value: _extractedFields[key]!,
              confidence: 1.0,
              resultType: SearchResultType.exactMatch,
            );
          }

          // Check case-insensitive
          for (final fieldEntry in _extractedFields.entries) {
            if (fieldEntry.key.toLowerCase() == key.toLowerCase()) {
              return SmartSearchResult(
                query: query,
                fieldName: fieldEntry.key,
                value: fieldEntry.value,
                confidence: 1.0,
                resultType: SearchResultType.exactMatch,
              );
            }
          }
        }

        // Try extracting from raw text
        final extracted = _extractFromText(fieldKeys);
        if (extracted != null) {
          return SmartSearchResult(
            query: query,
            fieldName: fieldKeys.first,
            value: extracted,
            confidence: 0.8,
            resultType: SearchResultType.extracted,
          );
        }
      }
    }

    return null;
  }

  /// Fuzzy match against extracted fields.
  SmartSearchResult? _fuzzyMatchFields(String query) {
    double bestScore = 0;
    String? bestKey;
    String? bestValue;

    for (final entry in _extractedFields.entries) {
      final keyLower = entry.key.toLowerCase();
      final score = _similarityScore(query, keyLower);

      if (score > bestScore && score > 0.5) {
        bestScore = score;
        bestKey = entry.key;
        bestValue = entry.value;
      }
    }

    if (bestKey != null && bestValue != null) {
      return SmartSearchResult(
        query: query,
        fieldName: bestKey,
        value: bestValue,
        confidence: bestScore,
        resultType: SearchResultType.fuzzyMatch,
      );
    }

    return null;
  }

  /// Calculate similarity score between two strings.
  double _similarityScore(String a, String b) {
    if (a == b) return 1.0;
    if (a.isEmpty || b.isEmpty) return 0.0;

    // Check if one contains the other
    if (a.contains(b) || b.contains(a)) {
      return 0.8;
    }

    // Calculate word overlap
    final wordsA = a.split(RegExp(r'\s+'));
    final wordsB = b.split(RegExp(r'\s+'));

    int matches = 0;
    for (final wordA in wordsA) {
      if (wordsB
          .any((wordB) => wordB.contains(wordA) || wordA.contains(wordB))) {
        matches++;
      }
    }

    if (wordsA.isEmpty) return 0.0;
    return matches / wordsA.length;
  }

  /// Extract value from raw text based on field patterns.
  String? _extractFromText(List<String> fieldKeys) {
    final lines = _text.split('\n');

    for (final line in lines) {
      for (final key in fieldKeys) {
        final keyLower = key.toLowerCase();

        // Check for "Key: Value" or "Key - Value" pattern
        final patterns = [
          RegExp('$keyLower\\s*[:\\-=]\\s*(.+)', caseSensitive: false),
          RegExp('${keyLower.replaceAll(' ', '\\s*')}\\s*[:\\-=]\\s*(.+)',
              caseSensitive: false),
        ];

        for (final pattern in patterns) {
          final match = pattern.firstMatch(line);
          if (match != null) {
            final value = match.group(1)?.trim();
            if (value != null && value.isNotEmpty) {
              return value;
            }
          }
        }
      }
    }

    return null;
  }

  /// Fall back to text search.
  SmartSearchResult _textSearch(String query) {
    final lines = _text.split('\n');
    final matches = <String>[];

    for (final line in lines) {
      if (line.toLowerCase().contains(query)) {
        matches.add(line.trim());
      }
    }

    if (matches.isNotEmpty) {
      return SmartSearchResult(
        query: query,
        fieldName: 'Text Match',
        value: matches.first,
        confidence: 0.5,
        resultType: SearchResultType.textMatch,
        additionalMatches: matches.length > 1 ? matches.skip(1).toList() : null,
      );
    }

    return SmartSearchResult(
      query: query,
      fieldName: null,
      value: null,
      confidence: 0.0,
      resultType: SearchResultType.notFound,
    );
  }

  /// Get all available fields as suggestions based on document type.
  List<String> getSuggestions() {
    final suggestions = <String>[];

    // Common suggestions for all documents
    suggestions.addAll([
      'name',
      'phone',
      'address',
      'date of birth',
    ]);

    final docType = _documentType?.toLowerCase() ?? '';

    // Document-specific suggestions
    if (docType.contains('aadhaar') || docType.contains('aadhar')) {
      suggestions.addAll([
        'aadhaar number',
        'gender',
        'father name',
        'VID',
      ]);
    } else if (docType.contains('pan')) {
      suggestions.addAll([
        'PAN number',
        'father name',
      ]);
    } else if (docType.contains('passport')) {
      suggestions.addAll([
        'passport number',
        'nationality',
        'place of birth',
        'issue date',
        'expiry date',
      ]);
    } else if (docType.contains('voter') || docType.contains('epic')) {
      suggestions.addAll([
        'voter ID',
        'EPIC number',
        'father name',
        'constituency',
      ]);
    } else if (docType.contains('license') ||
        docType.contains('licence') ||
        docType.contains('dl')) {
      suggestions.addAll([
        'license number',
        'vehicle class',
        'valid till',
        'blood group',
        'RTO',
      ]);
    } else if (docType.contains('cheque') || docType.contains('check')) {
      suggestions.addAll([
        'cheque number',
        'MICR code',
        'IFSC code',
        'bank name',
        'amount',
      ]);
    } else if (docType.contains('loan')) {
      suggestions.addAll([
        'loan number',
        'EMI amount',
        'interest rate',
        'tenure',
        'outstanding balance',
        'sanction date',
        'maturity date',
        'co-applicant',
      ]);
    } else if (docType.contains('bank') ||
        docType.contains('soa') ||
        docType.contains('statement')) {
      suggestions.addAll([
        'account number',
        'IFSC code',
        'closing balance',
        'bank name',
        'statement period',
      ]);
    } else if (docType.contains('vehicle') ||
        docType.contains('rc') ||
        docType.contains('registration')) {
      suggestions.addAll([
        'registration number',
        'chassis number',
        'engine number',
        'owner name',
        'make',
        'model',
        'fuel type',
        'fitness valid',
        'insurance valid',
      ]);
    } else {
      // Generic document - add all common suggestions
      suggestions.addAll([
        'aadhaar number',
        'PAN number',
        'account number',
        'voter ID',
        'license number',
        'passport number',
      ]);
    }

    // Add extracted field names as suggestions (without duplicates)
    final lowerSuggestions = suggestions.map((s) => s.toLowerCase()).toSet();
    for (final key in _extractedFields.keys) {
      if (!lowerSuggestions.contains(key.toLowerCase())) {
        suggestions.add(key);
      }
    }

    return suggestions;
  }

  /// Get a quick summary of key fields for any document type.
  Map<String, String> getQuickSummary() {
    final summary = <String, String>{};

    // Priority fields to show (universal across all document types)
    final priorityKeys = [
      // Names
      'Name', 'Customer Name', 'Account Holder', 'name', 'Owner Name',
      'Full Name',

      // ID Numbers (KYC)
      'Aadhaar', 'Aadhaar Number', 'PAN', 'PAN Number',
      'Passport Number', 'Voter ID', 'EPIC', 'EPIC Number',
      'License Number', 'DL Number', 'Driving License',

      // Account/Loan Numbers
      'Account Number', 'Loan A/C', 'Loan Account', 'Cheque Number',

      // Vehicle
      'Registration Number', 'Vehicle Number', 'Chassis Number',
      'Engine Number',

      // Contact
      'Phone', 'Mobile', 'Ph', 'Address',

      // Financial
      'Amount', 'Amt Sanctioned', 'EMI Amount', 'Balance', 'Closing Balance',

      // Status/Dates
      'Status', 'DOB', 'Date of Birth', 'Valid Till', 'Expiry Date',
    ];

    for (final key in priorityKeys) {
      if (_extractedFields.containsKey(key) && !summary.containsKey(key)) {
        summary[key] = _extractedFields[key]!;
        if (summary.length >= 5) break;
      }
    }

    // If less than 5, add more fields
    if (summary.length < 5) {
      for (final entry in _extractedFields.entries) {
        if (!summary.containsKey(entry.key)) {
          summary[entry.key] = entry.value;
          if (summary.length >= 5) break;
        }
      }
    }

    return summary;
  }
}

/// Result type for smart search.
enum SearchResultType {
  exactMatch,
  fuzzyMatch,
  extracted,
  textMatch,
  notFound,
}

/// Result of a smart search query.
class SmartSearchResult {
  /// The original query.
  final String query;

  /// The matched field name (if found).
  final String? fieldName;

  /// The value found (if any).
  final String? value;

  /// Confidence score (0.0 to 1.0).
  final double confidence;

  /// Type of result.
  final SearchResultType resultType;

  /// Additional matches (for text search).
  final List<String>? additionalMatches;

  const SmartSearchResult({
    required this.query,
    required this.fieldName,
    required this.value,
    required this.confidence,
    required this.resultType,
    this.additionalMatches,
  });

  /// Whether a result was found.
  bool get found => value != null && value!.isNotEmpty;

  /// Human-readable result.
  String get displayText {
    if (!found) return 'No result found for "$query"';

    switch (resultType) {
      case SearchResultType.exactMatch:
        return value!;
      case SearchResultType.fuzzyMatch:
        return '$value (matched: $fieldName)';
      case SearchResultType.extracted:
        return value!;
      case SearchResultType.textMatch:
        return value!;
      case SearchResultType.notFound:
        return 'Not found';
    }
  }

  /// Icon suggestion based on field type.
  String get iconHint {
    final field = fieldName?.toLowerCase() ?? '';
    if (field.contains('name')) return 'person';
    if (field.contains('phone') || field.contains('mobile')) return 'phone';
    if (field.contains('address')) return 'location';
    if (field.contains('date')) return 'calendar';
    if (field.contains('amount') ||
        field.contains('balance') ||
        field.contains('emi')) return 'currency';
    if (field.contains('number') || field.contains('no')) return 'tag';
    return 'info';
  }
}

/// Extension to create SmartDocumentSearch from DocumentDetails.
extension SmartSearchExtension on Map<String, String> {
  SmartDocumentSearch toSmartSearch(String rawText, {String? documentType}) {
    return SmartDocumentSearch(
      text: rawText,
      extractedFields: this,
      documentType: documentType,
    );
  }
}
