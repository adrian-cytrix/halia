import 'package:flutter/material.dart';

import 'document_number_validator.dart';

/// Detected document types.
enum DetectedDocType {
  aadhaar,
  pan,
  passport,
  drivingLicense,
  voterId,
  cheque,
  vehicleReport,
  statementOfAccount,
  loanStatement,
  unknown,
}

/// Auto-detects document type from OCR text.
class DocumentTypeDetector {
  /// Detects the document type from OCR text.
  /// Analyzes keywords and number patterns to determine the document.
  static DetectedDocType detect(String text) {
    final upper = text.toUpperCase();

    // Score each type
    final scores = <DetectedDocType, int>{};

    // Aadhaar
    scores[DetectedDocType.aadhaar] = _scoreAadhaar(upper, text);

    // PAN
    scores[DetectedDocType.pan] = _scorePan(upper, text);

    // Passport
    scores[DetectedDocType.passport] = _scorePassport(upper, text);

    // Driving License
    scores[DetectedDocType.drivingLicense] = _scoreDL(upper, text);

    // Voter ID
    scores[DetectedDocType.voterId] = _scoreVoterId(upper, text);

    // Cheque
    scores[DetectedDocType.cheque] = _scoreCheque(upper, text);

    // Vehicle Report
    scores[DetectedDocType.vehicleReport] = _scoreVehicleReport(upper, text);

    // Statement of Account
    scores[DetectedDocType.statementOfAccount] = _scoreSoa(upper, text);

    // Loan Statement (Housing Finance, NBFC)
    scores[DetectedDocType.loanStatement] = _scoreLoanStatement(upper, text);

    // Pick highest score
    final best = scores.entries.reduce((a, b) => a.value >= b.value ? a : b);
    return best.value > 0 ? best.key : DetectedDocType.unknown;
  }

  static int _scoreAadhaar(String upper, String text) {
    int score = 0;
    if (upper.contains('AADHAAR') || upper.contains('UIDAI')) score += 5;
    if (upper.contains('UNIQUE IDENTIFICATION')) score += 5;
    // 12-digit pattern (unmasked)
    if (RegExp(r'(?<!\d)\d{4}[\s\-]+\d{4}[\s\-]+\d{4}(?!\d)').hasMatch(text))
      score += 4;
    // Masked pattern XXXX XXXX 1234
    if (RegExp(r'XXXX[\s\-]+XXXX[\s\-]+\d{4}').hasMatch(text)) score += 4;
    if (DocumentNumberValidator.extractAadhaar(text) != null) score += 3;
    // Generic fields boost only if some Aadhaar signal exists
    if (score > 0) {
      if (upper.contains('GOVERNMENT OF INDIA')) score += 1;
      if (upper.contains('DOB') || upper.contains('DATE OF BIRTH')) score += 1;
      if (upper.contains('S/O') ||
          upper.contains('D/O') ||
          upper.contains('W/O')) score += 1;
    }
    // DOB + 12 digits without keyword is still likely Aadhaar
    if (score == 0 &&
        (upper.contains('DOB') ||
            upper.contains('MALE') ||
            upper.contains('FEMALE'))) {
      if (RegExp(r'(?<!\d)\d{4}[\s\-]+\d{4}[\s\-]+\d{4}(?!\d)')
              .hasMatch(text) ||
          RegExp(r'XXXX[\s\-]+XXXX[\s\-]+\d{4}').hasMatch(text)) {
        score += 3;
      }
    }
    return score;
  }

  static int _scorePan(String upper, String text) {
    int score = 0;
    if (upper.contains('INCOME TAX')) score += 3;
    if (upper.contains('PERMANENT ACCOUNT')) score += 3;
    if (upper.contains('PAN')) score += 1;
    // Also match partial keywords that survive Hindi filtering
    if (upper.contains('TAX DEPARTMENT')) score += 2;
    if (upper.contains('ACCOUNT NUMBER')) score += 2;
    if (upper.contains('GOVT. OF INDIA') || upper.contains('GOVT OF INDIA'))
      score += 1;
    if (RegExp(r'[A-Z]{3}[CPFHATBLGJ][A-Z]\d{4}[A-Z]')
        .hasMatch(text.toUpperCase())) score += 5;
    if (DocumentNumberValidator.extractPAN(text) != null) score += 3;
    return score;
  }

  static int _scorePassport(String upper, String text) {
    int score = 0;
    if (upper.contains('PASSPORT')) score += 3;
    if (upper.contains('REPUBLIC OF INDIA')) score += 2;
    if (upper.contains('NATIONALITY')) score += 2;
    if (upper.contains('SURNAME')) score += 2;
    if (upper.contains('GIVEN NAME')) score += 2;
    if (upper.contains('PLACE OF BIRTH')) score += 2;
    if (upper.contains('DATE OF EXPIRY') || upper.contains('EXPIRY'))
      score += 1;
    if (upper.contains('PLACE OF ISSUE') || upper.contains('ISSUED AT'))
      score += 1;
    if (RegExp(r'\b[A-Z]\d{7}\b').hasMatch(text.toUpperCase())) score += 2;
    if (DocumentNumberValidator.extractPassport(text) != null) score += 2;
    // MRZ lines: P<IND<SURNAME<<GIVEN or digit line with passport number
    if (RegExp(r'P<[A-Z]{3}<').hasMatch(text.toUpperCase())) score += 5;
    if (RegExp(r'^[A-Z]\d{7}\d[A-Z]{3}\d{6}\d[MF<]\d{6}\d', multiLine: true)
        .hasMatch(text.toUpperCase())) score += 5;
    return score;
  }

  static int _scoreDL(String upper, String text) {
    int score = 0;
    if (upper.contains('DRIVING') ||
        upper.contains('LICENCE') ||
        upper.contains('LICENSE')) score += 3;
    if (upper.contains('TRANSPORT')) score += 2;
    if (upper.contains('NON-TRANSPORT') || upper.contains('NON TRANSPORT'))
      score += 2;
    if (upper.contains('VEHICLE CLASS') || upper.contains('COV CLASS'))
      score += 2;
    if (upper.contains('LMV') ||
        upper.contains('MCWG') ||
        upper.contains('HMV')) score += 2;
    if (upper.contains('BLOOD GROUP')) score += 1;
    if (upper.contains('RTO')) score += 2;
    if (RegExp(r'[A-Z]{2}[\-\s]?\d{2}[\-\s]?\d{4}[\-\s]?\d{7}')
        .hasMatch(text.toUpperCase())) score += 3;
    if (DocumentNumberValidator.extractDrivingLicense(text) != null) score += 2;
    return score;
  }

  static int _scoreVoterId(String upper, String text) {
    int score = 0;
    // Strong signals — unique to Voter ID
    if (upper.contains('ELECTION')) score += 10;
    if (upper.contains('ELECTORAL')) score += 10;
    if (upper.contains('VOTER')) score += 8;
    if (upper.contains('EPIC')) score += 8;
    if (upper.contains('ELECTOR')) score += 8;
    if (upper.contains('COMMISSION') && upper.contains('INDIA')) score += 5;
    if (upper.contains('PHOTO IDENTITY') || upper.contains('IDENTITY CARD'))
      score += 5;
    // EPIC number pattern (3 letters + 7 digits)
    if (RegExp(r'\b[A-Z]{3}\d{7}\b').hasMatch(text.toUpperCase())) score += 5;
    if (DocumentNumberValidator.extractVoterId(text) != null) score += 5;
    return score;
  }

  static int _scoreCheque(String upper, String text) {
    int score = 0;
    if (upper.contains('PAY') &&
        (upper.contains('BEARER') || upper.contains('ORDER'))) score += 3;
    if (upper.contains('ACCOUNT') && upper.contains('PAYEE')) score += 2;
    if (upper.contains('RUPEES') || upper.contains('₹')) score += 2;
    if (upper.contains('IFSC') ||
        RegExp(r'[A-Z]{4}0[A-Z0-9]{6}').hasMatch(text.toUpperCase()))
      score += 3;
    if (upper.contains('CHEQUE') || upper.contains('CHECK')) score += 3;
    if (upper.contains('MICR') || upper.contains('CTS')) score += 2;
    if (DocumentNumberValidator.extractIFSC(text) != null) score += 2;
    return score;
  }

  static int _scoreVehicleReport(String upper, String text) {
    int score = 0;
    // Strong vehicle document signals
    if (upper.contains('REGISTRATION CERTIFICATE') || upper.contains('RC BOOK'))
      score += 10;
    if (upper.contains('VAHAN') || upper.contains('PARIVAHAN')) score += 8;
    if (upper.contains('VEHICLE REGISTRATION')) score += 8;
    if (upper.contains('CHASSIS NO') || upper.contains('CHASSIS NUMBER'))
      score += 5;
    if (upper.contains('ENGINE NO') || upper.contains('ENGINE NUMBER'))
      score += 5;
    if (upper.contains('REGISTRATION NO') &&
        (upper.contains('VEHICLE') || upper.contains('OWNER'))) score += 5;
    // Vehicle-specific terms
    if (upper.contains('HYPOTHECATION') || upper.contains('HYPOTHECATED'))
      score += 4;
    if (upper.contains('FINANCIER') || upper.contains('FINANCER')) score += 4;
    if (upper.contains('RTO') || upper.contains('REGISTERING AUTHORITY'))
      score += 3;
    if (upper.contains('FITNESS VALID') || upper.contains('FITNESS UPTO'))
      score += 3;
    if (upper.contains('PUC VALID') || upper.contains('PUCC')) score += 3;
    if (upper.contains('VEHICLE CLASS') || upper.contains('CLASS OF VEHICLE'))
      score += 3;
    if (upper.contains('FUEL TYPE') || upper.contains('TYPE OF FUEL'))
      score += 2;
    if (upper.contains('SEATING CAPACITY')) score += 2;
    if (upper.contains('UNLADEN WEIGHT') || upper.contains('GROSS WEIGHT'))
      score += 2;
    if (upper.contains('CUBIC CAPACITY') || upper.contains('CC')) score += 1;
    // Loan/valuation document signals
    if (upper.contains('VEHICLE LOAN') || upper.contains('AUTO LOAN'))
      score += 5;
    if (upper.contains('VEHICLE VALUATION') ||
        upper.contains('VEHICLE INSPECTION')) score += 5;
    if (upper.contains('IDV') || upper.contains('INSURED DECLARED VALUE'))
      score += 3;
    if (upper.contains('MARKET VALUE') && upper.contains('VEHICLE')) score += 3;
    if (upper.contains('ODOMETER') || upper.contains('KM DRIVEN')) score += 3;
    // Registration number pattern (Indian format)
    if (RegExp(r'\b[A-Z]{2}[\s\-]?\d{1,2}[\s\-]?[A-Z]{1,3}[\s\-]?\d{1,4}\b')
        .hasMatch(text.toUpperCase())) score += 3;
    // Chassis number pattern (17 alphanumeric)
    if (RegExp(r'\b[A-Z0-9]{17}\b').hasMatch(text.toUpperCase())) score += 2;
    // Maker/Model keywords
    if (upper.contains('MARUTI') ||
        upper.contains('HYUNDAI') ||
        upper.contains('TATA') ||
        upper.contains('MAHINDRA') ||
        upper.contains('HONDA') ||
        upper.contains('TOYOTA') ||
        upper.contains('BAJAJ') ||
        upper.contains('HERO') ||
        upper.contains('TVS')) score += 2;
    return score;
  }

  static int _scoreSoa(String upper, String text) {
    int score = 0;
    if (upper.contains('STATEMENT OF ACCOUNT')) score += 10;
    if (upper.contains('ACCOUNT STATEMENT')) score += 8;
    if (upper.contains('TRANSACTION') && upper.contains('BALANCE')) score += 5;
    if (upper.contains('OPENING BALANCE') || upper.contains('CLOSING BALANCE'))
      score += 4;
    if ((upper.contains('DEBIT') || upper.contains('WITHDRAWAL')) &&
        (upper.contains('CREDIT') || upper.contains('DEPOSIT')) &&
        upper.contains('BALANCE')) score += 5;
    if (upper.contains('VALUE DATE') || upper.contains('NARRATION')) score += 3;
    if (upper.contains('IFSC') && upper.contains('ACCOUNT')) score += 2;
    return score;
  }

  static int _scoreLoanStatement(String upper, String text) {
    int score = 0;
    // Strong signals for Housing Finance / NBFC loan statements
    if (upper.contains('HOUSING FINANCE')) score += 10;
    if (upper.contains('HOME LOAN') || upper.contains('LOAN A/C')) score += 8;
    if (upper.contains('LOAN ACCOUNT')) score += 8;
    if (upper.contains('EMI') || upper.contains('INSTALMENT')) score += 5;
    if (upper.contains('DISBURSEMENT') || upper.contains('DISBURSED'))
      score += 5;
    if (upper.contains('SANCTIONED') || upper.contains('SANCTION DATE'))
      score += 5;
    if (upper.contains('PRINCIPAL PAID') || upper.contains('INTEREST PAID'))
      score += 5;
    if (upper.contains('RUNNING BALANCE')) score += 5;
    if (upper.contains('FUTURE PRINCIPAL') || upper.contains('FUTURE PRIN'))
      score += 5;
    if (upper.contains('TENURE') || upper.contains('REMAINING TENURE'))
      score += 4;
    if (upper.contains('ROI') || upper.contains('RATE OF INTEREST')) score += 4;
    if (upper.contains('OVERDUE') &&
        (upper.contains('PENAL') || upper.contains('ODC'))) score += 4;
    if (upper.contains('PRE-EMI') || upper.contains('PREEMI')) score += 4;
    if (upper.contains('BOUNCE') && upper.contains('CHARGE')) score += 3;
    if (upper.contains('ENACH') || upper.contains('NACH')) score += 3;
    if (upper.contains('COAPPLICANT') || upper.contains('CO-APPLICANT'))
      score += 3;
    if (upper.contains('PROPERTY ADDRESS')) score += 3;
    if (upper.contains('NPA CATEGORY')) score += 3;
    // Company names
    if (upper.contains('APTUS') ||
        upper.contains('HDFC') ||
        upper.contains('LIC HOUSING') ||
        upper.contains('PNB HOUSING') ||
        upper.contains('BAJAJ FINANCE') ||
        upper.contains('TATA CAPITAL') ||
        upper.contains('ICICI HOME')) score += 5;
    // Loan account number pattern (alphanumeric with prefix)
    if (RegExp(r'\b[A-Z]{2,6}\d{6,12}\b').hasMatch(text.toUpperCase()))
      score += 2;
    return score;
  }

  /// Returns a human-readable label for the document type.
  static String label(DetectedDocType type) {
    switch (type) {
      case DetectedDocType.aadhaar:
        return 'Aadhaar Card';
      case DetectedDocType.pan:
        return 'PAN Card';
      case DetectedDocType.passport:
        return 'Passport';
      case DetectedDocType.drivingLicense:
        return 'Driving License';
      case DetectedDocType.voterId:
        return 'Voter ID';
      case DetectedDocType.cheque:
        return 'Cheque';
      case DetectedDocType.vehicleReport:
        return 'Vehicle Report';
      case DetectedDocType.statementOfAccount:
        return 'Statement of Account';
      case DetectedDocType.loanStatement:
        return 'Loan Account Statement';
      case DetectedDocType.unknown:
        return 'Unknown';
    }
  }

  /// Returns an icon for the document type.
  static IconData icon(DetectedDocType type) {
    switch (type) {
      case DetectedDocType.aadhaar:
        return Icons.credit_card;
      case DetectedDocType.pan:
        return Icons.badge;
      case DetectedDocType.passport:
        return Icons.flight;
      case DetectedDocType.drivingLicense:
        return Icons.directions_car;
      case DetectedDocType.voterId:
        return Icons.how_to_vote;
      case DetectedDocType.cheque:
        return Icons.account_balance;
      case DetectedDocType.vehicleReport:
        return Icons.directions_car_filled;
      case DetectedDocType.statementOfAccount:
        return Icons.receipt_long;
      case DetectedDocType.loanStatement:
        return Icons.home_work;
      case DetectedDocType.unknown:
        return Icons.help_outline;
    }
  }
}
