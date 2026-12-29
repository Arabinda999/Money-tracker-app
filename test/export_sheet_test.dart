import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dhan_diary/data/db/app_database.dart';
import 'package:dhan_diary/data/repositories/transaction_repository.dart';
import 'package:dhan_diary/features/reports/export_service.dart';
import 'package:dhan_diary/features/reports/export_sheet.dart';
import 'package:dhan_diary/features/reports/reports_providers.dart';

import 'db_helper.dart';

/// Returns a canned [ExportResult] and records the request it was asked for.
class _FakeExportService implements ReportExportService {
  @override
  final AppDatabase db;
  @override
  final TransactionRepository repo;
  final ExportResult result;
  final Object? error;
  ExportRequest? lastRequest;

  _FakeExportService(this.db, this.repo, this.result, {this.error});

  @override
  Future<ExportResult> export(ExportRequest request, {DateTime? now}) async {
    lastRequest = request;
    final failure = error;
    if (failure != null) throw failure;
    return result;
  }
}

/// Bug 5 (Option B): the export sheet must surface the built file (path +
/// result card) and offer both Share and a user-chosen Save-to-device (SAF),
/// with copy that says "Excel" means CSV with a UTF-8 BOM — not .xlsx.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late Directory tempDir;
  late String resultPath;

  setUp(() async {
    db = createTestDb();
    // Real file I/O happens here, outside the widget-test fake-async zone.
    tempDir = await Directory.systemTemp.createTemp('export_sheet_test');
    resultPath = '${tempDir.path}${Platform.pathSeparator}report.pdf';
    await File(resultPath).writeAsBytes([1, 2, 3]);
  });

  tearDown(() async {
    await db.close();
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  Future<_FakeExportService> pumpSheet(
    WidgetTester tester, {
    Object? error,
  }) async {
    final result = ExportResult(
      path: resultPath,
      fileName: 'arabinda-money-2026-12.pdf',
      title: 'Monthly report',
      rangeLabel: '1 – 31 Dec 2026',
      mimeType: 'application/pdf',
      rowCount: 3,
    );
    final fake = _FakeExportService(
      db,
      TransactionRepository(db),
      result,
      error: error,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [reportExportServiceProvider.overrideWithValue(fake)],
        child: MaterialApp(
          home: Scaffold(
            body: ExportSheet(
              month: DateTime(2026, 12, 1),
              year: 2026,
              initialRange: ExportRangeKind.month,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return fake;
  }

  testWidgets('builds the file, then shows a result card with path and actions',
      (tester) async {
    final fake = await pumpSheet(tester);

    // Before exporting there is no result card and no path shown.
    expect(find.byKey(const ValueKey('export-result-card')), findsNothing);
    expect(find.text('Export PDF'), findsOneWidget);
    expect(
      find.textContaining('Share it, or save it to a folder'),
      findsOneWidget,
    );
    expect(find.text('Save to device'), findsNothing);

    await tester.tap(find.text('Export PDF'));
    await tester.pumpAndSettle();

    expect(fake.lastRequest?.format, ExportFormat.pdf);
    expect(fake.lastRequest?.range, ExportRangeKind.month);

    // Result card: row count, file name, SelectableText path and both actions.
    expect(find.byKey(const ValueKey('export-result-card')), findsOneWidget);
    expect(find.text('Monthly report ready'), findsOneWidget);
    expect(find.text('3 rows · arabinda-money-2026-12.pdf'), findsOneWidget);
    expect(find.text(fake.result.path), findsOneWidget);
    expect(
      find.textContaining('Temporary copy in app storage'),
      findsOneWidget,
    );
    expect(find.text('Share'), findsOneWidget);
    expect(find.text('Save to device'), findsOneWidget);
    expect(find.text('Rebuild PDF'), findsOneWidget);
  });

  testWidgets('CSV copy is explicit: UTF-8 BOM Excel CSV, no .xlsx writer',
      (tester) async {
    await pumpSheet(tester);

    await tester.tap(find.text('CSV'));
    await tester.pumpAndSettle();

    expect(find.text('Export CSV'), findsOneWidget);
    expect(
      find.text('Excel-compatible CSV (UTF-8 BOM, not .xlsx)'),
      findsOneWidget,
    );
    expect(find.textContaining('No .xlsx writer'), findsOneWidget);
    expect(find.textContaining('UTF-8 BOM so Excel shows ₹'), findsOneWidget);
  });

  testWidgets('changing the format clears a stale result card', (tester) async {
    await pumpSheet(tester);

    await tester.tap(find.text('Export PDF'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('export-result-card')), findsOneWidget);

    await tester.tap(find.text('CSV'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('export-result-card')), findsNothing);
    expect(find.text('Export CSV'), findsOneWidget);
    expect(find.text('Rebuild PDF'), findsNothing);
  });

  testWidgets('an export failure shows the error inline and in a snackbar',
      (tester) async {
    await pumpSheet(tester, error: StateError('disk full'));

    await tester.tap(find.text('Export PDF'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('export-result-card')), findsNothing);
    expect(find.textContaining('Export failed:'), findsOneWidget);
    expect(find.text('Export PDF'), findsOneWidget);
  });
}
