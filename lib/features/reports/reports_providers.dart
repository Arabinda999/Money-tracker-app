import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../data/db/app_database.dart';
import '../../data/db/db.dart';
import '../../data/providers.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../domain/models/report_math.dart';
import 'export_service.dart';

/// Export engine (CSV/PDF + temp-file handling) for the sheet.
final reportExportServiceProvider = Provider<ReportExportService>(
  (ref) => ReportExportService(
    ref.watch(dbProvider),
    ref.watch(transactionRepoProvider),
  ),
);

/// Which report mode is visible in the tab.
enum ReportsView { monthly, yearly }

class ReportsViewController extends Notifier<ReportsView> {
  @override
  ReportsView build() => ReportsView.monthly;

  void select(ReportsView view) => state = view;
}

final reportsViewProvider =
    NotifierProvider<ReportsViewController, ReportsView>(ReportsViewController.new);

/// The month currently shown in the swipe pager.
class ReportsMonthController extends Notifier<DateTime> {
  @override
  DateTime build() => monthStart(DateTime.now());

  void select(DateTime month) => state = monthStart(month);
}

final reportsMonthProvider =
    NotifierProvider<ReportsMonthController, DateTime>(ReportsMonthController.new);

/// The year currently shown in the yearly view.
class ReportsYearController extends Notifier<int> {
  @override
  int build() => DateTime.now().year;

  void select(int year) => state = year;
}

final reportsYearProvider =
    NotifierProvider<ReportsYearController, int>(ReportsYearController.new);

/// Full report for one calendar month, recomputed on any ledger change.
final monthReportProvider =
    StreamProvider.autoDispose.family<MonthReport, DateTime>((ref, month) {
  final db = ref.watch(dbProvider);
  return _monthStream(db, ref, month);
});

Stream<MonthReport> _monthStream(
    AppDatabase db, Ref ref, DateTime month) async* {
  // Capture before awaits — the provider may dispose on page change.
  final repo = ref.read(transactionRepoProvider);
  final start = monthStart(month);

  Future<MonthReport> compute() async {
    final rows = await repo.inRange(
      AppDate.dateKey(start),
      AppDate.dateKey(AppDate.addMonths(start, 1)),
    );
    return buildMonthReport(rows, start, now: DateTime.now());
  }

  yield await compute();
  await for (final _ in db.tableUpdates(
      TableUpdateQuery.onAllTables({db.transactions, db.categories}))) {
    yield await compute();
  }
}

/// Full report for one calendar year.
final yearReportProvider =
    StreamProvider.autoDispose.family<YearReport, int>((ref, year) {
  final db = ref.watch(dbProvider);
  return _yearStream(db, ref, year);
});

Stream<YearReport> _yearStream(AppDatabase db, Ref ref, int year) async* {
  final repo = ref.read(transactionRepoProvider);

  Future<YearReport> compute() async {
    final rows = await repo.inRange('$year-01-01', '${year + 1}-01-01');
    return buildYearReport(rows, year, now: DateTime.now());
  }

  yield await compute();
  await for (final _ in db.tableUpdates(
      TableUpdateQuery.onAllTables({db.transactions, db.categories}))) {
    yield await compute();
  }
}

/// All non-deleted rows for the report search screen (filtered client-side).
final reportSearchRowsProvider = StreamProvider<List<TxWithRefs>>(
  (ref) => ref.watch(transactionRepoProvider).watchFiltered(limit: 20000),
);
