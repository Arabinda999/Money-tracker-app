import '../../data/repositories/tax_saver_service.dart';

/// The output formats a tax pack can be shared in.
enum TaxPackFormat { pdf, csv }

/// Aggregated tax pack data for a specific financial year.
class TaxPackData {
  final int fyStartYear;
  final List<TaxSectionResult> sections;
  final DateTime generatedAt;

  const TaxPackData({
    required this.fyStartYear,
    required this.sections,
    required this.generatedAt,
  });

  String get fyLabel => TaxSaverService.fyLabel(fyStartYear);

  int get totalContributedMinor =>
      sections.fold(0, (sum, s) => sum + s.contributedMinor);

  int get totalClaimedMinor =>
      sections.fold(0, (sum, s) => sum + s.claimedMinor);

  int get totalLimitMinor => sections.fold(0, (sum, s) => sum + s.limitMinor);

  bool get hasAnyContribution => totalContributedMinor > 0;

  int get totalCount => sections.fold(
        0,
        (sum, s) =>
            sum + s.contributions.fold(0, (a, c) => a + c.count),
      );
}

/// Result of a tax pack export operation.
class TaxPackExportResult {
  final TaxPackData data;
  final TaxPackFormat format;
  final String path;
  final String fileName;
  final String title;
  final String rangeLabel;
  final String mimeType;

  /// Number of ledger entries (transactions) counted in the pack.
  final int entryCount;

  const TaxPackExportResult({
    required this.data,
    required this.format,
    required this.path,
    required this.fileName,
    required this.title,
    required this.rangeLabel,
    required this.mimeType,
    required this.entryCount,
  });
}