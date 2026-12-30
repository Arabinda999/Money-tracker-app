import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dhan_diary/data/db/app_database.dart';
import 'package:dhan_diary/data/db/db.dart';
import 'package:dhan_diary/data/providers.dart';
import 'package:dhan_diary/data/repositories/repositories.dart';
import 'package:dhan_diary/domain/models/enums.dart';
import 'package:dhan_diary/features/doc_import/doc_models.dart';
import 'package:dhan_diary/features/doc_import/doc_scan_sheet.dart';
import 'package:dhan_diary/features/loans/loan_scan_create_flow.dart';

import 'db_helper.dart';

/// Widget-level tests for the scan-to-create completion handler: Confirm &
/// Save creates + offers Undo, duplicates are rejected with a message, and
/// "Edit in form" only prefills the editor.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late LoanRepository repo;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = createTestDb();
    await seedBasic(db);
    repo = LoanRepository(db);
  });

  tearDown(() => db.close());

  LoanDraft draft({String lender = 'Poonawalla Fincorp Ltd'}) => LoanDraft(
        lender: lender,
        type: LoanType.personal,
        principalMinor: 10000000,
        annualRatePct: 12.5,
        rateKind: RateKind.reducing,
        tenureMonths: 24,
        dueDay: 5,
        firstEmiDate: DateTime(2026, 12, 5),
      );

  DocumentImportOutcome outcome({
    bool editInForm = false,
    LoanDraft? loan,
    bool includeLoan = true,
  }) {
    final l = includeLoan ? (loan ?? draft()) : null;
    return DocumentImportOutcome(
      result: ExtractionResult(
        kind: DocKind.loanSanction,
        rawText: 'synthetic sanction letter',
        fields: const {},
        loan: l,
      ),
      loan: l,
      editInForm: editInForm,
    );
  }

  Future<BuildContext> pumpHost(WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final prefs = await SharedPreferences.getInstance();
    late BuildContext captured;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        dbProvider.overrideWithValue(db),
        prefsProvider.overrideWithValue(prefs),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              captured = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    ));
    return captured;
  }

  Future<void> deliver(
    WidgetTester tester,
    BuildContext context,
    DocumentImportOutcome o,
  ) async {
    await handleLoanScanOutcome(context, o);
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
  }

  testWidgets('Confirm & Save creates the loan, then Undo removes it',
      (tester) async {
    final context = await pumpHost(tester);
    await deliver(tester, context, outcome());

    expect(await repo.loansOnce(), hasLength(1));
    final loan = (await repo.loansOnce()).single;
    expect(loan.name, 'Poonawalla Fincorp Ltd');
    expect(loan.emiMinor, greaterThan(0));
    final rows = await repo.installmentsOnce(loan.id);
    expect(rows, hasLength(24));
    expect(rows.first.dueDate, '2026-12-05');

    expect(find.text('Loan added'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    expect(await repo.loansOnce(), isEmpty);
    expect(await db.select(db.loans).get(), isEmpty);
    expect(await db.select(db.loanInstallments).get(), isEmpty);
    expect(find.text('Loan removed'), findsOneWidget);

    await tester.pump(const Duration(seconds: 9));
  });

  testWidgets('a duplicate scan is rejected with a message and no new loan',
      (tester) async {
    final context = await pumpHost(tester);
    await deliver(tester, context, outcome());
    expect(await repo.loansOnce(), hasLength(1));

    await deliver(tester, context, outcome());

    expect(await repo.loansOnce(), hasLength(1));
    expect(find.textContaining('already exists'), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
  });

  testWidgets('an invalid draft reports a validation message', (tester) async {
    final context = await pumpHost(tester);
    await deliver(tester, context, outcome(loan: draft(lender: '  ')));

    expect(await repo.loansOnce(), isEmpty);
    expect(find.textContaining('Lender name is required'), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
  });

  testWidgets('a scan without a loan draft is ignored', (tester) async {
    final context = await pumpHost(tester);
    await deliver(tester, context, outcome(includeLoan: false));

    expect(await repo.loansOnce(), isEmpty);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('Edit in form opens the prefilled editor without creating',
      (tester) async {
    final context = await pumpHost(tester);
    // The handler awaits the editor sheet closing, so do not await it here.
    final pending = handleLoanScanOutcome(context, outcome(editInForm: true));

    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(
      find.widgetWithText(TextField, 'Poonawalla Fincorp Ltd'),
      findsOneWidget,
    );
    expect(await repo.loansOnce(), isEmpty);

    // Saving from the prefilled form creates the loan.
    await tester.ensureVisible(find.byKey(const Key('loan-editor-save')));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('loan-editor-save')));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(await repo.loansOnce(), hasLength(1));
    await pending;

    await tester.pump(const Duration(seconds: 9));
  });
}
