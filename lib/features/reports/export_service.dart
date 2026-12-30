import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/formatting/app_date.dart';
import '../../core/formatting/money.dart';
import '../../data/db/app_database.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../domain/models/enums.dart';
import '../../domain/models/report_math.dart';

enum ExportFormat { csv, pdf, backup }

enum ExportRangeKind { month, year, all }

/// What the user picked in the export sheet.
class ExportRequest {
  final ExportFormat format;
  final ExportRangeKind range;

  /// Month for [ExportRangeKind.month] (any day in it is fine).
  final DateTime anchorMonth;

  /// Year for [ExportRangeKind.year].
  final int anchorYear;

  const ExportRequest({
    required this.format,
    required this.range,
    required this.anchorMonth,
    required this.anchorYear,
  });
}

class ExportResult {
  final String path;
  final String fileName;
  final String title;
  final String rangeLabel;
  final String mimeType;
  final int rowCount;
  const ExportResult({
    required this.path,
    required this.fileName,
    required this.title,
    required this.rangeLabel,
    required this.mimeType,
    required this.rowCount,
  });
}

class ReportExportService {
  final AppDatabase db;
  final TransactionRepository repo;
  ReportExportService(this.db, this.repo);

  Future<ExportResult> export(ExportRequest request, {DateTime? now}) async {
    if (request.format == ExportFormat.backup) {
      // Backup export path
      final backupService = ref.read(backupServiceProvider);
      final backupExportService = ref.read(backupExportServiceProvider);
      final filePath = await backupExportService.createBackupFile();
      final file = File(filePath);
      final now = DateTime.now();
      return ExportResult(
        path: file.path,
        fileName: file.path.split('/').last,
        title: 'Backup file',
        rangeLabel: 'Complete backup',
        mimeType: 'application/octet-stream',
        rowCount: 0, // Backup doesn't show transaction count
      );
    }

    // Normal CSV/PDF export
    final at = now ?? DateTime.now();
    final resolved = request.format == ExportFormat.backup ? null : _resolveRange(request, at);
    final rows = resolved.start == null
        ? await repo.allRows()
        : await repo.inRange(resolved.startKey!, resolved.endKey!);
    final profile = await (db.select(db.profiles)).getSingleOrNull();

    final Uint8List bytes;
    if (request.format == ExportFormat.csv) {
      final accounts = await (db.select(db.accounts)).get();
      final csv = buildTransactionsCsv(
        rows,
        {for (final a in accounts) a.id: a.name},
      );
      bytes = Uint8List.fromList(utf8.encode(csv));
    } else {
      bytes = await buildPdfBytes(
        request: request,
        rows: rows,
        profileName: profile?.name ?? '',
        generatedAt: at,
      );
    }

    final dir = await getTemporaryDirectory();
    final exportDir = Directory('${dir.path}${Platform.pathSeparator}exports');
    if (!await exportDir.exists()) {
      await exportDir.create(recursive: true);
    }
    final name = '${resolved.slug}.${request.format.name}';
    final file = File('${exportDir.path}${Platform.pathSeparator}$name');
    await file.writeAsBytes(bytes, flush: true);

    return ExportResult(
      path: file.path,
      fileName: name,
      title: resolved.title,
      rangeLabel: resolved.rangeLabel,
      mimeType: request.format == ExportFormat.csv
          ? 'text/csv'
          : 'application/pdf',
      rowCount: rows.length,
    );
  }
}

class _ResolvedRange {
  final DateTime? start;
  final DateTime? end;
  final String? startKey;
  final String? endKey;
  final String title;
  final String rangeLabel;
  final String slug;
  const _ResolvedRange({
    required this.start,
    required this.end,
    required this.startKey,
    required this.endKey,
    required this.title,
    required this.rangeLabel,
    required this.slug,
  });
}

_ResolvedRange _resolveRange(ExportRequest request, DateTime now) {
  switch (request.range) {
    case ExportRangeKind.month:
      final start = monthStart(request.anchorMonth);
      final end = AppDate.addMonths(start, 1);
      return _ResolvedRange(
        start: start,
        end: end,
        startKey: AppDate.dateKey(start),
        endKey: AppDate.dateKey(end),
        title: 'Monthly report',
        rangeLabel:
            '${AppDate.fmtDate(start)} – ${AppDate.fmtDate(end.subtract(const Duration(days: 1)))}',
        slug: 'arabinda-money-${start.year}-${start.month.toString().padLeft(2, '0')}',
      );
    case ExportRangeKind.year:
      final start = DateTime(request.anchorYear, 1, 1);
      final end = DateTime(request.anchorYear + 1, 1, 1);
      return _ResolvedRange(
        start: start,
        end: end,
        startKey: AppDate.dateKey(start),
        endKey: AppDate.dateKey(end),
        title: 'Yearly report',
        rangeLabel: '1 Jan – 31 Dec ${request.anchorYear}',
        slug: 'arabinda-money-${request.anchorYear}',
      );
    case ExportRangeKind.all:
      return _ResolvedRange(
        start: null,
        end: null,
        startKey: null,
        endKey: null,
        title: 'All-time report',
        rangeLabel: 'Everything up to ${AppDate.fmtDate(now)}',
        slug: 'arabinda-money-all-${AppDate.dateKey(now)}',
      );
  }
}

// ---------------------------------------------------------------------------
// CSV
// ---------------------------------------------------------------------------

/// A spreadsheet-ready CSV (UTF-8 BOM so Excel shows ₹ symbols and emoji).
String buildTransactionsCsv(
  List<TxWithRefs> rows,
  Map<int, String> accountNames,
) {
  final sorted = [...rows]..sort((a, b) {
      final byDate = a.tx.dateKey.compareTo(b.tx.dateKey);
      if (byDate != 0) return byDate;
      return a.tx.occurredAt.compareTo(b.tx.occurredAt);
    });

  final buffer = StringBuffer('\uFEFF');
  buffer.writeln([
    'Date',
    'Type',
    'Category',
    'Account',
    'To account',
    'Amount (INR)',
    'Currency',
    'Note',
    'Merchant',
  ].map(_csvCell).join(','));

  for (final row in sorted) {
    final tx = row.tx;
    buffer.writeln([
      tx.dateKey,
      switch (tx.kind) {
        TxKind.expense => 'Expense',
        TxKind.income => 'Income',
        TxKind.transfer => 'Transfer',
      },
      tx.kind == TxKind.transfer ? '' : (row.category?.name ?? ''),
      accountNames[tx.accountId] ?? '',
      tx.toAccountId == null ? '' : (accountNames[tx.toAccountId] ?? ''),
      (tx.amountMinor / Money.paisePerRupee).toStringAsFixed(2),
      tx.currency,
      tx.note ?? '',
      tx.merchant ?? '',
    ].map(_csvCell).join(','));
  }
  return buffer.toString();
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

// ---------------------------------------------------------------------------
// PDF
// ---------------------------------------------------------------------------

/// Builds a shareable A4 PDF. Pure enough to unit-test (assets come from the
/// bundle), and always uses real amounts — privacy mode is screen-only.
Future<Uint8List> buildPdfBytes({
  required ExportRequest request,
  required List<TxWithRefs> rows,
  required String profileName,
  required DateTime generatedAt,
}) async {
  final regularData = await rootBundle.load('assets/fonts/NotoSans-Regular.ttf');
  final boldData = await rootBundle.load('assets/fonts/NotoSans-Bold.ttf');
  final regular = pw.Font.ttf(regularData);
  final bold = pw.Font.ttf(boldData);
  final report = _PdfReport(
    request: request,
    rows: rows,
    profileName: profileName,
    generatedAt: generatedAt,
    regular: regular,
    bold: bold,
  );
  return report.build();
}

final _navy = PdfColor.fromInt(0xFF232946);
final _primary = PdfColor.fromInt(0xFF5B63F3);
final _green = PdfColor.fromInt(0xFF2E9E6B);
final _red = PdfColor.fromInt(0xFFE5484D);
final _muted = PdfColor.fromInt(0xFF6B7280);
final _line = PdfColor.fromInt(0xFFE5E7EB);
final _panel = PdfColor.fromInt(0xFFF6F7FB);

class _PdfReport {
  final ExportRequest request;
  final List<TxWithRefs> rows;
  final String profileName;
  final DateTime generatedAt;
  final pw.Font regular;
  final pw.Font bold;

  _PdfReport({
    required this.request,
    required this.rows,
    required this.profileName,
    required this.generatedAt,
    required this.regular,
    required this.bold,
  });

  late final _ResolvedRange _range = _resolveRange(request, generatedAt);
  late final MonthReport? _month = request.range == ExportRangeKind.month
      ? buildMonthReport(rows, request.anchorMonth, now: generatedAt)
      : null;
  late final YearReport? _year = request.range == ExportRangeKind.year
      ? buildYearReport(rows, request.anchorYear, now: generatedAt)
      : null;
  late final AllTimeReport? _all = request.range == ExportRangeKind.all
      ? buildAllTimeReport(rows)
      : null;

  int get _income =>
      _month?.incomeMinor ?? _year?.incomeMinor ?? _all?.incomeMinor ?? 0;
  int get _spent =>
      _month?.spentMinor ?? _year?.spentMinor ?? _all?.spentMinor ?? 0;
  int get _saved => _income - _spent;
  int get _txCount => _month?.txCount ?? _year?.txCount ?? _all?.txCount ?? 0;
  List<ReportCategory> get _categories =>
      _month?.byCategory ?? _year?.byCategory ?? _all?.byCategory ?? const [];
  List<MerchantSpend> get _merchants =>
      _month?.merchants ?? _year?.merchants ?? _all?.merchants ?? const [];

  Future<Uint8List> build() async {
    final doc = pw.Document(
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
      title: 'Dhan Diary — ${_range.title}',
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
              'Made offline with Dhan Diary · amounts in INR (₹)',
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
        pw.SizedBox(height: 6),
        pw.Text(
          _contextLine(),
          style: pw.TextStyle(font: regular, fontSize: 8.5, color: _muted),
        ),
        ..._modeSections(),
        if (_categories.isNotEmpty) ...[
          _sectionTitle('Where the money went'),
          _categoryTable(),
        ],
        if (_merchants.isNotEmpty) ...[
          _sectionTitle('Top merchants & notes'),
          _merchantTable(),
        ],
        if (request.range == ExportRangeKind.month && _month!.hasData) ...[
          _sectionTitle('Highlights'),
          _highlights(),
        ],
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
                      letterSpacing: -0.3),
                ),
                pw.SizedBox(height: 1),
                pw.Text(
                  'PERSONAL FINANCE · INDIA',
                  style: pw.TextStyle(
                      font: bold,
                      fontSize: 6.5,
                      color: _muted,
                      letterSpacing: 1.2),
                ),
              ],
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(
                  profileName,
                  style: pw.TextStyle(font: bold, fontSize: 9, color: _navy),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  'Generated ${AppDate.fmtDate(generatedAt)}, ${_timeLabel(generatedAt)}',
                  style:
                      pw.TextStyle(font: regular, fontSize: 7.5, color: _muted),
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
                _range.title,
                style: pw.TextStyle(
                    font: bold,
                    fontSize: 20,
                    color: PdfColors.white,
                    letterSpacing: -0.4),
              ),
              pw.SizedBox(height: 3),
              pw.Text(
                _range.rangeLabel,
                style: pw.TextStyle(
                    font: regular,
                    fontSize: 9,
                    color: PdfColor.fromInt(0xFFC7CCE8)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  pw.Widget _summaryRow() {
    final rate = _income > 0 ? (_saved / _income * 100).round() : null;
    return pw.Row(
      children: [
        _stat('Income', Money.inr(_income), _green),
        pw.SizedBox(width: 7),
        _stat('Spent', Money.inr(_spent), _red),
        pw.SizedBox(width: 7),
        _stat('Saved', Money.inr(_saved), _saved >= 0 ? _green : _red),
        pw.SizedBox(width: 7),
        _stat(rate == null ? 'Transactions' : 'Savings rate',
            rate == null ? '$_txCount' : '$rate%', _primary),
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
                  letterSpacing: 0.8),
            ),
            pw.SizedBox(height: 3),
            pw.Text(
              value,
              style:
                  pw.TextStyle(font: bold, fontSize: 12.5, color: color),
            ),
          ],
        ),
      ),
    );
  }

  String _contextLine() {
    final month = _month;
    final year = _year;
    final all = _all;
    if (!(month?.hasData ?? year?.hasData ?? all?.hasData ?? false)) {
      return 'No transactions in this period.';
    }
    final parts = <String>['$_txCount transactions'];
    if (month != null) {
      parts.add('daily average ${Money.inr(month.avgPerDayMinor)}');
      parts.add('${month.activeDays} active '
          '${month.activeDays == 1 ? 'day' : 'days'}');
    } else if (year != null) {
      parts.add('${year.activeMonths} active months');
      final bestMonth = year.bestMonth;
      if (bestMonth != null) {
        parts.add('best month ${AppDate.monthsShort[bestMonth - 1]}');
      }
    } else if (all != null) {
      parts.add('${all.months.length} active months');
      final first = all.firstDateKey;
      final last = all.lastDateKey;
      if (first != null && last != null) {
        parts.add(
            'from ${AppDate.keyToShort(first)} ${first.substring(0, 4)} '
            'to ${AppDate.keyToShort(last)} ${last.substring(0, 4)}');
      }
    }
    return parts.join('  ·  ');
  }

  List<pw.Widget> _modeSections() {
    if (_year != null) {
      return [
        _sectionTitle('Month by month'),
        _monthTable(),
      ];
    }
    if (_all != null) {
      return [
        _sectionTitle('Month by month'),
        _monthTable(),
      ];
    }
    return [];
  }

  pw.Widget _monthTable() {
    final year = _year;
    if (year != null) {
      return _table(
        headers: const ['Month', 'Income', 'Spent', 'Saved', 'Txns'],
        data: [
          for (final s in year.months)
            [
              AppDate.monthsLong[s.month - 1],
              Money.inr(s.incomeMinor),
              Money.inr(s.spentMinor),
              Money.inr(s.savedMinor),
              '${s.txCount}',
            ],
        ],
        widths: {
          0: const pw.FlexColumnWidth(2.2),
          1: const pw.FlexColumnWidth(1.5),
          2: const pw.FlexColumnWidth(1.5),
          3: const pw.FlexColumnWidth(1.5),
          4: const pw.FlexColumnWidth(0.8),
        },
        alignments: {
          1: pw.Alignment.centerRight,
          2: pw.Alignment.centerRight,
          3: pw.Alignment.centerRight,
          4: pw.Alignment.centerRight,
        },
      );
    }

    final all = _all!;
    return _table(
      headers: const ['Month', 'Income', 'Spent', 'Saved', 'Txns'],
      data: [
        for (final m in all.months.reversed)
          [
            AppDate.fmtMonthYear(m.month),
            Money.inr(m.incomeMinor),
            Money.inr(m.spentMinor),
            Money.inr(m.incomeMinor - m.spentMinor),
            '${m.count}',
          ],
      ],
      widths: {
        0: const pw.FlexColumnWidth(2.2),
        1: const pw.FlexColumnWidth(1.5),
        2: const pw.FlexColumnWidth(1.5),
        3: const pw.FlexColumnWidth(1.5),
        4: const pw.FlexColumnWidth(0.8),
      },
      alignments: {
        1: pw.Alignment.centerRight,
        2: pw.Alignment.centerRight,
        3: pw.Alignment.centerRight,
        4: pw.Alignment.centerRight,
      },
    );
  }

  pw.Widget _categoryTable() {
    final total = _spent == 0 ? 1 : _spent;
    return _table(
      headers: ['Category', 'Spent', 'Share'],
      data: [
        for (final c in _categories)
          [
            c.name,
            Money.inr(c.totalMinor),
            '${(c.totalMinor / total * 100).round()}%',
          ],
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
    );
  }

  pw.Widget _merchantTable() {
    return _table(
      headers: ['Merchant / note', 'Visits', 'Spent'],
      data: [
        for (final m in _merchants)
          [m.label, '${m.count}', Money.inr(m.totalMinor)],
      ],
      widths: {
        0: const pw.FlexColumnWidth(3.2),
        1: const pw.FlexColumnWidth(0.8),
        2: const pw.FlexColumnWidth(1.4),
      },
      alignments: {
        1: pw.Alignment.centerRight,
        2: pw.Alignment.centerRight,
      },
    );
  }

  pw.Widget _highlights() {
    final month = _month!;
    final biggest = month.biggest;
    final biggestLabel = biggest == null
        ? '—'
        : '${biggest.tx.note ?? biggest.category?.name ?? 'Expense'} · '
            '${Money.inr(biggest.tx.amountMinor)}';
    final busiestKey = month.busiestDayKey;
    final busiest = busiestKey == null
        ? '—'
        : '${AppDate.fmtDate(AppDate.parseKey(busiestKey))} · '
            '${Money.inr(month.busiestMinor)}';
    return pw.Row(
      children: [
        _highlight('Biggest expense', biggestLabel),
        pw.SizedBox(width: 7),
        _highlight('Busiest day', busiest),
        pw.SizedBox(width: 7),
        _highlight('Daily average', Money.inr(month.avgPerDayMinor)),
      ],
    );
  }

  pw.Widget _highlight(String label, String value) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.all(8),
        decoration: pw.BoxDecoration(
          color: _panel,
          borderRadius: pw.BorderRadius.circular(5),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              label.toUpperCase(),
              style: pw.TextStyle(
                  font: bold,
                  fontSize: 6.3,
                  color: _muted,
                  letterSpacing: 0.6),
            ),
            pw.SizedBox(height: 3),
            pw.Text(
              value,
              style: pw.TextStyle(font: bold, fontSize: 8, color: _navy),
            ),
          ],
        ),
      ),
    );
  }

  pw.Widget _sectionTitle(String text) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(top: 16, bottom: 6),
      child: pw.Text(
        text.toUpperCase(),
        style: pw.TextStyle(
            font: bold, fontSize: 7.5, color: _muted, letterSpacing: 1.1),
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
}

String _timeLabel(DateTime d) {
  final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final minute = d.minute.toString().padLeft(2, '0');
  return '$hour:$minute ${d.hour < 12 ? 'AM' : 'PM'}';
}
