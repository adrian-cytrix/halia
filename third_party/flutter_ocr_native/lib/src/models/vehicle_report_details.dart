/// Vehicle report details parser.
/// Handles various formats: RC, loan documents, inspection reports, valuation reports.
class VehicleReportDetails {
  final String? registrationNumber;
  final String? chassisNumber;
  final String? engineNumber;
  final String? ownerName;
  final String? fatherName;
  final String? address;
  final String? vehicleClass;
  final String? vehicleType;
  final String? maker;
  final String? model;
  final String? fuelType;
  final String? color;
  final String? manufacturingYear;
  final String? registrationDate;
  final String? registrationValidUpto;
  final String? fitnessValidUpto;
  final String? insuranceValidUpto;
  final String? insuranceCompany;
  final String? policyNumber;
  final String? pucValidUpto;
  final String? hypothecation;
  final String? financier;
  final String? loanAccountNumber;
  final String? loanAmount;
  final String? emiAmount;
  final String? loanStartDate;
  final String? loanEndDate;
  final String? rtoCode;
  final String? rtoName;
  final String? seatingCapacity;
  final String? unladenWeight;
  final String? grossWeight;
  final String? wheelbase;
  final String? cubicCapacity;
  final String? nocIssued;
  final String? blacklistStatus;
  final String? challanPending;
  final String? odometerReading;
  final String? inspectionDate;
  final String? inspectorName;
  final String? vehicleCondition;
  final String? marketValue;
  final String? idv;
  final Map<String, String> extraFields;

  const VehicleReportDetails({
    this.registrationNumber,
    this.chassisNumber,
    this.engineNumber,
    this.ownerName,
    this.fatherName,
    this.address,
    this.vehicleClass,
    this.vehicleType,
    this.maker,
    this.model,
    this.fuelType,
    this.color,
    this.manufacturingYear,
    this.registrationDate,
    this.registrationValidUpto,
    this.fitnessValidUpto,
    this.insuranceValidUpto,
    this.insuranceCompany,
    this.policyNumber,
    this.pucValidUpto,
    this.hypothecation,
    this.financier,
    this.loanAccountNumber,
    this.loanAmount,
    this.emiAmount,
    this.loanStartDate,
    this.loanEndDate,
    this.rtoCode,
    this.rtoName,
    this.seatingCapacity,
    this.unladenWeight,
    this.grossWeight,
    this.wheelbase,
    this.cubicCapacity,
    this.nocIssued,
    this.blacklistStatus,
    this.challanPending,
    this.odometerReading,
    this.inspectionDate,
    this.inspectorName,
    this.vehicleCondition,
    this.marketValue,
    this.idv,
    this.extraFields = const {},
  });

  /// Parses vehicle report from OCR text.
  /// Handles multiple formats: RC, Vahan, loan docs, inspection reports.
  factory VehicleReportDetails.fromText(String text) {
    final upper = text.toUpperCase();
    final pairs = _parseLabelValuePairs(text);

    // Registration Number patterns
    String? regNo = _extractRegNumber(text);

    // Chassis Number (17 chars alphanumeric, last 6 often digits)
    String? chassis = _resolve(pairs, _chassisLabels);
    chassis ??= _extractPattern(upper, RegExp(r'\b[A-Z0-9]{17}\b'));
    // Sometimes chassis is split or partial
    chassis ??= _extractPattern(upper,
        RegExp(r'CHASSIS[:\s\-]*([A-Z0-9]{10,17})', caseSensitive: false));

    // Engine Number (varies by manufacturer, typically 6-20 alphanumeric)
    String? engine = _resolve(pairs, _engineLabels);
    engine ??= _extractPattern(
        upper, RegExp(r'ENGINE[:\s\-]*([A-Z0-9]{6,20})', caseSensitive: false));

    // Owner details
    String? owner = _resolve(pairs, _ownerLabels);
    String? father = _resolve(pairs, _fatherLabels);
    String? address = _resolve(pairs, _addressLabels);

    // Vehicle details
    String? vehicleClass = _resolve(pairs, _vehicleClassLabels);
    String? vehicleType = _resolve(pairs, _vehicleTypeLabels);
    String? maker = _resolve(pairs, _makerLabels);
    String? model = _resolve(pairs, _modelLabels);
    String? fuelType = _resolve(pairs, _fuelLabels);
    String? color = _resolve(pairs, _colorLabels);
    String? mfgYear = _resolve(pairs, _mfgYearLabels);

    // Registration dates
    String? regDate = _resolve(pairs, _regDateLabels);
    String? regValidUpto = _resolve(pairs, _regValidLabels);
    String? fitnessValid = _resolve(pairs, _fitnessLabels);

    // Insurance
    String? insValid = _resolve(pairs, _insValidLabels);
    String? insCompany = _resolve(pairs, _insCompanyLabels);
    String? policyNo = _resolve(pairs, _policyLabels);
    String? pucValid = _resolve(pairs, _pucLabels);

    // Hypothecation / Finance
    String? hypothecation = _resolve(pairs, _hypothecationLabels);
    String? financier = _resolve(pairs, _financierLabels);
    String? loanAccNo = _resolve(pairs, _loanAccLabels);
    String? loanAmt = _resolve(pairs, _loanAmtLabels);
    String? emiAmt = _resolve(pairs, _emiLabels);
    String? loanStart = _resolve(pairs, _loanStartLabels);
    String? loanEnd = _resolve(pairs, _loanEndLabels);

    // RTO
    String? rtoCode = _resolve(pairs, _rtoCodeLabels);
    String? rtoName = _resolve(pairs, _rtoNameLabels);

    // Specifications
    String? seating = _resolve(pairs, _seatingLabels);
    String? unladen = _resolve(pairs, _unladenLabels);
    String? gross = _resolve(pairs, _grossLabels);
    String? wheelbase = _resolve(pairs, _wheelbaseLabels);
    String? cc = _resolve(pairs, _ccLabels);

    // Status
    String? noc = _resolve(pairs, _nocLabels);
    String? blacklist = _resolve(pairs, _blacklistLabels);
    String? challan = _resolve(pairs, _challanLabels);

    // Inspection / Valuation
    String? odometer = _resolve(pairs, _odometerLabels);
    String? inspDate = _resolve(pairs, _inspDateLabels);
    String? inspector = _resolve(pairs, _inspectorLabels);
    String? condition = _resolve(pairs, _conditionLabels);
    String? marketVal = _resolve(pairs, _marketValLabels);
    String? idv = _resolve(pairs, _idvLabels);

    // Collect extra fields not mapped to core
    final extra = <String, String>{};
    for (final entry in pairs.entries) {
      if (!_allCoreLabels.contains(entry.key)) {
        final displayKey = _capitalize(entry.key);
        extra.putIfAbsent(displayKey, () => entry.value);
      }
    }

    return VehicleReportDetails(
      registrationNumber: regNo,
      chassisNumber: chassis,
      engineNumber: engine,
      ownerName: owner,
      fatherName: father,
      address: address,
      vehicleClass: vehicleClass,
      vehicleType: vehicleType,
      maker: maker,
      model: model,
      fuelType: fuelType,
      color: color,
      manufacturingYear: mfgYear,
      registrationDate: regDate,
      registrationValidUpto: regValidUpto,
      fitnessValidUpto: fitnessValid,
      insuranceValidUpto: insValid,
      insuranceCompany: insCompany,
      policyNumber: policyNo,
      pucValidUpto: pucValid,
      hypothecation: hypothecation,
      financier: financier,
      loanAccountNumber: loanAccNo,
      loanAmount: loanAmt,
      emiAmount: emiAmt,
      loanStartDate: loanStart,
      loanEndDate: loanEnd,
      rtoCode: rtoCode,
      rtoName: rtoName,
      seatingCapacity: seating,
      unladenWeight: unladen,
      grossWeight: gross,
      wheelbase: wheelbase,
      cubicCapacity: cc,
      nocIssued: noc,
      blacklistStatus: blacklist,
      challanPending: challan,
      odometerReading: odometer,
      inspectionDate: inspDate,
      inspectorName: inspector,
      vehicleCondition: condition,
      marketValue: marketVal,
      idv: idv,
      extraFields: extra,
    );
  }

  // ── Label sets ──────────────────────────────────────────────────────────

  static const _chassisLabels = [
    'chassis no',
    'chassis no.',
    'chassis number',
    'chasis no',
    'chasis number',
    'vin',
    'vin no'
  ];
  static const _engineLabels = [
    'engine no',
    'engine no.',
    'engine number',
    'eng no',
    'eng. no'
  ];
  static const _ownerLabels = [
    'owner name',
    'owner',
    'registered owner',
    'name of owner',
    'customer name',
    'applicant name',
    'borrower name',
    'name'
  ];
  static const _fatherLabels = [
    "father's name",
    'father name',
    'father',
    "s/o",
    "d/o",
    "w/o",
    'guardian'
  ];
  static const _addressLabels = [
    'address',
    'permanent address',
    'present address',
    'registered address',
    'communication address'
  ];
  static const _vehicleClassLabels = [
    'vehicle class',
    'class of vehicle',
    'vehicle category',
    'category'
  ];
  static const _vehicleTypeLabels = [
    'vehicle type',
    'type of vehicle',
    'body type',
    'type'
  ];
  static const _makerLabels = [
    'maker',
    'manufacturer',
    'make',
    'vehicle make',
    'oem'
  ];
  static const _modelLabels = [
    'model',
    'vehicle model',
    'model name',
    'variant'
  ];
  static const _fuelLabels = ['fuel type', 'fuel', 'fuel used', 'type of fuel'];
  static const _colorLabels = [
    'color',
    'colour',
    'vehicle color',
    'body color'
  ];
  static const _mfgYearLabels = [
    'manufacturing year',
    'mfg year',
    'year of manufacture',
    'year of mfg',
    'mfg. year',
    'manufacturing date',
    'dom'
  ];
  static const _regDateLabels = [
    'registration date',
    'date of registration',
    'reg date',
    'reg. date',
    'dor'
  ];
  static const _regValidLabels = [
    'registration valid upto',
    'reg valid upto',
    'registration validity',
    'reg validity',
    'valid upto',
    'validity'
  ];
  static const _fitnessLabels = [
    'fitness valid upto',
    'fitness validity',
    'fitness upto',
    'fc valid upto',
    'fc validity'
  ];
  static const _insValidLabels = [
    'insurance valid upto',
    'insurance validity',
    'ins valid upto',
    'insurance upto',
    'policy valid upto'
  ];
  static const _insCompanyLabels = [
    'insurance company',
    'insurer',
    'insurance provider',
    'ins company'
  ];
  static const _policyLabels = [
    'policy no',
    'policy no.',
    'policy number',
    'insurance policy'
  ];
  static const _pucLabels = [
    'puc valid upto',
    'pucc valid upto',
    'pollution valid upto',
    'puc validity'
  ];
  static const _hypothecationLabels = [
    'hypothecation',
    'hp',
    'hypothecated',
    'hypothecation status',
    'financed'
  ];
  static const _financierLabels = [
    'financier',
    'financer',
    'finance company',
    'bank name',
    'nbfc',
    'hp with',
    'hypothecated to',
    'lender'
  ];
  static const _loanAccLabels = [
    'loan account no',
    'loan account number',
    'loan a/c',
    'loan a/c no',
    'account no',
    'account number',
    'agreement no'
  ];
  static const _loanAmtLabels = [
    'loan amount',
    'sanctioned amount',
    'principal amount',
    'finance amount',
    'disbursed amount'
  ];
  static const _emiLabels = ['emi', 'emi amount', 'monthly emi', 'installment'];
  static const _loanStartLabels = [
    'loan start date',
    'disbursement date',
    'sanction date',
    'agreement date',
    'loan date'
  ];
  static const _loanEndLabels = [
    'loan end date',
    'maturity date',
    'loan closure date',
    'tenure end'
  ];
  static const _rtoCodeLabels = [
    'rto code',
    'rto',
    'registering authority code'
  ];
  static const _rtoNameLabels = [
    'rto name',
    'registering authority',
    'rto office'
  ];
  static const _seatingLabels = [
    'seating capacity',
    'seats',
    'no of seats',
    'passenger capacity'
  ];
  static const _unladenLabels = [
    'unladen weight',
    'kerb weight',
    'empty weight',
    'ulw'
  ];
  static const _grossLabels = [
    'gross weight',
    'gvw',
    'gross vehicle weight',
    'laden weight'
  ];
  static const _wheelbaseLabels = ['wheelbase', 'wheel base'];
  static const _ccLabels = [
    'cubic capacity',
    'cc',
    'engine capacity',
    'displacement'
  ];
  static const _nocLabels = ['noc issued', 'noc status', 'noc'];
  static const _blacklistLabels = [
    'blacklist status',
    'blacklisted',
    'blacklist'
  ];
  static const _challanLabels = [
    'challan pending',
    'pending challan',
    'challan status',
    'challan'
  ];
  static const _odometerLabels = [
    'odometer',
    'odometer reading',
    'km reading',
    'mileage',
    'km driven',
    'kms'
  ];
  static const _inspDateLabels = [
    'inspection date',
    'date of inspection',
    'survey date',
    'valuation date'
  ];
  static const _inspectorLabels = [
    'inspector name',
    'surveyor',
    'valuator',
    'inspected by'
  ];
  static const _conditionLabels = [
    'vehicle condition',
    'condition',
    'overall condition',
    'physical condition'
  ];
  static const _marketValLabels = [
    'market value',
    'current value',
    'valuation',
    'estimated value',
    'fair market value'
  ];
  static const _idvLabels = ['idv', 'insured declared value', 'declared value'];

  static final _allCoreLabels = <String>{
    ..._chassisLabels, ..._engineLabels, ..._ownerLabels, ..._fatherLabels,
    ..._addressLabels,
    ..._vehicleClassLabels, ..._vehicleTypeLabels, ..._makerLabels,
    ..._modelLabels, ..._fuelLabels,
    ..._colorLabels, ..._mfgYearLabels, ..._regDateLabels, ..._regValidLabels,
    ..._fitnessLabels,
    ..._insValidLabels, ..._insCompanyLabels, ..._policyLabels, ..._pucLabels,
    ..._hypothecationLabels,
    ..._financierLabels, ..._loanAccLabels, ..._loanAmtLabels, ..._emiLabels,
    ..._loanStartLabels,
    ..._loanEndLabels, ..._rtoCodeLabels, ..._rtoNameLabels, ..._seatingLabels,
    ..._unladenLabels,
    ..._grossLabels, ..._wheelbaseLabels, ..._ccLabels, ..._nocLabels,
    ..._blacklistLabels,
    ..._challanLabels, ..._odometerLabels, ..._inspDateLabels,
    ..._inspectorLabels, ..._conditionLabels,
    ..._marketValLabels, ..._idvLabels,
    // Also include registration number labels
    'registration no', 'registration no.', 'registration number', 'reg no',
    'reg. no', 'vehicle no',
    'vehicle no.', 'vehicle number', 'rc number', 'rc no',
  };

  // ── Helpers ─────────────────────────────────────────────────────────────

  /// Parses label:value, label-value, label=value pairs from text.
  static Map<String, String> _parseLabelValuePairs(String text) {
    final result = <String, String>{};
    final sep = RegExp(r'^([^:\-=\n]{2,50}?)\s*[:\-=]\s*(.+)$');
    for (final line in text.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      final m = sep.firstMatch(trimmed);
      if (m != null) {
        final label = m.group(1)!.trim().toLowerCase();
        final value = m.group(2)!.trim();
        if (label.isNotEmpty && value.isNotEmpty) result[label] = value;
      }
    }
    return result;
  }

  /// Resolves value from pairs using multiple label synonyms.
  static String? _resolve(Map<String, String> pairs, List<String> labels) {
    for (final l in labels) {
      final v = pairs[l];
      if (v != null && v.isNotEmpty) return v;
    }
    return null;
  }

  /// Extracts first match of pattern from text.
  static String? _extractPattern(String text, RegExp pattern) {
    final m = pattern.firstMatch(text);
    if (m != null) {
      return m.groupCount > 0 ? m.group(1) : m.group(0);
    }
    return null;
  }

  /// Extracts Indian vehicle registration number.
  /// Formats: MH12AB1234, MH 12 AB 1234, MH-12-AB-1234, etc.
  static String? _extractRegNumber(String text) {
    // Standard format: SS NN AA NNNN (state, district, series, number)
    final patterns = [
      // MH12AB1234 or MH 12 AB 1234 or MH-12-AB-1234
      RegExp(
          r'\b([A-Z]{2})[\s\-]?(\d{1,2})[\s\-]?([A-Z]{1,3})[\s\-]?(\d{1,4})\b'),
      // BH series (Bharat series): 22BH1234AA
      RegExp(r'\b(\d{2})[\s\-]?(BH)[\s\-]?(\d{4})[\s\-]?([A-Z]{2})\b'),
      // Old format: DL 1C 1234
      RegExp(
          r'\b([A-Z]{2})[\s\-]?(\d{1,2})[\s\-]?([A-Z0-9]{1,2})[\s\-]?(\d{1,4})\b'),
    ];

    final upper = text.toUpperCase();
    for (final p in patterns) {
      final m = p.firstMatch(upper);
      if (m != null) {
        // Validate state code
        final state = m.group(1) ?? m.group(2);
        if (state != null && _validStateCodes.contains(state)) {
          return m.group(0)?.replaceAll(RegExp(r'[\s\-]+'), ' ').trim();
        }
        // BH series
        if (m.group(2) == 'BH') {
          return m.group(0)?.replaceAll(RegExp(r'[\s\-]+'), ' ').trim();
        }
      }
    }

    // Fallback: look for labeled value
    final pairs = _parseLabelValuePairs(text);
    return _resolve(pairs, [
      'registration no',
      'registration no.',
      'registration number',
      'reg no',
      'reg. no',
      'vehicle no',
      'vehicle no.',
      'vehicle number',
      'rc number',
      'rc no'
    ]);
  }

  static String _capitalize(String s) => s
      .split(' ')
      .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ');

  /// Valid Indian state/UT codes for vehicle registration.
  static const _validStateCodes = {
    'AN', 'AP', 'AR', 'AS', 'BR', 'CG', 'CH', 'DD', 'DL', 'GA', 'GJ', 'HP',
    'HR', 'JH', 'JK',
    'KA', 'KL', 'LA', 'LD', 'MH', 'ML', 'MN', 'MP', 'MZ', 'NL', 'OD', 'OR',
    'PB', 'PY', 'RJ',
    'SK', 'TN', 'TR', 'TS', 'UK', 'UP', 'WB', 'BH', // BH = Bharat series
  };

  /// Whether any meaningful data was extracted.
  bool get hasData =>
      registrationNumber != null ||
      chassisNumber != null ||
      engineNumber != null ||
      ownerName != null ||
      extraFields.isNotEmpty;

  /// Returns all non-null fields as a display map.
  Map<String, String> toDisplayMap() {
    final map = <String, String>{};
    if (registrationNumber != null)
      map['Registration No.'] = registrationNumber!;
    if (chassisNumber != null) map['Chassis No.'] = chassisNumber!;
    if (engineNumber != null) map['Engine No.'] = engineNumber!;
    if (ownerName != null) map['Owner Name'] = ownerName!;
    if (fatherName != null) map["Father's Name"] = fatherName!;
    if (address != null) map['Address'] = address!;
    if (vehicleClass != null) map['Vehicle Class'] = vehicleClass!;
    if (vehicleType != null) map['Vehicle Type'] = vehicleType!;
    if (maker != null) map['Maker'] = maker!;
    if (model != null) map['Model'] = model!;
    if (fuelType != null) map['Fuel Type'] = fuelType!;
    if (color != null) map['Color'] = color!;
    if (manufacturingYear != null) map['Mfg. Year'] = manufacturingYear!;
    if (registrationDate != null) map['Registration Date'] = registrationDate!;
    if (registrationValidUpto != null)
      map['Reg. Valid Upto'] = registrationValidUpto!;
    if (fitnessValidUpto != null) map['Fitness Valid Upto'] = fitnessValidUpto!;
    if (insuranceValidUpto != null)
      map['Insurance Valid Upto'] = insuranceValidUpto!;
    if (insuranceCompany != null) map['Insurance Company'] = insuranceCompany!;
    if (policyNumber != null) map['Policy No.'] = policyNumber!;
    if (pucValidUpto != null) map['PUC Valid Upto'] = pucValidUpto!;
    if (hypothecation != null) map['Hypothecation'] = hypothecation!;
    if (financier != null) map['Financier'] = financier!;
    if (loanAccountNumber != null) map['Loan A/C No.'] = loanAccountNumber!;
    if (loanAmount != null) map['Loan Amount'] = loanAmount!;
    if (emiAmount != null) map['EMI Amount'] = emiAmount!;
    if (loanStartDate != null) map['Loan Start Date'] = loanStartDate!;
    if (loanEndDate != null) map['Loan End Date'] = loanEndDate!;
    if (rtoCode != null) map['RTO Code'] = rtoCode!;
    if (rtoName != null) map['RTO Name'] = rtoName!;
    if (seatingCapacity != null) map['Seating Capacity'] = seatingCapacity!;
    if (unladenWeight != null) map['Unladen Weight'] = unladenWeight!;
    if (grossWeight != null) map['Gross Weight'] = grossWeight!;
    if (wheelbase != null) map['Wheelbase'] = wheelbase!;
    if (cubicCapacity != null) map['Cubic Capacity'] = cubicCapacity!;
    if (nocIssued != null) map['NOC Issued'] = nocIssued!;
    if (blacklistStatus != null) map['Blacklist Status'] = blacklistStatus!;
    if (challanPending != null) map['Challan Pending'] = challanPending!;
    if (odometerReading != null) map['Odometer Reading'] = odometerReading!;
    if (inspectionDate != null) map['Inspection Date'] = inspectionDate!;
    if (inspectorName != null) map['Inspector Name'] = inspectorName!;
    if (vehicleCondition != null) map['Vehicle Condition'] = vehicleCondition!;
    if (marketValue != null) map['Market Value'] = marketValue!;
    if (idv != null) map['IDV'] = idv!;
    map.addAll(extraFields);
    return map;
  }
}
