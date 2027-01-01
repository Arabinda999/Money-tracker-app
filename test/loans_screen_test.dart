import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dhan_diary/core/formatting/money.dart';
import 'package:dhan_diary/data/db/app_database.dart';
import 'package:dhan_diary/data/db/db.dart';
import 'package:dhan_diary/data/repositories/repositories.dart';
import 'package:dhan_diary/domain/models/enums.dart';
import 'package:dhan_diary/domain/models/loan_math.dart';
import 'package:dhan_diary/features/doc_import/doc_models.dart';
import 'package:dhan_diary/features/loans/loan_delete_service.dart';
import 'package:dhan_diary/features/loans/loan_detail_screen.dart';
import 'package:dhan_diary/features/loans/loan_editor_sheet.dart';
import 'package:dhan_diary/features/loans/loans_cards_screen.dart';
import 'package:dhan_diary/features/loans/loans_providers.dart';
import 'package:dhan_diary/features/settings/theme_controller.dart';

import 'db_helper.dart';

/// Simulates a storage failure while previewing a delete, so the UI must
/// surface a specific error + diagnostics instead of failing silently.
class _FailingDeleteService extends LoanDeleteService {
  _FailingDeleteService({required super.db, required super.repo});

  @override
  Future<LoanDeletePreview?> preview(int loanId) async {
    throw StateError('simulated disk failure');
  }
}

/// Phase 5 Loans screen: renders the summary header + loan cards from a
/// seeded db, opens the detail schedule, masks in privacy mode, and creates
/// a loan through the editor sheet.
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

  /// ₹1,00,000 @ 12% reducing, 12 months, due on the 5th, from Cash.
  Future<int> seedLoan() => repo.createLoan(
        name: 'HDFC Personal',
        type: LoanType.personal,
        principalMinor: 10000000,
        annualRatePct: 12,
        rateKind: RateKind.reducing,
        tenureMonths: 12,
        startDate: DateTime.now(),
        dueDay: 5,
        accountId: 1,
      );

  Future<void> pumpScreen(
    WidgetTester tester, {
    LoanDeleteService? deleteService,
  }) async {
    tester.view.physicalSize = const Size(420, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        dbProvider.overrideWithValue(db),
        prefsProvider.overrideWithValue(prefs),
        if (deleteService != null)
          loanDeleteServiceProvider.overrideWithValue(deleteService),
      ],
      child: const MaterialApp(home: Scaffold(body: LoansCardsScreen())),
    ));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  }

  /// Expires any auto-dismissing snackbars so no timer leaks into teardown.
  Future<void> clearSnackbars(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 9));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
  }

  /// Finds the trash icon button for the single seeded loan card.
  Finder trashButton() => find.byTooltip('Delete loan');

  testWidgets('renders header and loan card with progress', (tester) async {
    await seedLoan();
    final loan = (await repo.loansOnce()).single;
    await repo.markPaid(loan.id, 1);

    await pumpScreen(tester);

    expect(find.text('Total outstanding'), findsOneWidget);
    expect(find.textContaining('Monthly EMI outflow'), findsOneWidget);
    expect(find.text('1 active loan'), findsOneWidget);
    expect(find.text('HDFC Personal'), findsOneWidget);
    expect(find.textContaining('Personal loan'), findsOneWidget);
    expect(find.textContaining('12% reducing'), findsOneWidget);
    expect(find.textContaining('1/12 paid'), findsOneWidget);
    expect(find.textContaining('Next EMI'), findsOneWidget);
    expect(find.text('Your loans'), findsOneWidget);
    // Phase 6 — cards live on their own tab under the same destination.
    expect(find.text('Your cards'), findsNothing);
    await tester.tap(find.text('Cards'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('Your cards'), findsOneWidget);
    expect(find.textContaining('No cards yet'), findsOneWidget);
    expect(find.text('Your loans'), findsNothing);

    await unmount(tester);
  });

  testWidgets('empty state points to the single FAB, not duplicate CTAs',
      (tester) async {
    await pumpScreen(tester);

    expect(find.text('No loans tracked'), findsOneWidget);
    expect(find.text('No cards yet'), findsNothing);
    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Add loan'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Add credit card'), findsNothing);
    expect(find.text('Add loan'), findsNothing);
    expect(find.text('Add credit card'), findsNothing);
    expect(find.text('Add'), findsNothing);

    await tester.tap(find.text('Cards'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('No cards yet'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('loans and cards tabs each show their empty state with one FAB',
      (tester) async {
    await pumpScreen(tester);

    // Loans are the default tab; cards are never hidden behind an empty list.
    expect(find.text('Your loans'), findsOneWidget);
    expect(find.text('Your cards'), findsNothing);
    expect(find.text('No loans tracked'), findsOneWidget);
    expect(find.text('No cards yet'), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byType(FloatingActionButton), findsOneWidget);

    await tester.tap(find.text('Cards'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('Your cards'), findsOneWidget);
    expect(find.text('No cards yet'), findsOneWidget);
    expect(find.text('Your loans'), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byType(FloatingActionButton), findsOneWidget);

    // The FAB is a chooser, not a loan-only shortcut.
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('Scan loan document'), findsOneWidget);
    expect(find.text('Loan'), findsOneWidget);
    expect(find.text('Credit card'), findsOneWidget);
    expect(find.text('Money lent'), findsOneWidget);
    expect(find.text('Money borrowed'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('Loans FAB never opens the expense quick-add sheet',
      (tester) async {
    await pumpScreen(tester);

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    // The FAB opens the loan/card chooser, never the global expense sheet.
    expect(find.text('Loan'), findsOneWidget);
    expect(find.text('Credit card'), findsOneWidget);
    expect(find.byKey(const Key('quick-amount-field')), findsNothing);
    expect(find.byKey(const Key('quick-step-scroll-fade')), findsNothing);
    expect(find.byKey(const Key('save-button')), findsNothing);
    expect(await repo.loansOnce(), isEmpty);

    // Dismissing the chooser leaves the Loans screen as it was — no expense
    // sheet was pushed underneath it.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.byKey(const Key('quick-amount-field')), findsNothing);
    expect(find.text('No loans tracked'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('FAB chooser opens the loan scan sheet', (tester) async {
    await pumpScreen(tester);

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    await tester.tap(find.byKey(const Key('scan-loan-document')));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    expect(find.text('Scan loan sanction letter'), findsOneWidget);

    // Nothing is created until a document is scanned and confirmed.
    expect(await repo.loansOnce(), isEmpty);

    await unmount(tester);
  });

  testWidgets('scanned draft prefills the loan editor for Edit in form',
      (tester) async {
    tester.view.physicalSize = const Size(420, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final prefs = await SharedPreferences.getInstance();
    const draft = LoanDraft(
      lender: 'Poonawalla Fincorp Ltd',
      type: LoanType.personal,
      principalMinor: 10000000,
      annualRatePct: 12.5,
      rateKind: RateKind.reducing,
      tenureMonths: 24,
      dueDay: 5,
      processingFeeMinor: 250000,
      gstMinor: 45000,
      foreclosurePct: 4,
      minPrepayMinor: 500000,
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        dbProvider.overrideWithValue(db),
        prefsProvider.overrideWithValue(prefs),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () =>
                    LoanEditorSheet.show(context, draft: draft),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    expect(find.text('Add loan'), findsWidgets);
    expect(
      find.widgetWithText(TextField, 'Poonawalla Fincorp Ltd'),
      findsOneWidget,
    );
    expect(find.widgetWithText(TextField, '100000'), findsOneWidget);
    expect(find.widgetWithText(TextField, '12.5'), findsOneWidget);
    expect(find.widgetWithText(TextField, '24'), findsOneWidget);

    // The prefilled form still has to be saved explicitly.
    expect(await repo.loansOnce(), isEmpty);
    await tester.tap(find.byKey(const Key('loan-editor-save')));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(await repo.loansOnce(), hasLength(1));

    await unmount(tester);
  });

  testWidgets('Add credit card flow creates a card and a card account',
      (tester) async {
    await pumpScreen(tester);
    // Switch to the Cards tab so the new row is visible after saving.
    await tester.tap(find.text('Cards'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    await tester.tap(find.text('Credit card'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    await tester.enterText(
        find.widgetWithText(TextField, 'Card name'), 'HDFC Millennia');
    await tester.enterText(
        find.widgetWithText(TextField, 'Last 4'), '1234');
    await tester.enterText(find.widgetWithText(TextField, 'Bank'), 'HDFC Bank');
    await tester.enterText(
        find.widgetWithText(TextField, 'Credit limit'), '100000');
    await tester.pumpAndSettle(const Duration(milliseconds: 200));

    await tester.ensureVisible(find.byKey(const Key('card-editor-save')));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('card-editor-save')));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    expect(find.text('Card added'), findsOneWidget);
    expect(find.text('HDFC Millennia'), findsOneWidget);
    expect(find.text('No cards yet'), findsNothing);

    // The editor created a card-type account, which is exactly what the
    // Quick Add account picker lists.
    final accounts = await db.select(db.accounts).get();
    final cardAccounts = accounts.where((a) => a.type == AccountType.card);
    expect(cardAccounts, hasLength(1));
    expect(cardAccounts.single.name, 'HDFC Millennia');

    await clearSnackbars(tester);
    await unmount(tester);
  });

  testWidgets('privacy mode masks every amount', (tester) async {
    await seedLoan();
    final loan = (await repo.loansOnce()).single;
    await repo.markPaid(loan.id, 1);

    await pumpScreen(tester);
    expect(find.text('₹92,115'), findsWidgets); // header + loan card

    final ctx = tester.element(find.byType(LoansCardsScreen));
    ProviderScope.containerOf(ctx)
        .read(themeControllerProvider.notifier)
        .setPrivacy(true);
    await tester.pumpAndSettle(const Duration(milliseconds: 200));

    expect(find.text('₹92,115'), findsNothing);
    expect(find.text('₹••••'), findsWidgets);

    await unmount(tester);
  });

  testWidgets('tapping a card opens the detail schedule', (tester) async {
    await seedLoan();
    final loan = (await repo.loansOnce()).single;
    await repo.markPaid(loan.id, 1);

    await pumpScreen(tester);
    await tester.tap(find.text('HDFC Personal'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    expect(find.byType(LoanDetailScreen), findsOneWidget);
    expect(find.textContaining('Amortization schedule'), findsOneWidget);
    expect(find.text('1/12 paid'), findsOneWidget);
    expect(find.text('EMI #2'), findsOneWidget);
    expect(find.text('Mark paid'), findsOneWidget);
    expect(find.textContaining('Prepay part of the loan'), findsOneWidget);
    expect(find.text('Prepayment applied to EMI #1'), findsNothing);

    // Mark EMI #2 paid from the detail screen. Its due date is in the future,
    // so the app must ask for confirmation before marking it paid in advance.
    await tester.tap(find.text('Mark paid'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('Pay in advance?'), findsOneWidget);
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('EMI #2 paid'), findsOneWidget);
    expect(find.text('2/12 paid'), findsOneWidget);
    // The schedule visibly tags installments settled before their due date.
    expect(find.text('Paid in advance'), findsWidgets);

    await clearSnackbars(tester);
    await unmount(tester);
  });

  testWidgets('prepay sheet previews savings and applies', (tester) async {
    await seedLoan();
    final loan = (await repo.loansOnce()).single;
    await repo.markPaid(loan.id, 1); // make EMI #2 the next one

    await pumpScreen(tester);
    await tester.tap(find.text('HDFC Personal'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    await tester.tap(find.text('Calculate'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    expect(find.text('Prepay with next EMI'), findsOneWidget);
    expect(find.text('Apply prepayment'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '10000');
    await tester.pumpAndSettle(const Duration(milliseconds: 200));

    expect(find.textContaining('Interest saved'), findsOneWidget);
    expect(find.textContaining('ends earlier by'), findsOneWidget);

    await tester.tap(find.text('Apply prepayment'));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    expect(find.textContaining('Prepayment applied'), findsOneWidget);
    // EMI #2 now carries the extra.
    final rows = await repo.installmentsOnce(loan.id);
    expect(rows[1].extraPaidMinor, 1000000);
    // The tail is shorter than the original 11 remaining months.
    expect(rows.length, lessThan(12));

    await clearSnackbars(tester);
    await unmount(tester);
  });

  testWidgets('detail shows the split/payoff and the calculation sheet',
      (tester) async {
    await seedLoan();
    await pumpScreen(tester);
    await tester.tap(find.text('HDFC Personal'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    expect(find.text('Interest paid'), findsOneWidget);
    expect(find.text('Payoff today'), findsOneWidget);

    await tester.tap(find.byTooltip('How this is calculated'));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(find.text('How this is calculated'), findsOneWidget);
    expect(find.textContaining('Reducing balance'), findsOneWidget);
    expect(
        find.textContaining('closing balance is exactly zero'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('prepay sheet offers both modes and the full payoff quote',
      (tester) async {
    await seedLoan();
    final loan = (await repo.loansOnce()).single;
    await repo.markPaid(loan.id, 1);

    await pumpScreen(tester);
    await tester.tap(find.text('HDFC Personal'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    await tester.tap(find.text('Calculate'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    expect(find.text('Shorter tenure'), findsOneWidget);
    expect(find.text('Lower EMI'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '10000');
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    expect(find.text('Full payoff today'), findsOneWidget);
    expect(find.text('Interest saved'), findsOneWidget);

    await tester.tap(find.text('Lower EMI'));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    expect(find.text('New EMI'), findsOneWidget);

    await clearSnackbars(tester);
    await unmount(tester);
  });

  testWidgets('editor sheet creates a loan with auto-computed EMI',
      (tester) async {
    await pumpScreen(tester);

    // The FAB chooser is the single entry point to the loan editor.
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    await tester.tap(find.text('Loan'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    expect(find.text('Lender / name'), findsOneWidget);
    expect(find.text('Monthly EMI'), findsOneWidget);

    await tester.enterText(
        find.widgetWithText(TextField, 'Lender / name'), 'Bajaj Finserv');
    await tester.enterText(
        find.widgetWithText(TextField, 'Loan amount'), '50000');
    await tester.enterText(
        find.widgetWithText(TextField, 'Interest rate'), '14');
    await tester.enterText(
        find.widgetWithText(TextField, 'Tenure'), '6');
    await tester.pumpAndSettle(const Duration(milliseconds: 200));

    // EMI is auto-computed live: ₹50,000 @ 14% reducing over 6 months.
    final expectedEmi = LoanMath.emiMinor(
      principalMinor: 5000000,
      annualRatePct: 14,
      kind: RateKind.reducing,
      tenureMonths: 6,
    );
    expect(
      find.text('₹${Money.group(expectedEmi ~/ 100)}'),
      findsOneWidget,
    );

    // Save via the keyed sheet button (it sits below the fold — scroll it
    // into view).
    await tester.ensureVisible(find.byKey(const Key('loan-editor-save')));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('loan-editor-save')));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    expect(find.text('Loan added'), findsOneWidget);
    expect(find.text('Bajaj Finserv'), findsOneWidget);
    expect((await repo.loansOnce()), hasLength(1));

    // Shared create flow: the new loan can be undone straight from the
    // confirmation snackbar, removing the loan and its schedule together.
    expect(find.text('Undo'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(find.text('Loan removed'), findsOneWidget);
    expect(await repo.loansOnce(), isEmpty);
    expect(find.text('Bajaj Finserv'), findsNothing);

    await clearSnackbars(tester);
    await unmount(tester);
  });

  testWidgets('trash opens confirm dialog; cancel keeps; confirm + Undo works',
      (tester) async {
    await seedLoan();
    await pumpScreen(tester);

    // Cancel keeps the loan untouched.
    await tester.tap(trashButton());
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('Delete HDFC Personal?'), findsOneWidget);
    expect(find.text('This will remove:'), findsOneWidget);
    expect(find.text('Keep the EMI expenses I already recorded in Transactions'),
        findsOneWidget);
    expect(find.text('Delete them too'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('HDFC Personal'), findsOneWidget);
    expect((await repo.loansOnce()), hasLength(1));

    // Confirm deletes, shows Undo for 8 seconds, and restores on Undo.
    await tester.tap(trashButton());
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    await tester.tap(find.byKey(const Key('loan-delete-confirm')));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    expect(find.text('HDFC Personal deleted'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    expect(find.text('No loans tracked'), findsOneWidget);
    expect(await repo.loansOnce(), isEmpty);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    expect(find.text('HDFC Personal restored'), findsOneWidget);
    expect(find.text('HDFC Personal'), findsOneWidget);
    expect((await repo.loansOnce()), hasLength(1));
    expect(await repo.installmentsOnce((await repo.loansOnce()).single.id),
        hasLength(12));

    await clearSnackbars(tester);
    await unmount(tester);
  });

  testWidgets('delete them too removes linked EMI expenses; Undo revives them',
      (tester) async {
    final id = await seedLoan();
    await repo.markPaid(id, 1);
    final linked = await (db.select(db.transactions)
          ..where((t) => t.loanId.equals(id)))
        .get();
    expect(linked, hasLength(1));

    await pumpScreen(tester);
    await tester.tap(trashButton());
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    await tester.tap(find.text('Delete them too'));
    await tester.pumpAndSettle(const Duration(milliseconds: 150));
    await tester.tap(find.byKey(const Key('loan-delete-confirm')));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    expect(await repo.loansOnce(), isEmpty);
    // Linked expense is soft-deleted (hidden) rather than hard-deleted.
    final hidden = await (db.select(db.transactions)
          ..where((t) => t.id.equals(linked.single.id)))
        .getSingle();
    expect(hidden.deletedAt, isNotNull);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    final revived = await (db.select(db.transactions)
          ..where((t) => t.id.equals(linked.single.id)))
        .getSingle();
    expect(revived.deletedAt, isNull);
    expect(revived.loanId, id);
    expect(await repo.loansOnce(), hasLength(1));

    await clearSnackbars(tester);
    await unmount(tester);
  });

  testWidgets('failed delete shows specific error + Copy diagnostics',
      (tester) async {
    await seedLoan();
    await pumpScreen(
      tester,
      deleteService: _FailingDeleteService(db: db, repo: repo),
    );

    await tester.tap(trashButton());
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    expect(find.textContaining('simulated disk failure'), findsOneWidget);
    expect(find.text('Copy diagnostics'), findsOneWidget);
    // Nothing was removed.
    expect((await repo.loansOnce()), hasLength(1));
    expect(find.text('HDFC Personal'), findsOneWidget);

    await clearSnackbars(tester);
    await unmount(tester);
  });

  testWidgets('swipe and long-press open the same confirm dialog',
      (tester) async {
    await seedLoan();
    await pumpScreen(tester);

    await tester.drag(find.text('HDFC Personal'), const Offset(-400, 0));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(find.text('Delete HDFC Personal?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect((await repo.loansOnce()), hasLength(1));

    await tester.longPress(find.text('HDFC Personal'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('Delete HDFC Personal?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('loan-delete-confirm')));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(find.text('HDFC Personal deleted'), findsOneWidget);
    expect(await repo.loansOnce(), isEmpty);

    await clearSnackbars(tester);
    await unmount(tester);
  });

  testWidgets('detail overflow menu deletes and returns to the list',
      (tester) async {
    await seedLoan();
    await pumpScreen(tester);
    await tester.tap(find.text('HDFC Personal'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.byType(LoanDetailScreen), findsOneWidget);

    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    await tester.tap(find.text('Delete loan'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('Delete HDFC Personal?'), findsOneWidget);

    await tester.tap(find.byKey(const Key('loan-delete-confirm')));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(find.byType(LoanDetailScreen), findsNothing);
    expect(find.text('HDFC Personal deleted'), findsOneWidget);
    expect(await repo.loansOnce(), isEmpty);

    await clearSnackbars(tester);
    await unmount(tester);
  });

  testWidgets('broken loan: incomplete labels, EMI warning, Fix rebuilds it',
      (tester) async {
    final id = await db.into(db.loans).insert(LoansCompanion.insert(
          name: 'Broken ICICI',
          type: LoanType.personal,
          principalMinor: 5000000,
          annualRatePct: const Value(11.5),
          rateKind: const Value(RateKind.reducing),
          tenureMonths: 24,
          emiMinor: const Value(235000),
          startDate: '2026-01-10',
          dueDay: const Value(10),
          createdAt: 1,
        ));
    await pumpScreen(tester);

    // Card never claims "All EMIs paid" for an empty schedule.
    expect(find.text('All EMIs paid'), findsNothing);
    expect(find.text('Schedule incomplete'), findsOneWidget);
    expect(find.textContaining('monthly outflow uses their stored EMI'),
        findsOneWidget);
    final container = ProviderScope.containerOf(
        tester.element(find.byType(LoansCardsScreen)));
    final view = await container.read(loansViewProvider.future);
    expect(view.incompleteCount, 1);
    expect(view.monthlyEmiMinor, 235000);

    await tester.tap(find.text('Broken ICICI'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('This loan is incomplete - Fix'), findsOneWidget);
    expect(find.textContaining('All EMIs paid'), findsNothing);

    await tester.tap(find.byKey(const Key('loan-incomplete-fix')));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    // Prefilled editor opens with the broken loan's terms.
    expect(find.widgetWithText(TextField, 'Lender / name'), findsOneWidget);
    expect(find.text('Broken ICICI'), findsWidgets);

    await tester.ensureVisible(find.byKey(const Key('loan-editor-save')));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('loan-editor-save')));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    expect(await repo.installmentsOnce(id), hasLength(24));
    expect(find.text('This loan is incomplete - Fix'), findsNothing);
    expect(find.textContaining('0/24 EMIs paid'), findsOneWidget);

    await clearSnackbars(tester);
    await unmount(tester);
  });
}
