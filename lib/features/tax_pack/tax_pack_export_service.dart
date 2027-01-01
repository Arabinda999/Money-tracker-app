import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/formatting/app_date.dart';
import '../../core/formatting/money.dart';
import '../../data/repositories/tax_saver_service.dart';
import 'tax_pack_models.dart';

/// Builds and saves a shareable "Tax pack" for one financial year, as a
/// formatted PDF and/or a spreadsheet-ready CSV for the user's CA.
///
/// The pack rolls up the Tax saver sections (80C, 80D, 24(b)) with claimed
/// amounts, caps and remaining head-room. It is informational only — the
/// screen and the PDF both ask the user to confirm with a CA before filing.
class TaxPackExportService {
  const TaxPackExportService();

  /// Generates the PDF bytes from already-computed [summary] data.
  /// Pure enough to unit-test (assets come from the bundle).
  Future<Uint8List> buildPdfBytes(TaxPackData pack) async {
    final regularData =
        await rootBundle.load('assets/fonts/NotoSans-Regular.ttf');
    final boldData = await rootBundle.load('assets/fonts/NotoSans-Bold.ttf');
    final regular = pw.Font.ttf(regularData);
    final bold = pw.Font.ttf(boldData);
    final report = _TaxPackPdf(pack: pack, regular: regular, bold: bold);
    return report.build();
  }

  /// Spreadsheet-ready CSV with a UTF-8 BOM (so Excel shows ₹ correctly).
  ///
  /// One row per contribution item, plus a trailing row per section that has
  /// no contributions so every section is visible in the file.
  String buildCsv(TaxPackData pack) {
    final buffer = StringBuffer('\uFEFF');
    buffer.writeln([
      'Financial year',
      'Section',
      'Section title',
      'Item',
      'Amount (INR)',
      'Count',
      'Contributed (INR)',
      'Claimed (INR)',
      'Limit (INR)',
      'Head-room (INR)',
    ].map(_csvCell).join(','));

    for (final section in pack.sections) {
      String amount(int minor) =>
          (minor / Money.paisePerRupee).toStringAsFixed(2); // raw-money-ok: CSV numeric column, no symbol
      if (section.contributions.isEmpty) {
        buffer.writeln([
          pack.fyLabel,
          section.section.label,
          section.section.title,
          '(no contributions)',
          '0.00',
          '0',
          amount(section.contributedMinor),
          amount(section.claimedMinor),
          amount(section.limitMinor),
          amount(section.remainingMinor),
        ].map(_csvCell).join(','));
        continue;
      }
      for (final c in section.contributions) {
        buffer.writeln([
          pack.fyLabel,
          section.section.label,
          section.section.title,
          c.label,
          amount(c.amountMinor),
          '${c.count}',
          amount(section.contributedMinor),
          amount(section.claimedMinor),
          amount(section.limitMinor),
          amount(section.remainingMinor),
        ].map(_csvCell).join(','));
      }
    }
    return buffer.toString();
  }

  /// Writes the chosen format into app temp storage and returns path/metadata.
  Future<TaxPackExportResult> export(
    TaxSaverSummary summary, {
    TaxPackFormat format = TaxPackFormat.pdf,
    DateTime? now,
  }) async {
    final at = now ?? DateTime.now();
    final pack = TaxPackData(
      fyStartYear: summary.fyStartYear,
      sections: summary.sections,
      generatedAt: at,
    );
    final bytes = format == TaxPackFormat.pdf
        ? await buildPdfBytes(pack)
        : Uint8List.fromList(utf8.encode(buildCsv(pack)));

    final dir = await getTemporaryDirectory();
    final exportDir = Directory('${dir.path}${Platform.pathSeparator}tax_packs');
    if (!await exportDir.exists()) {
      await exportDir.create(recursive: true);
    }
    final name = 'dhan-diary-tax-pack-fy-${pack.fyLabel}.${format.name}';
    final file = File('${exportDir.path}${Platform.pathSeparator}$name');
    await file.writeAsBytes(bytes, flush: true);

    return TaxPackExportResult(
      data: pack,
      format: format,
      path: file.path,
      fileName: name,
      title: 'Tax pack · FY ${pack.fyLabel}',
      rangeLabel: 'FY ${pack.fyLabel} (1 Apr – 31 Mar)',
      mimeType: format == TaxPackFormat.pdf
          ? 'application/pdf'
          : 'text/csv',
      entryCount: pack.totalCount,
    );
  }
}

String _csvCell(String value) {
  if (value.contains(',') ||
      value.contains('"') ||
      value.contains('\n') ||
      value.contains('\r')) {
    return '"${value.replaceAll('"', '""')}"';
  }
  return value;
}

final _navy = PdfColor.fromInt(0xFF232946);
final _primary = PdfColor.fromInt(0xFF5B63F3);
final _green = PdfColor.fromInt(0xFF2E9E6B);
final _muted = PdfColor.fromInt(0xFF6B7280);
final _line = PdfColor.fromInt(0xFFE5E7EB);
final _panel = PdfColor.fromInt(0xFFF6F7FB);

class _TaxPackPdf {
  final TaxPackData pack;
  final pw.Font regular;
  final pw.Font bold;

  _TaxPackPdf({
    required this.pack,
    required this.regular,
    required this.bold,
  });

  Future<Uint8List> build() async {
    final doc = pw.Document(
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
      title: 'Dhan Diary — Tax pack FY ${pack.fyLabel}',
      author: 'Dhan Diary',
      creator: 'Dhan Diary (offline)',
    );

    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(36, 34, 36, 36),
      footer: (context) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 10),
        decoration: pw.BoxDecoration(
          border: pw.Border(top: pw.BorderSide(color: _line, width: 0.6)),
        ),
        padding: const pw.EdgeInsets.only(top: 6),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'Made offline with Dhan Diary · informational only, confirm with your CA',
              style: pw.TextStyle(font: regular, fontSize: 7, color: _muted),
            ),
            pw.Text(
              'Page ${context.pageNumber} of ${context.pagesCount}',
              style: pw.TextStyle(font: regular, fontSize: 7, color: _muted),
            ),
          ],
        ),
      ),
      build: (context) => [
        _header(),
        pw.SizedBox(height: 16),
        _summaryRow(),
        pw.SizedBox(height: 14),
        _sectionTitle('Deductions by section'),
        _sectionTable(),
        pw.SizedBox(height: 14),
        _sectionTitle('Contributions'),
        ..._contributionBlocks(),
        pw.SizedBox(height: 12),
        _disclaimer(),
      ],
    ));

    return doc.save();
  }

  pw.Widget _header() {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'Dhan Diary',
                  style: pw.TextStyle(
                    font: bold,
                    fontSize: 15,
                    color: _navy,
                    letterSpacing: -0.3,
                  ),
                ),
                pw.SizedBox(height: 1),
                pw.Text(
                  'PERSONAL FINANCE · INDIA',
                  style: pw.TextStyle(
                    font: bold,
                    fontSize: 6.5,
                    color: _muted,
                    letterSpacing: 1.2,
                  ),
                ),
              ],
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(
                  'Generated ${AppDate.fmtDate(pack.generatedAt)}, '
                  '${_timeLabel(pack.generatedAt)}',
                  style: pw.TextStyle(font: regular, fontSize: 7.5, color: _muted),
                ),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 18),
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: pw.BoxDecoration(
            color: _navy,
            borderRadius: pw.BorderRadius.circular(6),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'Tax pack · FY ${pack.fyLabel}',
                style: pw.TextStyle(
                  font: bold,
                  fontSize: 20,
                  color: PdfColors.white,
                  letterSpacing: -0.4,
                ),
              ),
              pw.SizedBox(height: 3),
              pw.Text(
                '1 April ${pack.fyStartYear} – 31 March ${pack.fyStartYear + 1}',
                style: pw.TextStyle(
                  font: regular,
                  fontSize: 9,
                  color: PdfColor.fromInt(0xFFC7CCE8),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  pw.Widget _summaryRow() {
    return pw.Row(
      children: [
        _stat('Contributed', Money.inr(pack.totalContributedMinor), _primary),
        pw.SizedBox(width: 7),
        _stat('Claimable', Money.inr(pack.totalClaimedMinor), _green),
        pw.SizedBox(width: 7),
        _stat('Head-room left',
            Money.inr(pack.totalLimitMinor - pack.totalClaimedMinor), _muted),
        pw.SizedBox(width: 7),
        _stat('Entries', '${pack.totalCount}',
            pack.totalCount > 0 ? _navy : _muted),
      ],
    );
  }

  pw.Widget _stat(String label, String value, PdfColor color) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.all(10),
        decoration: pw.BoxDecoration(
          color: _panel,
          borderRadius: pw.BorderRadius.circular(5),
          border: pw.Border.all(color: _line, width: 0.5),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              label.toUpperCase(),
              style: pw.TextStyle(
                font: bold,
                fontSize: 6.8,
                color: _muted,
                letterSpacing: 0.8,
              ),
            ),
            pw.SizedBox(height: 3),
            pw.Text(
              value,
              style: pw.TextStyle(font: bold, fontSize: 12.5, color: color),
            ),
          ],
        ),
      ),
    );
  }

  pw.Widget _sectionTable() {
    return _table(
      headers: const [
        'Section',
        'Contributed',
        'Claimable',
        'Limit',
        'Head-room',
      ],
      data: [
        for (final s in pack.sections)
          [
            '${s.section.label} · ${s.section.title}',
            Money.inr(s.contributedMinor),
            Money.inr(s.claimedMinor),
            Money.inr(s.limitMinor),
            Money.inr(s.remainingMinor),
          ],
      ],
      widths: {
        0: const pw.FlexColumnWidth(2.8),
        1: const pw.FlexColumnWidth(1.4),
        2: const pw.FlexColumnWidth(1.4),
        3: const pw.FlexColumnWidth(1.3),
        4: const pw.FlexColumnWidth(1.3),
      },
      alignments: {
        1: pw.Alignment.centerRight,
        2: pw.Alignment.centerRight,
        3: pw.Alignment.centerRight,
        4: pw.Alignment.centerRight,
      },
    );
  }

  List<pw.Widget> _contributionBlocks() {
    final blocks = <pw.Widget>[];
    for (final s in pack.sections) {
      if (s.contributions.isEmpty) continue;
      blocks.add(pw.Padding(
        padding: const pw.EdgeInsets.only(top: 8, bottom: 4),
        child: pw.Text(
          '${s.section.label} — ${s.section.title} '
          '(${s.isOverLimit ? 'over cap' : '${(s.utilization * 100).round()}% of cap'})',
          style: pw.TextStyle(font: bold, fontSize: 8.5, color: _navy),
        ),
      ));
      blocks.add(_table(
        headers: const ['Item', 'Amount', 'Count'],
        data: [
          for (final c in s.contributions)
            [c.label, Money.inr(c.amountMinor), '${c.count}'],
        ],
        widths: {
          0: const pw.FlexColumnWidth(3),
          1: const pw.FlexColumnWidth(1.4),
          2: const pw.FlexColumnWidth(0.8),
        },
        alignments: {
          1: pw.Alignment.centerRight,
          2: pw.Alignment.centerRight,
        },
      ));
    }
    if (blocks.isEmpty) {
      blocks.add(pw.Text(
        'No tax-saving transactions were found for this financial year.',
        style: pw.TextStyle(font: regular, fontSize: 8.5, color: _muted),
      ));
    }
    return blocks;
  }

  pw.Widget _disclaimer() {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: _panel,
        borderRadius: pw.BorderRadius.circular(5),
        border: pw.Border.all(color: _line, width: 0.5),
      ),
      child: pw.Text(
        'This tax pack is an informational rollup of transactions you '
        'categorised as tax-saving in Dhan Diary. It is not a tax return or '
        'investment proof. Deduction limits and eligibility change with the '
        'tax regime — confirm with your CA before filing.',
        style: pw.TextStyle(font: regular, fontSize: 7.5, color: _muted),
      ),
    );
  }

  pw.Widget _sectionTitle(String text) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(top: 16, bottom: 6),
      child: pw.Text(
        text.toUpperCase(),
        style: pw.TextStyle(
          font: bold,
          fontSize: 7.5,
          color: _muted,
          letterSpacing: 1.1,
        ),
      ),
    );
  }

  pw.Widget _table({
    required List<String> headers,
    required List<List<String>> data,
    required Map<int, pw.TableColumnWidth> widths,
    Map<int, pw.AlignmentGeometry> alignments = const {},
  }) {
    return pw.TableHelper.fromTextArray(
      headers: headers,
      data: data,
      columnWidths: widths,
      headerCount: 1,
      headerStyle:
          pw.TextStyle(font: bold, fontSize: 7.8, color: PdfColors.white),
      headerDecoration: pw.BoxDecoration(color: _navy),
      headerAlignment: pw.Alignment.centerLeft,
      headerAlignments: alignments,
      cellStyle: pw.TextStyle(font: regular, fontSize: 8.2, color: _navy),
      cellAlignment: pw.Alignment.centerLeft,
      cellAlignments: alignments,
      cellPadding:
          const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4.5),
      headerPadding:
          const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5.5),
      oddRowDecoration: pw.BoxDecoration(color: _panel),
      border: pw.TableBorder(
        horizontalInside: pw.BorderSide(color: _line, width: 0.5),
      ),
    );
  }

  String _timeLabel(DateTime d) {
    final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final minute = d.minute.toString().padLeft(2, '0');
    return '$hour:$minute ${d.hour < 12 ? 'AM' : 'PM'}';
  }
}