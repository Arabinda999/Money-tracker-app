import 'dart:math' as math;

import '../../core/calc/loan.dart';
import '../../domain/models/enums.dart';
import '../../domain/models/loan_math.dart';
import 'doc_models.dart';
import 'doc_text.dart';

/// Rule-based extractor for Indian loan and asset documents.
///
/// It never saves anything. The output is a [ExtractionResult] containing a
/// draft plus per-field confidence and the exact source line, which the
/// review screen shows before the user confirms.
class DocumentExtractor {
  const DocumentExtractor();

  static const _lenders = <String, String>{
    'hdfc': 'HDFC',
    'icici': 'ICICI',
    'state bank of india': 'State Bank of India',
    'sbi': 'State Bank of India',
    'axis': 'Axis Bank',
    'kotak': 'Kotak Mahindra',
    'bajaj finserv': 'Bajaj Finserv',
    'bajaj finance': 'Bajaj Finance',
    'tata capital': 'Tata Capital',
    'lic housing': 'LIC Housing Finance',
    'punjab national': 'Punjab National Bank',
    'pnb': 'Punjab National Bank',
    'bank of baroda': 'Bank of Baroda',
    'idfc first': 'IDFC FIRST Bank',
    'idfc': 'IDFC FIRST Bank',
    'indusind': 'IndusInd Bank',
    'yes bank': 'YES Bank',
    'canara': 'Canara Bank',
    'union bank': 'Union Bank of India',
    'aditya birla': 'Aditya Birla Capital',
    'hero fincorp': 'Hero FinCorp',
    'muthoot': 'Muthoot Finance',
    'manappuram': 'Manappuram Finance',
    'shriram': 'Shriram Finance',
    'mahindra finance': 'Mahindra Finance',
    'piramal': 'Piramal Finance',
    'fullerton': 'Fullerton India',
    'home credit': 'Home Credit',
    'chola': 'Cholamandalam Finance',
    'federal bank': 'Federal Bank',
    'rbl': 'RBL Bank',
    'bandhan': 'Bandhan Bank',
    'hsbc': 'HSBC',
    'standard chartered': 'Standard Chartered',
    'dbs': 'DBS Bank',
  };

  ExtractionResult extract(String raw, {DocKind? kindHint}) {
    final normalized = normalizeDocumentText(raw);
    final redacted = redactSensitiveText(normalized);
    final text = redacted.text;
    final kind = kindHint ?? _detectKind(text);
    final warnings = <String>[];
    final odia = looksLikeOdia(raw);

    final result = kind.target == DocTarget.loan
        ? _extractLoan(text, kind, warnings)
        : _extractAsset(text, kind, warnings);

    return ExtractionResult(
      kind: kind,
      rawText: text,
      fields: result.fields,
      loan: result.loan,
      asset: result.asset,
      warnings: result.warnings,
      redactions: [
        for (final r in redacted.redactions)
          r.last4.isEmpty ? r.kind : '${r.kind} ending ${r.last4}',
      ],
      scriptUnsupported: odia,
    );
  }

  // -------------------------------------------------------------------------
  // kind detection
  // -------------------------------------------------------------------------

  DocKind _detectKind(String text) {
    final lower = text.toLowerCase();
    int score(List<String> words) =>
        words.where((w) => lower.contains(w)).length;

    final scores = <DocKind, int>{
      DocKind.sovereignGoldBond: score([
        'sovereign gold bond',
        'sgb',
        'gold bond',
        'tranche',
        'issue price',
      ]),
      DocKind.goldBill: score([
        'gold',
        'purity',
        '916',
        '22k',
        '22 k',
        '24k',
        'making charge',
        'hallmark',
        'gross weight',
        'net weight',
      ]),
      DocKind.fixedDeposit: score([
        'fixed deposit',
        'term deposit',
        'fd receipt',
        'deposit receipt',
        'maturity amount',
      ]),
      DocKind.recurringDeposit: score([
        'recurring deposit',
        'rd account',
        'monthly deposit',
        'rd passbook',
      ]),
      DocKind.ppf: score(['public provident fund', 'ppf', 'provident fund']),
      DocKind.mutualFund: score([
        'mutual fund',
        'folio',
        'nav',
        'net asset value',
        'units allotted',
        'sip',
      ]),
      DocKind.equity: score([
        'demat',
        'isin',
        'shares',
        'equity',
        'stock',
        'trading account',
      ]),
      DocKind.insurance: score([
        'insurance',
        'policy',
        'sum assured',
        'premium',
        'insured',
        'cover',
      ]),
      DocKind.cardStatement: score([
        'credit card',
        'card statement',
        'minimum due',
        'payment due date',
        'available credit',
      ]),
      DocKind.loanSanction: score([
        'sanction letter',
        'loan sanction',
        'sanctioned amount',
        'loan amount',
        'emi',
        'rate of interest',
        'tenure',
        'disbursement',
      ]),
      DocKind.loanStatement: score([
        'statement of account',
        'loan account',
        'outstanding balance',
        'principal outstanding',
        'emi due',
      ]),
    };

    var best = DocKind.unknown;
    var bestScore = 0;
    for (final entry in scores.entries) {
      if (entry.value > bestScore) {
        best = entry.key;
        bestScore = entry.value;
      }
    }
    // A gold bill almost always mentions the word "gold", but so does an SGB
    // certificate; the SGB score wins because it has more specific words.
    if (best == DocKind.goldBill && scores[DocKind.sovereignGoldBond]! > 0) {
      best = DocKind.sovereignGoldBond;
    }
    return bestScore == 0 ? DocKind.unknown : best;
  }

  // -------------------------------------------------------------------------
  // loan
  // -------------------------------------------------------------------------

  _DraftResult _extractLoan(String text, DocKind kind, List<String> warnings) {
    final lines = text.split('\n');
    final fields = <String, ExtractedValue>{};

    String? read(String key, List<String> labels, {double base = 0.82}) {
      final hit = _findLabel(lines, labels);
      if (hit == null) return null;
      fields[key] = ExtractedValue(
        display: hit.value,
        confidence: hit.exact ? base : base - 0.12,
        snippet: hit.snippet,
      );
      return hit.value;
    }

    final lender = _detectLender(text);
    if (lender != null) {
      fields[DocFields.lender] = lender;
    } else {
      warnings.add('Lender name was not recognised — please type it.');
    }
    final lenderName = lender?.display;

    final principal = _money(
      read(DocFields.principal, [
        'loan amount',
        'sanctioned amount',
        'sanction amount',
        'disbursed amount',
        'principal amount',
        'amount sanctioned',
        'facility amount',
      ]),
    );
    final outstanding = _money(
      read(DocFields.outstanding, [
        'outstanding balance',
        'principal outstanding',
        'outstanding principal',
        'balance outstanding',
        'closing balance',
      ]),
    );
    final emi = _money(
      read(DocFields.emi, [
        'emi amount',
        'emi',
        'monthly instalment',
        'monthly installment',
        'instalment amount',
      ]),
    );
    final rateText = read(DocFields.annualRate, [
      'rate of interest',
      'interest rate',
      'annual interest rate',
      'applicable interest rate',
      'roi',
      'interest',
    ]);
    final tenureText = read(DocFields.tenure, [
      'loan tenure',
      'repayment period',
      'tenure',
      'loan period',
      'period',
    ]);
    final startText = read(DocFields.startDate, [
      'sanction date',
      'date of sanction',
      'disbursement date',
      'first disbursement date',
      'loan start date',
      'start date',
    ]);
    final dueText = read(DocFields.dueDay, [
      'emi due date',
      'due date',
      'repayment date',
      'emi date',
      'due day',
    ], base: 0.7);
    final processing = _money(
      read(DocFields.processingFee, [
        'processing fee',
        'processing charges',
        'upfront fee',
        'documentation charges',
        'administrative charges',
      ]),
    );
    final gst = _money(
      read(DocFields.gst, ['gst on charges', 'gst amount', 'gst']),
    );
    final insurance = _money(
      read(DocFields.insurance, [
        'insurance premium',
        'insurance charges',
        'credit shield premium',
        'credit shield',
      ]),
    );
    final foreclosureText = read(DocFields.foreclosure, [
      'foreclosure charges',
      'foreclosure charge',
      'prepayment penalty',
      'prepayment charges',
    ], base: 0.72);
    final minPrepay = _money(
      read(DocFields.minPrepay, [
        'minimum prepayment',
        'minimum part payment',
        'part payment minimum',
      ], base: 0.7),
    );
    final repaymentMode = _repaymentMode(text);
    final borrower = _detectBorrower(lines);
    final accountLast4 = _detectAccountLast4(text);

    var rate = rateText == null ? null : parsePercent(rateText);
    var tenure = tenureText == null ? null : parseTenureMonths(tenureText);

    // Cross-check: use dates and tenure to fill a missing tenure.
    final startDate = startText == null ? null : firstDateIn(startText);
    final maturity = _findDateAfter(lines, [
      'maturity date',
      'loan maturity',
      'final instalment date',
      'last emi date',
    ]);
    if (tenure == null && startDate != null && maturity != null) {
      final months =
          (maturity.year - startDate.year) * 12 +
          maturity.month -
          startDate.month;
      if (months >= 1 && months <= 600) {
        tenure = months;
        fields[DocFields.tenure] = ExtractedValue(
          display: '$months months',
          confidence: 0.55,
          derived: true,
        );
        warnings.add('Tenure was derived from the start and maturity dates.');
      }
    }

    final rateKind =
        text.toLowerCase().contains('flat rate') ||
            text.toLowerCase().contains('flat interest')
        ? RateKind.flat
        : RateKind.reducing;

    // Recompute the EMI and derive the rate when it is missing.
    if (rate == null &&
        principal != null &&
        (tenure ?? 0) > 0 &&
        (emi ?? 0) > 0) {
      final derived = LoanCalc.annualRateFromEmi(
        principalMinor: principal,
        emiMinor: emi!,
        months: tenure!,
      );
      if (derived > 0.2 && derived < 60) {
        rate = roundRate(derived);
        fields[DocFields.annualRate] = ExtractedValue(
          display: '${rate.toStringAsFixed(2)}%',
          confidence: 0.5,
          derived: true,
        );
        warnings.add(
          'Rate was not printed; ${rate.toStringAsFixed(2)}% p.a. was derived '
          'from the EMI, amount and tenure.',
        );
      }
    }

    if (rate != null && (rate < 0 || rate > 60)) {
      warnings.add(
        'The printed interest rate looked implausible and was ignored.',
      );
      rate = null;
      fields.remove(DocFields.annualRate);
    }

    if (principal != null &&
        rate != null &&
        (tenure ?? 0) > 0 &&
        (emi ?? 0) > 0) {
      final expected = LoanMath.emiMinor(
        principalMinor: principal,
        annualRatePct: rate,
        kind: rateKind,
        tenureMonths: tenure!,
      );
      final diff = (expected - emi!).abs();
      if (diff > 200) {
        warnings.add(
          'The document says the EMI is ₹${formatRupees(emi)} but the standard '
          'EMI for these terms is ₹${formatRupees(expected)}. Check the rate or '
          'tenure before saving.',
        );
        final emiField = fields[DocFields.emi];
        if (emiField != null) {
          fields[DocFields.emi] = ExtractedValue(
            display: emiField.display,
            confidence: math.min(emiField.confidence, 0.55),
            snippet: emiField.snippet,
          );
        }
      } else {
        final emiField = fields[DocFields.emi];
        if (emiField != null) {
          fields[DocFields.emi] = ExtractedValue(
            display: emiField.display,
            confidence: math.max(emiField.confidence, 0.94),
            snippet: emiField.snippet,
          );
        }
        final rateField = fields[DocFields.annualRate];
        if (rateField != null) {
          fields[DocFields.annualRate] = ExtractedValue(
            display: rateField.display,
            confidence: math.max(rateField.confidence, 0.9),
            snippet: rateField.snippet,
          );
        }
      }
    }

    if (principal != null && principal < 100000) {
      warnings.add('The loan amount looks very small — check the digits.');
    }
    if (principal != null && outstanding != null && outstanding > principal) {
      warnings.add(
        'Outstanding is higher than the sanctioned amount. Check both figures.',
      );
    }

    final loanType = _detectLoanType(text);
    final dueDay = dueText == null ? null : parseDueDay(dueText);
    final foreclosurePct = foreclosureText == null
        ? null
        : parsePercent(foreclosureText);

    final notes = <String>[
      if (accountLast4 != null) 'Loan account ending $accountLast4',
      if (repaymentMode != null) 'Repayment: $repaymentMode',
      if (outstanding != null)
        'Outstanding as on scan: ₹${formatRupees(outstanding)}',
      if (insurance != null) 'Insurance: ₹${formatRupees(insurance)}',
      if (borrower != null) 'Borrower: $borrower',
    ].join('\n');

    return _DraftResult(
      loan: LoanDraft(
        lender: lenderName,
        type: loanType,
        accountLast4: accountLast4,
        principalMinor: principal,
        outstandingMinor: outstanding,
        annualRatePct: rate,
        rateKind: rateKind,
        tenureMonths: tenure,
        emiMinor: emi,
        startDate: startDate,
        dueDay: dueDay,
        processingFeeMinor: processing,
        gstMinor: gst,
        insuranceMinor: insurance,
        foreclosurePct: foreclosurePct,
        minPrepayMinor: minPrepay,
        repaymentMode: repaymentMode,
        borrowerName: borrower,
        notes: notes.isEmpty ? null : notes,
      ),
      fields: fields,
      warnings: warnings,
    );
  }

  // -------------------------------------------------------------------------
  // asset
  // -------------------------------------------------------------------------

  _DraftResult _extractAsset(String text, DocKind kind, List<String> warnings) {
    final lines = text.split('\n');
    final fields = <String, ExtractedValue>{};

    String? read(String key, List<String> labels, {double base = 0.82}) {
      final hit = _findLabel(lines, labels);
      if (hit == null) return null;
      fields[key] = ExtractedValue(
        display: hit.value,
        confidence: hit.exact ? base : base - 0.12,
        snippet: hit.snippet,
      );
      return hit.value;
    }

    final institution = _detectLender(text);
    if (institution != null) {
      fields[DocFields.institution] = institution;
    }

    final type = _assetType(kind, text);
    final name = _assetName(kind, type, institution, lines);

    final invested = _money(
      read(DocFields.invested, [
        'deposit amount',
        'investment amount',
        'purchase amount',
        'total amount',
        'amount paid',
        'issue price',
        'premium amount',
        'premium',
        'total value',
      ]),
    );
    final currentValue = _money(
      read(DocFields.currentValue, [
        'maturity amount',
        'maturity value',
        'current value',
        'market value',
        'present value',
        'redemption value',
      ]),
    );
    final rateText = read(DocFields.annualRate, [
      'interest rate',
      'rate of interest',
      'coupon rate',
      'expected return',
      'annual return',
      'roi',
    ]);
    final startText = read(DocFields.startDate, [
      'deposit date',
      'issue date',
      'purchase date',
      'investment date',
      'start date',
      'policy start date',
    ]);
    final maturityText = read(DocFields.maturity, [
      'maturity date',
      'matures on',
      'due date',
      'redemption date',
    ]);
    final tenureText = read(DocFields.tenure, ['tenure', 'period', 'term']);
    final monthlyText = _money(
      read(DocFields.monthly, [
        'monthly installment',
        'monthly instalment',
        'monthly deposit',
        'monthly premium',
        'installment amount',
        'instalment amount',
      ]),
    );
    final unitsText = read(DocFields.units, [
      'units allotted',
      'units',
      'quantity',
      'qty',
      'shares',
    ]);
    final gramsText = read(DocFields.grams, [
      'net weight',
      'gross weight',
      'weight',
      'grams',
      'gram',
    ]);
    final purityText = read(DocFields.purity, [
      'purity',
      'fineness',
    ], base: 0.7);

    final rate = rateText == null ? null : parsePercent(rateText);
    final startDate = startText == null ? null : firstDateIn(startText);
    final maturityDate = maturityText == null
        ? null
        : firstDateIn(maturityText);
    final tenure = tenureText == null ? null : parseTenureMonths(tenureText);
    final units = unitsText != null
        ? _double(unitsText)
        : (gramsText == null ? null : _grams(gramsText));
    final grams = gramsText != null
        ? _grams(gramsText)
        : ((type == AssetType.sgb || type == AssetType.goldSilver)
              ? units
              : null);
    final purity = purityText ?? _purity(text);

    var investedMinor = invested;
    var currentMinor = currentValue;

    // For a policy the "current value" the user cares about is the cover.
    if (type == AssetType.insurance && currentMinor == null) {
      final sumAssured = _money(read(DocFields.currentValue, ['sum assured']));
      if (sumAssured != null) {
        currentMinor = sumAssured;
        warnings.add('Sum assured was used as the policy value.');
      }
    }

    if (kind == DocKind.cardStatement) {
      warnings.add(
        'A card statement is shown for reference only — add cards in the Cards '
        'tab. Card numbers and CVV are never kept.',
      );
    }

    // SGB receipts quote the issue price per gram. Multiply when possible.
    if (kind == DocKind.sovereignGoldBond &&
        grams != null &&
        invested != null &&
        invested < 100000000) {
      final gramsFromText = _grams(text);
      if (gramsFromText != null && gramsFromText > 0) {
        final computed = (invested * gramsFromText).round();
        if (computed > invested) {
          investedMinor = computed;
          warnings.add(
            'SGB issue price was treated as a per-gram price — check the total.',
          );
        }
      }
    }

    if (type == AssetType.goldSilver && invested == null && grams != null) {
      warnings.add('Gold weight was read but the bill total was not.');
    }

    final tenureFromDates =
        (tenure == null && startDate != null && maturityDate != null)
        ? (maturityDate.year - startDate.year) * 12 +
              maturityDate.month -
              startDate.month
        : null;
    final effectiveTenure =
        tenure ??
        (tenureFromDates != null && tenureFromDates > 0
            ? tenureFromDates
            : null);

    final notes = <String>[
      if (grams != null) 'Weight: ${grams.toStringAsFixed(2)} g',
      if (purity != null) 'Purity: $purity',
      if (kind == DocKind.sovereignGoldBond) 'Sovereign Gold Bond scheme',
      if (monthlyText != null) 'Monthly: ₹${formatRupees(monthlyText)}',
      if (currentValue != null && type == AssetType.insurance)
        'Sum assured / maturity: ₹${formatRupees(currentValue)}',
    ].join('\n');

    return _DraftResult(
      asset: AssetDraft(
        name: name,
        type: type,
        institution: institution?.display,
        investedMinor: investedMinor,
        currentValueMinor: currentMinor,
        annualRatePct: rate,
        compounding: _compounding(text, type),
        payout: _payout(text),
        monthlyInstallmentMinor: monthlyText,
        tenureMonths: effectiveTenure,
        units: units,
        startDate: startDate,
        maturityDate: maturityDate,
        notes: notes.isEmpty ? null : notes,
        purity: purity,
        grams: grams,
      ),
      fields: fields,
      warnings: warnings,
    );
  }

  // -------------------------------------------------------------------------
  // helpers
  // -------------------------------------------------------------------------

  int? _money(String? raw) {
    if (raw == null) return null;
    final value = parseIndianMoneyMinor(raw);
    if (value == null || value <= 0) return null;
    return value;
  }

  double? _double(String raw) {
    final match = RegExp(
      r'(\d+(?:\.\d+)?)',
    ).firstMatch(raw.replaceAll(',', ''));
    return match == null ? null : double.tryParse(match.group(1)!);
  }

  double? _grams(String raw) {
    final match = RegExp(
      r'(\d+(?:\.\d{1,3})?)\s*(?:g|gm|gms|grams?|gram)\b',
      caseSensitive: false,
    ).firstMatch(raw);
    if (match != null) return double.tryParse(match.group(1)!);
    return _double(raw);
  }

  String? _purity(String text) {
    final lower = text.toLowerCase();
    for (final token in ['24k', '22k', '18k', '916', '995', '999']) {
      if (lower.contains(token)) return token.toUpperCase();
    }
    return null;
  }

  ExtractedValue? _detectLender(String text) {
    final lower = text.toLowerCase();
    for (final entry in _lenders.entries) {
      if (lower.contains(entry.key)) {
        final line = _lineContaining(text, entry.key);
        return ExtractedValue(
          display: entry.value,
          confidence: 0.9,
          snippet: line == null ? null : SourceSnippet(text: line, line: 0),
        );
      }
    }
    // Fall back to the first plausible institution line.
    for (final line in text.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.length < 3 || trimmed.length > 70) continue;
      final low = trimmed.toLowerCase();
      if (RegExp(
        r'\b(bank|finance|financial|capital|housing|nbfc|ltd|limited)\b',
      ).hasMatch(low)) {
        return ExtractedValue(
          display: trimmed,
          confidence: 0.6,
          snippet: SourceSnippet(text: trimmed, line: 0),
        );
      }
    }
    return null;
  }

  String? _detectBorrower(List<String> lines) {
    final hit = _findLabel(lines, [
      'borrower name',
      'name of borrower',
      'applicant name',
      'customer name',
      'name of applicant',
      'applicant',
      'borrower',
    ]);
    if (hit == null) return null;
    var value = hit.value
        .replaceAll(
          RegExp(r'^(mr|mrs|ms|shri|smt)\.?\s+', caseSensitive: false),
          '',
        )
        .trim();
    if (value.length < 2 || RegExp(r'\d').allMatches(value).length > 2) {
      return null;
    }
    return value;
  }

  String? _detectAccountLast4(String text) {
    final patterns = [
      RegExp(
        r'(?:a/c|account|acct|loan account)[^\n]{0,40}?(?:x{2,}|\*{2,})\s*(\d{4})',
        caseSensitive: false,
      ),
      RegExp(r'ending (?:with|in)?\s*(\d{4})', caseSensitive: false),
      RegExp(r'(?:x{4,}|\*{4,})\s*(\d{4})'),
    ];
    for (final pattern in patterns) {
      final match = pattern.firstMatch(text);
      if (match != null) return match.group(1);
    }
    return null;
  }

  LoanType _detectLoanType(String text) {
    final lower = text.toLowerCase();
    if (lower.contains('home loan') ||
        lower.contains('housing loan') ||
        lower.contains('griha')) {
      return LoanType.home;
    }
    if (lower.contains('car loan') ||
        lower.contains('auto loan') ||
        lower.contains('vehicle loan') ||
        lower.contains('two wheeler')) {
      return LoanType.vehicle;
    }
    if (lower.contains('education loan') ||
        lower.contains('student loan') ||
        lower.contains('vidya')) {
      return LoanType.education;
    }
    if (lower.contains('gold loan') || lower.contains('pledge')) {
      return LoanType.gold;
    }
    if (lower.contains('personal loan')) return LoanType.personal;
    if (lower.contains('business loan') ||
        lower.contains('working capital') ||
        lower.contains('msme')) {
      return LoanType.other;
    }
    return LoanType.other;
  }

  AssetType _assetType(DocKind kind, String text) {
    switch (kind) {
      case DocKind.goldBill:
        return AssetType.goldSilver;
      case DocKind.sovereignGoldBond:
        return AssetType.sgb;
      case DocKind.fixedDeposit:
        return AssetType.fixedDeposit;
      case DocKind.recurringDeposit:
        return AssetType.recurringDeposit;
      case DocKind.ppf:
        return AssetType.ppf;
      case DocKind.mutualFund:
        return AssetType.mutualFund;
      case DocKind.equity:
        return AssetType.stocks;
      case DocKind.insurance:
        return AssetType.insurance;
      case DocKind.cardStatement:
        return AssetType.other;
      default:
        break;
    }
    final lower = text.toLowerCase();
    if (lower.contains('sgb') || lower.contains('sovereign gold bond')) {
      return AssetType.sgb;
    }
    if (lower.contains('recurring deposit')) return AssetType.recurringDeposit;
    if (lower.contains('fixed deposit') || lower.contains('term deposit')) {
      return AssetType.fixedDeposit;
    }
    if (lower.contains('ppf')) return AssetType.ppf;
    if (lower.contains('mutual fund') || lower.contains('nav')) {
      return AssetType.mutualFund;
    }
    if (lower.contains('share') || lower.contains('demat')) {
      return AssetType.stocks;
    }
    if (lower.contains('gold') || lower.contains('silver')) {
      return AssetType.goldSilver;
    }
    return AssetType.fixedDeposit;
  }

  String _assetName(
    DocKind kind,
    AssetType type,
    ExtractedValue? institution,
    List<String> lines,
  ) {
    final bank = institution?.display;
    switch (type) {
      case AssetType.goldSilver:
        return 'Gold jewellery';
      case AssetType.sgb:
        return 'Sovereign Gold Bond';
      case AssetType.fixedDeposit:
        return bank == null ? 'Fixed deposit' : '$bank FD';
      case AssetType.recurringDeposit:
        return bank == null ? 'Recurring deposit' : '$bank RD';
      case AssetType.ppf:
        return 'PPF account';
      case AssetType.mutualFund:
        return bank == null ? 'Mutual fund' : '$bank mutual fund';
      case AssetType.stocks:
        return 'Stocks';
      case AssetType.insurance:
        return bank == null ? 'Insurance policy' : '$bank policy';
      default:
        return kind.label;
    }
  }

  DepositCompounding? _compounding(String text, AssetType type) {
    final lower = text.toLowerCase();
    if (type == AssetType.fixedDeposit) {
      if (lower.contains('quarterly')) return DepositCompounding.quarterly;
      if (lower.contains('half yearly') || lower.contains('half-yearly')) {
        return DepositCompounding.halfYearly;
      }
      if (lower.contains('monthly')) return DepositCompounding.monthly;
      if (lower.contains('cumulative') || lower.contains('on maturity')) {
        return DepositCompounding.atMaturity;
      }
    }
    return null;
  }

  DepositPayout? _payout(String text) {
    final lower = text.toLowerCase();
    if (lower.contains('payout') ||
        lower.contains('monthly interest') ||
        lower.contains('interest credited')) {
      return DepositPayout.payout;
    }
    return null;
  }

  _LabelHit? _findLabel(List<String> lines, List<String> labels) {
    final sorted = [...labels]..sort((a, b) => b.length.compareTo(a.length));
    final escaped = sorted.map(RegExp.escape).join('|');
    final pattern = RegExp(
      '^\\s*(?:$escaped)\\s*(?:\\([^)]*\\))?\\s*[:#\\-]?\\s*(.*)\$',
      caseSensitive: false,
    );
    for (var i = 0; i < lines.length; i++) {
      final match = pattern.firstMatch(lines[i]);
      if (match == null) continue;
      var value = (match.group(1) ?? '').trim();
      var usedLine = i;
      if (!_looksLikeValue(value) && i + 1 < lines.length) {
        final next = lines[i + 1].trim();
        if (_looksLikeValue(next)) {
          value = next;
          usedLine = i + 1;
        }
      }
      if (!_looksLikeValue(value)) continue;
      return _LabelHit(
        value: value,
        snippet: SourceSnippet(
          text: lines[usedLine].trim(),
          line: usedLine + 1,
        ),
        exact: match.group(1) != null && _looksLikeValue(match.group(1)!),
      );
    }
    return null;
  }

  bool _looksLikeValue(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty || trimmed.length > 90) return false;
    if (!RegExp(r'[0-9]').hasMatch(trimmed)) {
      // Strings like "HDFC Bank" / "reducing" are valid for text fields, but
      // numeric labels should not swallow them. Accept short alpha values.
      return RegExp(r'^[A-Za-z .&]+$').hasMatch(trimmed) && trimmed.length < 40;
    }
    return true;
  }

  DateTime? _findDateAfter(List<String> lines, List<String> labels) {
    final hit = _findLabel(lines, labels);
    if (hit == null) return null;
    return firstDateIn(hit.value);
  }

  String? _lineContaining(String text, String needle) {
    for (final line in text.split('\n')) {
      if (line.toLowerCase().contains(needle)) return line.trim();
    }
    return null;
  }

  String? _repaymentMode(String text) {
    final lower = text.toLowerCase();
    if (lower.contains('nach')) return 'NACH';
    if (lower.contains('ecs')) return 'ECS';
    if (lower.contains('auto debit') || lower.contains('auto-debit')) {
      return 'Auto debit';
    }
    if (lower.contains('standing instruction')) return 'Standing instruction';
    if (lower.contains('salary deduction')) return 'Salary deduction';
    return null;
  }
}

class _LabelHit {
  final String value;
  final SourceSnippet snippet;
  final bool exact;

  const _LabelHit({
    required this.value,
    required this.snippet,
    required this.exact,
  });
}

class _DraftResult {
  final LoanDraft? loan;
  final AssetDraft? asset;
  final Map<String, ExtractedValue> fields;
  final List<String> warnings;

  const _DraftResult({
    required this.fields,
    required this.warnings,
    this.loan,
    this.asset,
  });
}
