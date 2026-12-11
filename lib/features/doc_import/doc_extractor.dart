import 'dart:math' as math;
import 'dart:ui';

import '../../core/calc/loan.dart';
import '../../domain/models/enums.dart';
import '../../domain/models/loan_math.dart';
import 'doc_models.dart';
import 'doc_ocr_service.dart';
import 'doc_text.dart';

/// Rule-based layout-aware extractor for Indian loan and asset documents.
///
/// It uses OCR geometry (blocks, lines, bounding boxes) to handle multi-column
/// layouts, key-value tables (KFS), and joint (P, r, n, EMI) consistency solving.
class DocumentExtractor {
  const DocumentExtractor();

  static const _lenders = <String, String>{
    'hdfc': 'HDFC',
    'icici': 'ICICI',
    'state bank of india': 'State Bank of India',
    'sbi': 'State Bank of India',
    'axis bank': 'Axis',
    'axis': 'Axis',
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
    'dcb': 'DCB Bank',
    'dcb bank': 'DCB Bank',
  };

  /// Extracts structured data from OCR output.
  ExtractionResult extract(List<OcrPageText> pages, {DocKind? kindHint}) {
    final fullRaw = pages.map((p) => p.text).join('\n\n');
    final normalizedRaw = normalizeDocumentText(fullRaw);
    final redacted = redactSensitiveText(normalizedRaw);
    final textForDetection = redacted.text;

    final kind = kindHint ?? _detectKind(textForDetection);
    final warnings = <String>[];
    final odia = pages.any((p) => looksLikeOdia(p.text));

    final result = kind.target == DocTarget.loan
        ? _extractLoan(pages, kind, warnings)
        : _extractAsset(pages, kind, warnings);

    return ExtractionResult(
      kind: kind,
      rawText: redacted.text,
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
    int score(List<String> words) => words.where((w) {
          // Guard against short-token false positives such as "folio" inside
          // "portfolio".
          if (w == 'folio') return RegExp(r'\bfolio\b').hasMatch(lower);
          return lower.contains(w);
        }).length;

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
        'key fact statement',
        'kfs',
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
    if (best == DocKind.goldBill && scores[DocKind.sovereignGoldBond]! > 0) {
      best = DocKind.sovereignGoldBond;
    }
    return bestScore == 0 ? DocKind.unknown : best;
  }

  // -------------------------------------------------------------------------
  // loan
  // -------------------------------------------------------------------------

  _DraftResult _extractLoan(List<OcrPageText> pages, DocKind kind, List<String> warnings) {
    final fields = <String, ExtractedValue>{};
    final allLines = <_GeometryLine>[];
    for (final p in pages) {
      for (final b in p.blocks) {
        for (final l in b.lines) {
          allLines.add(_GeometryLine(l.text, l.boundingBox, p.pageNumber));
        }
      }
    }

    // Lender
    final fullText = pages.map((p) => p.text).join(' ');
    final lender = _detectLender(fullText);
    if (lender != null) {
      fields[DocFields.lender] = lender;
    } else {
      warnings.add('Lender name was not recognised — please type it.');
    }

    // Simple fields using geometry-aware KV search
    void extractKV(String key, List<String> labels, {double base = 0.82, bool isMoney = false, bool isRate = false, bool isTenure = false, bool isDueDay = false, bool isDate = false}) {
      final hit = _findKV(allLines, labels);
      if (hit != null) {
        String displayValue = hit.value;
        
        // Clean value based on field type
        if (isMoney) {
          // Extract first Indian money amount from value
          final moneyMatch = RegExp(r'(?:rs\.?|inr|₹|rupees?)\s*[\d,]+\.?\d*|\d{1,3}(?:,\d{2,3})+\.?\d*').firstMatch(displayValue);
          if (moneyMatch != null) {
            displayValue = moneyMatch.group(0)!;
          }
        } else if (isRate) {
          // Extract first percentage from value
          final rateMatch = RegExp(r'(\d{1,2}(?:\.\d{1,4})?)\s*%').firstMatch(displayValue);
          if (rateMatch != null) {
            displayValue = '${rateMatch.group(1)}%';
          }
        } else if (isTenure) {
          // Extract number with optional months/years - parse to months for display
          final tenureMatch = RegExp(r'(\d{1,3})\s*(?:months?|years?|yrs?)').firstMatch(displayValue.toLowerCase());
          String fullMatch = displayValue;
          int? parsedMonths;
          if (tenureMatch != null) {
            fullMatch = tenureMatch.group(0)!;
            parsedMonths = parseTenureMonths(fullMatch);
            displayValue = parsedMonths?.toString() ?? tenureMatch.group(1)!;
          } else {
            // Just the first number - treat as months
            final numMatch = RegExp(r'\b(\d{1,3})\b').firstMatch(displayValue);
            if (numMatch != null) {
              displayValue = numMatch.group(1)!;
              parsedMonths = int.tryParse(displayValue);
            }
          }
          // Store fullMatch in snippet for parsing
          final updatedHit = _KVHit(fullMatch, hit.exact, hit.snippet);
          fields[key] = ExtractedValue(
            display: displayValue,
            confidence: updatedHit.exact ? base : base - 0.1,
            snippet: updatedHit.snippet,
          );
        } else if (isDueDay) {
          final dateMatch = RegExp(r'(\d{1,2})[-/.](\d{1,2})[-/.](\d{2,4})').firstMatch(displayValue);
          if (dateMatch != null) {
            displayValue = dateMatch.group(1)!;
          } else {
            final dayVal = parseDueDay(displayValue);
            if (dayVal != null) {
              displayValue = dayVal.toString();
            } else {
              return;
            }
          }
        } else if (isDate) {
          // Extract date for display
          final dt = firstDateIn(displayValue);
          if (dt != null) {
            displayValue = '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
          } else {
            // Fallback: try to find any date pattern
            final dateMatch = RegExp(r'(\d{1,2})[-/.](\d{1,2})[-/.](\d{2,4})').firstMatch(displayValue);
            if (dateMatch != null) {
              displayValue = dateMatch.group(0)!;
            }
          }
        }
        
        fields[key] = ExtractedValue(
          display: displayValue,
          confidence: hit.exact ? base : base - 0.1,
          snippet: hit.snippet,
        );
      }
    }

    extractKV(DocFields.principal, ['loan amount', 'sanctioned amount', 'sanction amount', 'disbursed amount', 'principal amount'], isMoney: true);
    extractKV(DocFields.outstanding, ['outstanding balance', 'principal outstanding', 'outstanding principal', 'balance outstanding', 'closing balance'], isMoney: true);
    extractKV(DocFields.emi, ['emi amount', 'emi', 'monthly instalment', 'monthly installment', 'installment amount', 'instalment amount'], isMoney: true);
    extractKV(DocFields.annualRate, ['rate of interest', 'interest rate', 'annual interest rate', 'roi', 'flat rate', 'rate', 'interest'], isRate: true);
    extractKV(
        DocFields.tenure,
        [
          'loan tenure',
          'repayment period',
          'tenure / total instl.',
          'tenure / total installment',
          'tenure',
          'loan period',
        ],
        isTenure: true);
    extractKV(DocFields.startDate, ['sanction date', 'date of sanction', 'disbursement date', 'loan start date', 'start date', 'date of commencement', 'commencement date', 'date'], isDate: true);
    extractKV(DocFields.dueDay, ['date of commencement', 'commencement date', 'emi due date', 'due date', 'repayment date', 'due day'], isDueDay: true);
    extractKV(DocFields.processingFee, ['processing fee', 'processing charges', 'upfront fee'], isMoney: true);
    extractKV(DocFields.gst, ['gst on charges', 'gst amount', 'gst'], isMoney: true);
    extractKV(DocFields.insurance, ['insurance premium', 'insurance charges', 'credit shield'], isMoney: true);
    extractKV(DocFields.foreclosure, ['foreclosure charges', 'foreclosure charge', 'prepayment penalty', 'foreclosure'], isRate: true);
    extractKV(DocFields.minPrepay, ['minimum prepayment', 'minimum part payment', 'min part payment', 'minimum part-payment', 'min prepayment'], isMoney: true);

    final principal = _money(fields[DocFields.principal]?.display);
    final outstanding = _money(fields[DocFields.outstanding]?.display);
    final emi = _money(fields[DocFields.emi]?.display);
    final rateText = fields[DocFields.annualRate]?.display;
    // The tenure field is normalized to whole months at extraction time, so
    // parse the display value rather than the raw source line.
    final tenureText = fields[DocFields.tenure]?.display;
    final startText = fields[DocFields.startDate]?.display;

    var rate = rateText == null ? null : parsePercent(rateText);
    var tenure = tenureText == null ? null : parseTenureMonths(tenureText);
    final startDate = startText == null ? null : firstDateIn(startText);

    // Validate rate plausibility
    if (rate != null && (rate < 0 || rate > 60)) {
      warnings.add('The printed interest rate looked implausible and was ignored.');
      rate = null;
      fields.remove(DocFields.annualRate);
    }

    // Cross-check: tenure from dates
    final maturity = _findDateAfterGeometry(allLines, ['maturity date', 'loan maturity', 'final instalment date', 'last emi date']);
    if (tenure == null && startDate != null && maturity != null) {
      final months = (maturity.year - startDate.year) * 12 + maturity.month - startDate.month;
      if (months >= 1 && months <= 600) {
        tenure = months;
        fields[DocFields.tenure] = ExtractedValue(
          display: '$months',
          confidence: 0.55,
          derived: true,
        );
        warnings.add('Tenure was derived from the start and maturity dates.');
      }
    }

    // Track if rate was explicitly found (not derived)
    final bool hasExplicitRate = fields[DocFields.annualRate] != null;
    final lowerText = fullText.toLowerCase();
    final mentionsFlat = lowerText.contains('flat rate') || lowerText.contains('flat interest');
    final mentionsReducing =
        lowerText.contains('reducing') || lowerText.contains('diminishing');
    final rateKind = mentionsFlat ? RateKind.flat : RateKind.reducing;

    // Joint solver (P, r, n, EMI) - fills in a missing rate or tenure from
    // the other three values. Derived values are clearly marked as such.
    _solveJointConsistency(fields, principal, rate, tenure, emi, rateKind, warnings);
    // Re-read possibly-derived values for the draft
    rate ??= fields[DocFields.annualRate] != null
        ? parsePercent(fields[DocFields.annualRate]!.display)
        : null;
    tenure ??= fields[DocFields.tenure] != null
        ? parseTenureMonths(fields[DocFields.tenure]!.display)
        : null;

    // Borrower & Account
    final borrower = _detectBorrowerGeometry(allLines);
    final accountLast4 = _detectAccountLast4(fullText);

    // Add detected fields to the fields map for review screen
    if (borrower != null) {
      fields[DocFields.borrower] = ExtractedValue(display: borrower, confidence: 0.8);
    }
    if (accountLast4 != null) {
      fields[DocFields.accountLast4] = ExtractedValue(display: accountLast4, confidence: 0.85);
    }
    // loanType
    final loanType = _detectLoanType(fullText);
    if (loanType != LoanType.other) {
      fields[DocFields.loanType] = ExtractedValue(display: loanType.name, confidence: 0.75);
    }
    // rateKind: only when explicitly stated, or for loan types where the
    // reducing/flat distinction is material and the rate was explicit.
    final rateKindRelevant = mentionsFlat ||
        mentionsReducing ||
        loanType == LoanType.personal ||
        loanType == LoanType.home ||
        loanType == LoanType.vehicle;
    if (hasExplicitRate && rateKindRelevant) {
      fields[DocFields.rateKind] =
          ExtractedValue(display: rateKind.name, confidence: 0.8);
    }
    // repaymentMode
    final repaymentMode = _repaymentMode(fullText);
    if (repaymentMode != null) {
      fields[DocFields.repaymentMode] = ExtractedValue(display: repaymentMode, confidence: 0.75);
    }

    final notes = <String>[
      if (accountLast4 != null) 'Loan account ending $accountLast4',
      if (outstanding != null) 'Outstanding as on scan: ₹${formatRupees(outstanding)}',
      if (borrower != null) 'Borrower: $borrower',
    ].join('\n');

    return _DraftResult(
      loan: LoanDraft(
        lender: lender?.display,
        type: _detectLoanType(fullText),
        accountLast4: accountLast4,
        principalMinor: principal,
        outstandingMinor: outstanding,
        annualRatePct: rate,
        rateKind: rateKind,
        tenureMonths: tenure,
        emiMinor: emi,
        startDate: startDate,
        dueDay: fields[DocFields.dueDay] != null ? parseDueDay(fields[DocFields.dueDay]!.display) : null,
        processingFeeMinor: _money(fields[DocFields.processingFee]?.display),
        gstMinor: _money(fields[DocFields.gst]?.display),
        insuranceMinor: _money(fields[DocFields.insurance]?.display),
        foreclosurePct: fields[DocFields.foreclosure] != null ? parsePercent(fields[DocFields.foreclosure]!.display) : null,
        minPrepayMinor: _money(fields[DocFields.minPrepay]?.display),
        repaymentMode: _repaymentMode(fullText),
        borrowerName: borrower,
        notes: notes.isEmpty ? null : notes,
      ),
      fields: fields,
      warnings: warnings,
    );
  }

  void _solveJointConsistency(
    Map<String, ExtractedValue> fields,
    int? principal,
    double? rate,
    int? tenure,
    int? emi,
    RateKind kind,
    List<String> warnings,
  ) {
    // 1. Missing Rate? Solve from P, n, EMI
    if (rate == null && principal != null && (tenure ?? 0) > 0 && (emi ?? 0) > 0) {
      final solvedRate = LoanCalc.annualRateFromEmi(
        principalMinor: principal,
        emiMinor: emi!,
        months: tenure!,
      );
      if (solvedRate > 0.5 && solvedRate < 50) {
        fields[DocFields.annualRate] = ExtractedValue(
          display: '${roundRate(solvedRate)}%',
          confidence: 0.6,
          derived: true,
        );
        warnings.add('Rate was derived from the loan amount, tenure and EMI.');
      }
    }

    // 2. Missing Tenure? Solve from P, r, EMI
    if (tenure == null && principal != null && (rate ?? 0) > 0 && (emi ?? 0) > 0) {
      final solvedTenure = LoanCalc.nperMonths(
        principalMinor: principal,
        annualRatePct: rate!,
        emiMinor: emi!,
      );
      if (solvedTenure > 0 && solvedTenure < 600) {
        final months = solvedTenure.round();
        fields[DocFields.tenure] = ExtractedValue(
          display: '$months',
          confidence: 0.6,
          derived: true,
        );
        warnings.add('Tenure was derived from the loan amount, rate and EMI.');
      }
    }

    // 3. Consistency check
    final currentP = principal;
    final currentR = rate ?? (fields[DocFields.annualRate] != null ? parsePercent(fields[DocFields.annualRate]!.display) : null);
    final currentN = tenure ?? (fields[DocFields.tenure] != null ? parseTenureMonths(fields[DocFields.tenure]!.display) : null);
    final currentE = emi;

    if (currentP != null && currentR != null && currentN != null && currentE != null) {
      final expectedE = LoanMath.emiMinor(
        principalMinor: currentP,
        annualRatePct: currentR,
        kind: kind,
        tenureMonths: currentN,
      );
      final diff = (expectedE - currentE).abs();
      if (diff > 500) { // ₹5 tolerance
        warnings.add(
          'The document says the EMI is ₹${formatRupees(currentE)} but the standard '
          'EMI for these terms is ₹${formatRupees(expectedE)}. Check the rate or '
          'tenure before saving.',
        );
        // Downgrade EMI confidence on mismatch
        final emiField = fields[DocFields.emi];
        if (emiField != null) {
          fields[DocFields.emi] = ExtractedValue(
            display: emiField.display,
            confidence: math.min(emiField.confidence, 0.55),
            snippet: emiField.snippet,
            derived: emiField.derived,
            candidates: emiField.candidates,
          );
        }
      } else {
        // Upgrade confidence when terms match exactly
        final emiField = fields[DocFields.emi];
        if (emiField != null) {
          fields[DocFields.emi] = ExtractedValue(
            display: emiField.display,
            confidence: math.max(emiField.confidence, 0.94),
            snippet: emiField.snippet,
            derived: emiField.derived,
            candidates: emiField.candidates,
          );
        }
        final rateField = fields[DocFields.annualRate];
        if (rateField != null) {
          fields[DocFields.annualRate] = ExtractedValue(
            display: rateField.display,
            confidence: math.max(rateField.confidence, 0.9),
            snippet: rateField.snippet,
            derived: rateField.derived,
            candidates: rateField.candidates,
          );
        }
      }
    }
  }

  // -------------------------------------------------------------------------
  // asset (simplified for now, using similar geometry logic if needed)
  // -------------------------------------------------------------------------

  _DraftResult _extractAsset(List<OcrPageText> pages, DocKind kind, List<String> warnings) {
    // For now, keep asset extraction simple until Step 5
    final text = pages.map((p) => p.text).join('\n\n');
    final lines = text.split('\n');
    final fields = <String, ExtractedValue>{};

    if (kind == DocKind.cardStatement) {
      warnings.add('Card statements are saved for reference only; individual purchases are not tracked as loans.');
    }

    String? read(String key, List<String> labels, {double base = 0.8, bool isTenure = false}) {
      final hit = _findLabelSimple(lines, labels);
      if (hit == null) return null;
      String displayValue = hit.value;
      String fullMatch = hit.value;
      
      if (isTenure) {
        // Parse to months so "15 years" becomes 180, matching the loan path.
        final tenureMatch = RegExp(r'(\d{1,3})\s*(?:months?|years?|yrs?)').firstMatch(hit.value.toLowerCase());
        if (tenureMatch != null) {
          fullMatch = tenureMatch.group(0)!;
          displayValue = parseTenureMonths(fullMatch)?.toString() ?? tenureMatch.group(1)!;
        } else {
          // Just the first number - treat as months
          final numMatch = RegExp(r'\b(\d{1,3})\b').firstMatch(hit.value);
          if (numMatch != null) displayValue = numMatch.group(1)!;
        }
      }
      
      fields[key] = ExtractedValue(
        display: displayValue,
        confidence: hit.exact ? base : base - 0.12,
        snippet: SourceSnippet(text: fullMatch, line: hit.snippet.line),
      );
      return hit.value;
    }

    /// Replaces a field's display text while keeping its confidence/snippet.
    void setDisplay(String key, String display) {
      final existing = fields[key];
      if (existing == null) return;
      fields[key] = existing.copyWith(display: display);
    }

    final institution = _detectInstitution(text);
    if (institution != null) fields[DocFields.institution] = institution;

    // Asset type - always set based on kind
    final assetType = _detectAssetType(text, kind);
    // Enum names are camelCase; show the human label for the gold bucket.
    final assetTypeLabel =
        assetType == AssetType.goldSilver ? 'Gold' : assetType.name;
    fields[DocFields.assetType] =
        ExtractedValue(display: assetTypeLabel, confidence: 0.85);

    final name = read(DocFields.assetName, ['asset name', 'scheme name', 'fund name', 'fd name', 'policy name']);
    // Fallback asset names / special cases
    String? assetName = name;
    if (assetName == null) {
      // Gold bill: try to extract product like "22K Gold Necklace"
      if (kind == DocKind.goldBill) {
        for (final l in lines) {
          if (l.contains('Gold') && l.length < 40 && !l.toLowerCase().contains('bill')) {
            assetName = l
                .trim()
                .replaceFirst(RegExp(r'^\d{1,2}\s*K\s+', caseSensitive: false), '');
            break;
          }
        }
        assetName ??= 'Gold Jewellery';
      }
      if (kind == DocKind.fixedDeposit) {
        final instName = institution?.display ?? 'Bank';
        assetName = '$instName FD';
      }
      if (kind == DocKind.sovereignGoldBond) assetName = 'Sovereign Gold Bond';
      if (kind == DocKind.ppf) assetName = 'PPF Account';
      if (kind == DocKind.insurance) {
        assetName = institution?.display == 'LIC' ? 'LIC Policy' : 'Insurance Policy';
      }
      if (kind == DocKind.mutualFund) {
        // Prefer the "Scheme: <name>" line; drop trailing plan/variant text.
        for (final l in lines) {
          if (l.toLowerCase().contains('scheme')) {
            final after = l.contains(':') ? l.split(':').skip(1).join(':').trim() : '';
            if (after.isNotEmpty) {
              assetName = after.split(RegExp(r'\s+-\s+')).first.trim();
              break;
            }
          }
        }
        assetName ??= 'Mutual Fund';
      }
      if (kind == DocKind.equity) assetName = 'Stock Portfolio';
      if (kind == DocKind.cardStatement) {
        final instName = institution?.display;
        assetName = instName == null ? 'Credit Card' : '$instName Credit Card';
      }
    }
    if (assetName != null) fields[DocFields.assetName] = ExtractedValue(display: assetName, confidence: 0.8);

    final investedRaw = read(DocFields.invested, ['amount invested', 'principal amount', 'deposit amount', 'sum assured', 'total amount', 'issue price', 'investment', 'invested']);
    int? invested = _money(investedRaw);
    int? currentValue = _money(read(DocFields.currentValue, ['current value', 'maturity value', 'maturity amount', 'nav', 'sum assured', 'current', 'portfolio value', 'total value']));

    // Special handling for insurance: Sum Assured is current value, Premium is invested
    if (kind == DocKind.insurance) {
      final sumAssured = _money(read('sumAssured', ['sum assured']));
      final premium = _money(read('premium', ['premium amount', 'premium']));
      if (sumAssured != null) currentValue = sumAssured;
      if (premium != null) invested = premium;
    }

    // Special handling for SGB: Issue Price per gram * quantity
    if (kind == DocKind.sovereignGoldBond) {
      final issuePrice = _money(investedRaw); // 7250
      final qtyText = read(DocFields.units, ['quantity', 'units', 'grams']);
      final qty = qtyText == null ? null : double.tryParse(qtyText.replaceAll(RegExp(r'[^0-9.]'), ''));
      if (issuePrice != null && qty != null && qty > 0) {
        invested = (issuePrice * qty).round();
      }
    }
    // Keep the reviewable display values in sync with the resolved amounts.
    if (invested != null) setDisplay(DocFields.invested, '₹${formatRupees(invested)}');
    if (currentValue != null) {
      setDisplay(DocFields.currentValue, '₹${formatRupees(currentValue)}');
    }

    final rateText = read(DocFields.annualRate, ['interest rate', 'roi', 'return', 'coupon rate']);
    final rate = rateText == null ? null : parsePercent(rateText);
    if (rate != null) {
      setDisplay(DocFields.annualRate,
          '${rate % 1 == 0 ? rate.toInt() : rate}%');
    }
    final tenureText = read(DocFields.tenure, ['tenure', 'term', 'maturity period'], isTenure: true);
    final tenure = tenureText == null ? null : parseTenureMonths(tenureText);
    if (tenure != null) setDisplay(DocFields.tenure, '$tenure');

    final startText = read(DocFields.startDate, ['start date', 'investment date', 'purchase date', 'opening date', 'issue date', 'deposit date', 'since']);
    // A card's "payment due date" is not the asset maturity date.
    final maturityText = kind == DocKind.cardStatement
        ? null
        : read(DocFields.maturity, ['maturity date', 'maturity', 'due date']);
    final purityText = read(DocFields.purity, ['purity', 'hallmark', 'fineness']);
    final unitsText = read(DocFields.units, ['units', 'quantity', 'units allotted', 'grams']);
    final monthlyText = read(DocFields.monthly, ['monthly deposit', 'sip amount', 'monthly premium']);

    final gramsText = read(DocFields.grams, ['gross weight', 'net weight', 'weight']);
    double? grams;
    if (gramsText != null) {
      final cleaned = gramsText.replaceAll(RegExp(r'[^0-9.]'), '');
      grams = double.tryParse(cleaned);
      if (grams != null) {
        setDisplay(DocFields.grams,
            grams % 1 == 0 ? grams.toInt().toString() : grams.toString());
      }
    }

    final units = unitsText == null ? null : double.tryParse(unitsText.replaceAll(RegExp(r'[^0-9.]'), ''));
    if (units != null) {
      setDisplay(DocFields.units,
          units % 1 == 0 ? units.toInt().toString() : units.toString());
    }

    return _DraftResult(
      asset: AssetDraft(
        name: assetName,
        type: _detectAssetType(text, kind),
        institution: institution?.display,
        investedMinor: invested,
        currentValueMinor: currentValue,
        annualRatePct: rate,
        tenureMonths: tenure,
        monthlyInstallmentMinor: _money(monthlyText),
        units: units,
        startDate: startText == null ? null : firstDateIn(startText),
        maturityDate: maturityText == null ? null : firstDateIn(maturityText),
        purity: purityText,
        grams: grams,
      ),
      fields: fields,
      warnings: warnings,
    );
  }

  // -------------------------------------------------------------------------
  // Geometry Helpers
  // -------------------------------------------------------------------------

  _KVHit? _findKV(List<_GeometryLine> lines, List<String> labels) {
    for (final label in labels) {
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        final lower = line.text.toLowerCase();
        final idx = lower.indexOf(label);
        if (idx == -1) continue;

        // 1. Check same line - look for separator at or near the label end in ORIGINAL text
        final labelEnd = idx + label.length;
        final originalAfter = line.text.substring(labelEnd).trim();
        
        // Check for separator (colon, #, -, etc) right after label
        final sepMatch = RegExp(r'^[:#\-\s]+(.+)$').firstMatch(originalAfter);
        if (sepMatch != null && sepMatch.group(1)!.trim().isNotEmpty) {
          return _KVHit(sepMatch.group(1)!.trim(), true, _snippet(line));
        }

        // If no separator but text directly follows (e.g. "Borrower Name Ramesh"), 
        // check if it looks like a value
        if (originalAfter.isNotEmpty && originalAfter.length < 60 && !RegExp(r'^[a-z\s]+$', caseSensitive: false).hasMatch(originalAfter)) {
          // Has numbers or mixed case - likely a value
          return _KVHit(originalAfter, true, _snippet(line));
        }

        // 2. Check line below (label \n value)
        if (i + 1 < lines.length) {
          final next = lines[i + 1];
          // Verify alignment: value should be below or indented
          if (next.box.top > line.box.bottom && (next.box.left >= line.box.left || (next.box.left - line.box.left).abs() < 50)) {
            if (next.text.trim().isNotEmpty && next.text.length < 60) {
              return _KVHit(next.text.trim(), true, _snippet(next));
            }
          }
        }

        // 3. Check column to the right (label      value)
        // Search for a line that is vertically aligned but to the right
        for (var j = 0; j < lines.length; j++) {
          if (i == j) continue;
          final target = lines[j];
          if (target.page == line.page &&
              (target.box.center.dy - line.box.center.dy).abs() < 15 &&
              target.box.left > line.box.right) {
            return _KVHit(target.text.trim(), true, _snippet(target));
          }
        }
      }
    }
    return null;
  }

  String? _detectBorrowerGeometry(List<_GeometryLine> lines) {
    // Try "Borrower Name: X", "Borrower: X", "Applicant Name: X", etc.
    // More specific labels first (student name before applicant)
    final hit = _findKV(lines, ['borrower name', 'borrower', 'student name', 'student', 'applicant name', 'applicant', 'customer name', 'customer']);
    if (hit != null && hit.value.length > 2 && hit.value.length < 60) {
      // Clean up if value still contains "Name:" prefix (e.g. matched "borrower" leaving "Name: X")
      var v = hit.value.trim();
      // Strip leading "Name:" or similar if present
      final namePrefix = RegExp(r'^name\s*[:#\-]\s*', caseSensitive: false);
      if (namePrefix.hasMatch(v)) {
        v = v.replaceFirst(namePrefix, '');
      }
      return v;
    }
    
    // Fallback 1: search simple text for borrower pattern
    for (final line in lines) {
      final lower = line.text.toLowerCase();
      if (lower.contains('borrower') || lower.contains('applicant')) {
        final parts = line.text.split(RegExp(r'[:#-]'));
        if (parts.length > 1) {
          final candidate = parts.last.trim();
          if (candidate.isNotEmpty && candidate.length > 2 && candidate.length < 60) {
            return candidate;
          }
        }
      }
    }
    
    // Fallback 2: look for "Mr/Mrs/Ms/Miss <Name>" pattern in first few lines (addressee block)
    final mrMrsPattern = RegExp(r'^(mr|mrs|ms|miss)\s+[A-Z][a-z]+(?:\s+[A-Z][a-z]+){0,3}', caseSensitive: false);
    for (final line in lines.take(15)) {
      final match = mrMrsPattern.firstMatch(line.text.trim());
      if (match != null) {
        return match.group(0)!.replaceFirst(RegExp(r'^(mr|mrs|ms|miss)\s+', caseSensitive: false), '').trim();
      }
    }
    return null;
  }

  DateTime? _findDateAfterGeometry(List<_GeometryLine> lines, List<String> labels) {
    final hit = _findKV(lines, labels);
    return hit != null ? firstDateIn(hit.value) : null;
  }

  SourceSnippet _snippet(_GeometryLine line) => SourceSnippet(text: line.text, line: 0, pageNumber: line.page);

  // -------------------------------------------------------------------------
  // Classic Helpers
  // -------------------------------------------------------------------------

  ExtractedValue? _detectLender(String text) {
    final lower = text.toLowerCase();
    // Sort keys by length descending to match longer names first (e.g., "dcb bank" before "rbl")
    final sortedKeys = _lenders.keys.toList()..sort((a, b) => b.length.compareTo(a.length));
    for (final key in sortedKeys) {
      if (lower.contains(key)) {
        return ExtractedValue(display: _lenders[key]!, confidence: 0.95);
      }
    }
    return null;
  }

  ExtractedValue? _detectInstitution(String text) {
    final lower = text.toLowerCase();
    // Non-bank institutions that appear on asset documents.
    const assetInstitutions = <String, String>{
      'zerodha': 'Zerodha',
      'groww': 'Groww',
      'upstox': 'Upstox',
      'angel one': 'Angel One',
      'lic': 'LIC',
    };
    for (final entry in assetInstitutions.entries) {
      final key = entry.key;
      // Short tokens like "lic" need word boundaries ("policy" contains "lic").
      final matched = key.length <= 3
          ? RegExp('\\b${RegExp.escape(key)}\\b').hasMatch(lower)
          : lower.contains(key);
      if (matched) return ExtractedValue(display: entry.value, confidence: 0.9);
    }
    final sorted = _lenders.entries.toList()
      ..sort((a, b) => b.key.length.compareTo(a.key.length));
    for (final entry in sorted) {
      if (lower.contains(entry.key)) {
        return ExtractedValue(display: entry.value, confidence: 0.9);
      }
    }
    return null;
  }

  LoanType _detectLoanType(String text) {
    final lower = text.toLowerCase();
    if (lower.contains('home') || lower.contains('housing') || lower.contains('mortgage')) return LoanType.home;
    if (lower.contains('personal')) return LoanType.personal;
    if (lower.contains('vehicle') || lower.contains('car')) return LoanType.vehicle;
    if (lower.contains('gold')) return LoanType.gold;
    if (lower.contains('education') || lower.contains('student')) return LoanType.education;
    return LoanType.other;
  }

  AssetType _detectAssetType(String text, DocKind kind) {
    final lower = text.toLowerCase();
    if (kind == DocKind.fixedDeposit || lower.contains('fixed deposit') || lower.contains('fd receipt')) return AssetType.fixedDeposit;
    if (kind == DocKind.recurringDeposit || lower.contains('recurring deposit') || lower.contains('rd account')) return AssetType.recurringDeposit;
    if (kind == DocKind.sovereignGoldBond || lower.contains('sovereign gold bond') || lower.contains('sgb')) return AssetType.sgb;
    if (kind == DocKind.goldBill || lower.contains('gold') || lower.contains('purity') || lower.contains('necklace')) return AssetType.goldSilver;
    if (kind == DocKind.ppf || lower.contains('public provident fund') || lower.contains('ppf')) return AssetType.ppf;
    if (kind == DocKind.mutualFund ||
        lower.contains('mutual fund') ||
        RegExp(r'\bfolio\b').hasMatch(lower)) {
      return AssetType.mutualFund;
    }
    if (kind == DocKind.equity || lower.contains('demat') || lower.contains('shares')) return AssetType.stocks;
    if (kind == DocKind.insurance || lower.contains('insurance') || lower.contains('policy')) return AssetType.insurance;
    return AssetType.other;
  }

  String? _repaymentMode(String text) {
    final lower = text.toLowerCase();
    if (lower.contains('nach') || lower.contains('auto debit')) return 'NACH';
    if (lower.contains('ecs')) return 'ECS';
    if (lower.contains('cheque')) return 'Cheque';
    return null;
  }

  String? _detectAccountLast4(String text) {
    // Handle masked accounts like XXXXXXXX4321 and normal numbers
    // Also matches redacted form "A/c XXXX6789"
    // And alphanumeric account numbers like "DRBLGHZ00667300"
    final patterns = [
      RegExp(r'(?:a/c|account|acct)\s*(?:no\.?|number)?\s*[:#-]?\s*[A-Za-z0-9Xx\*]*([0-9]{4})\b', caseSensitive: false),
      RegExp(r'loan\s*a/c\s*[:#-]?\s*[Xx\*]*([0-9]{4})\b', caseSensitive: false),
      RegExp(r'[Xx\*]{4,}\s*([0-9]{4})\b'),
      RegExp(r'account ending\s*([0-9]{4})\b', caseSensitive: false),
    ];
    for (final p in patterns) {
      final m = p.firstMatch(text);
      if (m != null && m.group(1) != null) return m.group(1);
    }
    return null;
  }

  int? _money(String? s) => s == null ? null : parseIndianMoneyMinor(s);

  _LabelHit? _findLabelSimple(List<String> lines, List<String> labels) {
    for (final label in labels) {
      for (var i = 0; i < lines.length; i++) {
        if (lines[i].toLowerCase().contains(label)) {
          final after = lines[i].split(RegExp(r'[:#-]')).last.trim();
          if (after.isNotEmpty) return _LabelHit(after, true, SourceSnippet(text: lines[i], line: i + 1));
          if (i + 1 < lines.length) return _LabelHit(lines[i + 1].trim(), true, SourceSnippet(text: lines[i + 1], line: i + 2));
        }
      }
    }
    return null;
  }
}

class _GeometryLine {
  final String text;
  final Rect box;
  final int page;
  _GeometryLine(this.text, this.box, this.page);
}

class _KVHit {
  final String value;
  final bool exact;
  final SourceSnippet snippet;
  _KVHit(this.value, this.exact, this.snippet);
}

class _LabelHit {
  final String value;
  final bool exact;
  final SourceSnippet snippet;
  _LabelHit(this.value, this.exact, this.snippet);
}

class _DraftResult {
  final LoanDraft? loan;
  final AssetDraft? asset;
  final Map<String, ExtractedValue> fields;
  final List<String> warnings;
  const _DraftResult({this.loan, this.asset, required this.fields, required this.warnings});
}