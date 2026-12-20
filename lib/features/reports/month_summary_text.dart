import '../../core/formatting/app_date.dart';
import '../../core/formatting/money.dart';
import '../../core/i18n/app_strings.dart';
import '../../domain/models/report_math.dart';

/// Builds the plain-text monthly summary shared from Reports.
///
/// Pure and deterministic so it can be unit-tested without a platform share
/// sheet. Amounts are real (this is an explicit share action, like CSV/PDF
/// export); the caller decides when the user has asked for it.
String buildMonthSummaryShareText({
  required MonthReport report,
  required AppStrings strings,
}) {
  final monthLabel = AppDate.fmtMonthYear(report.month);
  final lines = <String>[
    strings.shareSummaryHeader(monthLabel),
    strings.shareSummarySpent(_money(report.spentMinor)),
  ];

  if (report.incomeMinor > 0) {
    lines.add(strings.shareSummaryIncome(_money(report.incomeMinor)));
    if (report.savedMinor >= 0) {
      final pct = (report.savingsRate * 100).round().clamp(0, 999);
      lines.add(strings.shareSummarySaved(_money(report.savedMinor), pct));
    } else {
      lines.add(strings.shareSummaryOverspent(_money(-report.savedMinor)));
    }
  }

  if (report.byCategory.isNotEmpty) {
    final top = report.byCategory.first;
    lines.add(strings.shareSummaryTopCategory(top.name, _money(top.totalMinor)));
  }
  if (report.merchants.isNotEmpty) {
    final top = report.merchants.first;
    lines.add(
      strings.shareSummaryTopMerchant(top.label, _money(top.totalMinor)),
    );
  }

  lines.add(
    '${strings.shareSummaryTxCount(report.txCount)} · '
    '${strings.shareSummaryDayCount(report.activeDays)}',
  );
  lines.add(strings.shareSummaryFooter);
  return lines.join('\n');
}

String _money(int minor) => Money.inr(minor, withSymbol: true);
