import 'package:flutter_test/flutter_test.dart';

import 'package:dhan_diary/data/repositories/tax_saver_service.dart';
import 'package:dhan_diary/features/tax_pack/tax_pack_export_service.dart';
import 'package:dhan_diary/features/tax_pack/tax_pack_models.dart';

TaxSaverSummary _emptySummary(int fy) {
  return TaxSaverSummary(
    fyStartYear: fy,
    sections: [
      for (final section in TaxSection.values)
        TaxSectionResult(
          section: section,
          contributedMinor: 0,
          contributions: const [],
        ),
    ],
  );
}

TaxSaverSummary _summary({int fy = 2026}) {
  return TaxSaverSummary(
    fyStartYear: fy,
    sections: [
      const TaxSectionResult(
        section: TaxSection.sec80c,
        contributedMinor: 6000000,
        contributions: [
          TaxContribution(label: 'LIC', amountMinor: 4000000, count: 1),
          TaxContribution(label: 'PPF', amountMinor: 2000000, count: 2),
        ],
      ),
      const TaxSectionResult(
        section: TaxSection.sec80d,
        contributedMinor: 1500000,
        contributions: [
          TaxContribution(label: 'Health insurance', amountMinor: 1500000, count: 1),
        ],
      ),
      const TaxSectionResult(
        section: TaxSection.sec24b,
        contributedMinor: 0,
        contributions: [],
      ),
    ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TaxPackData', () {
    test('aggregates contributed, claimed and entry counts', () {
      final summary = _summary();
      final pack = TaxPackData(
        fyStartYear: summary.fyStartYear,
        sections: summary.sections,
        generatedAt: DateTime(2027, 1, 10),
      );
      expect(pack.fyLabel, '2026-27');
      expect(pack.totalContributedMinor, 7500000);
      // 80C is capped at ₹1,50,000 (15000000 paise is the cap; 60,00,000 < cap).
      expect(pack.totalClaimedMinor, 7500000);
      expect(pack.totalLimitMinor, 15000000 + 2500000 + 20000000);
      expect(pack.totalCount, 4);
      expect(pack.hasAnyContribution, isTrue);
    });

    test('caps claimed amount at the statutory limit per section', () {
      const overCap = TaxSectionResult(
        section: TaxSection.sec80c,
        contributedMinor: 20000000, // ₹2,00,000 against a ₹1,50,000 cap
        contributions: [
          TaxContribution(label: 'ELSS', amountMinor: 20000000, count: 1),
        ],
      );
      final summary = TaxSaverSummary(
        fyStartYear: 2026,
        sections: [
          overCap,
          const TaxSectionResult(
            section: TaxSection.sec80d,
            contributedMinor: 0,
            contributions: [],
          ),
          const TaxSectionResult(
            section: TaxSection.sec24b,
            contributedMinor: 0,
            contributions: [],
          ),
        ],
      );
      final pack = TaxPackData(
        fyStartYear: 2026,
        sections: summary.sections,
        generatedAt: DateTime(2027, 1, 10),
      );
      expect(pack.totalContributedMinor, 20000000);
      expect(pack.totalClaimedMinor, 15000000);
      expect(overCap.isOverLimit, isTrue);
      expect(overCap.remainingMinor, 0);
    });

    test('empty financial year has no contribution and zero counts', () {
      final summary = _emptySummary(2025);
      final pack = TaxPackData(
        fyStartYear: 2025,
        sections: summary.sections,
        generatedAt: DateTime(2026, 1, 10),
      );
      expect(pack.hasAnyContribution, isFalse);
      expect(pack.totalCount, 0);
      expect(pack.totalClaimedMinor, 0);
    });
  });

  group('TaxPackExportService CSV', () {
    TaxPackData pack() {
      final summary = _summary();
      return TaxPackData(
        fyStartYear: summary.fyStartYear,
        sections: summary.sections,
        generatedAt: DateTime(2027, 1, 10),
      );
    }

    test('starts with a UTF-8 BOM and a stable header', () {
      final csv = const TaxPackExportService().buildCsv(pack());
      expect(csv.startsWith('\uFEFF'), isTrue);
      final header = csv.split('\n').first;
      expect(
        header,
        '\uFEFFFinancial year,Section,Section title,Item,Amount (INR),'
        'Count,Contributed (INR),Claimed (INR),Limit (INR),Head-room (INR)',
      );
    });

    test('writes every contribution item with amounts in rupees', () {
      final csv = const TaxPackExportService().buildCsv(pack());
      // LIC ₹40,000 in section 80C.
      expect(
        csv,
        contains('2026-27,80C,Investments & savings,LIC,40000.00,1,'
            '60000.00,60000.00,150000.00,90000.00'),
      );
      // PPF ₹20,000 across 2 txns.
      expect(csv, contains('2026-27,80C,Investments & savings,PPF,20000.00,2,'));
      // 80D health insurance.
      expect(csv, contains('2026-27,80D,Health insurance,Health insurance,'));
    });

    test('writes an explicit row for a section with no contributions', () {
      final csv = const TaxPackExportService().buildCsv(pack());
      expect(
        csv,
        contains('2026-27,24(b),Home-loan interest,(no contributions),0.00,0,'
            '0.00,0.00,200000.00,200000.00'),
      );
    });

    test('escapes commas, quotes and newlines in item labels', () {
      final summary = TaxSaverSummary(
        fyStartYear: 2026,
        sections: [
          const TaxSectionResult(
            section: TaxSection.sec80c,
            contributedMinor: 100000,
            contributions: [
              TaxContribution(
                label: 'LIC, "policy"\npremium',
                amountMinor: 100000,
                count: 1,
              ),
            ],
          ),
          const TaxSectionResult(
            section: TaxSection.sec80d,
            contributedMinor: 0,
            contributions: [],
          ),
          const TaxSectionResult(
            section: TaxSection.sec24b,
            contributedMinor: 0,
            contributions: [],
          ),
        ],
      );
      final csv = const TaxPackExportService().buildCsv(TaxPackData(
        fyStartYear: 2026,
        sections: summary.sections,
        generatedAt: DateTime(2027, 1, 10),
      ));
      expect(csv, contains('"LIC, ""policy""\npremium"'));
    });
  });

  group('TaxPackExportService', () {
    testWidgets('produces a valid PDF tax pack', (tester) async {
      final summary = _summary();
      final pack = TaxPackData(
        fyStartYear: summary.fyStartYear,
        sections: summary.sections,
        generatedAt: DateTime(2027, 1, 10, 14, 5),
      );
      final bytes = await const TaxPackExportService().buildPdfBytes(pack);
      expect(bytes.length, greaterThan(4000));
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    });

    testWidgets('produces a valid PDF for an empty year without throwing',
        (tester) async {
      final summary = _emptySummary(2024);
      final pack = TaxPackData(
        fyStartYear: 2024,
        sections: summary.sections,
        generatedAt: DateTime(2025, 4, 1, 9, 0),
      );
      final bytes = await const TaxPackExportService().buildPdfBytes(pack);
      expect(bytes.length, greaterThan(4000));
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    });
  });
}