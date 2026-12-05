import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arabinda_money/core/formatting/money.dart';
import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/data/db/db.dart';
import 'package:arabinda_money/data/repositories/repositories.dart';
import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/domain/models/loan_math.dart';
import 'package:arabinda_money/features/loans/loan_detail_screen.dart';
import 'package:arabinda_money/features/loans/loans_cards_screen.dart';
import 'package:arabinda_money/features/settings/theme_controller.dart';

import 'db_helper.dart';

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

  Future<void> pumpScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        dbProvider.overrideWithValue(db),
        prefsProvider.overrideWithValue(prefs),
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
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
  }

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
    // Phase 6 — the cards section lives in the same tab.
    expect(find.text('Your cards'), findsOneWidget);
    expect(find.textContaining('No cards yet'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('empty state offers the add-loan CTA', (tester) async {
    await pumpScreen(tester);

    expect(find.text('No loans tracked'), findsOneWidget);
    expect(find.text('Add loan'), findsWidgets); // empty-state CTA (+ FAB)

    await unmount(tester);
  });

  testWidgets('empty tab shows both sections with their own Add CTAs',
      (tester) async {
    await pumpScreen(tester);

    // Cards are never hidden behind an empty loans list.
    expect(find.text('Your loans'), findsOneWidget);
    expect(find.text('Your cards'), findsOneWidget);
    expect(find.text('No loans tracked'), findsOneWidget);
    expect(find.text('No cards yet'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Add loan'), findsOneWidget);
    expect(
        find.widgetWithText(FilledButton, 'Add credit card'), findsOneWidget);

    // The FAB is a chooser, not a loan-only shortcut.
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('Loan'), findsOneWidget);
    expect(find.text('Credit card'), findsOneWidget);
    expect(find.text('Money lent'), findsOneWidget);
    expect(find.text('Money borrowed'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('Add credit card flow creates a card and a card account',
      (tester) async {
    await pumpScreen(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Add credit card'));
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

    // Mark EMI #2 paid from the detail screen.
    await tester.tap(find.text('Mark paid'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('EMI #2 paid'), findsOneWidget);
    expect(find.text('2/12 paid'), findsOneWidget);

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

    // The empty-state CTA opens the editor.
    await tester.tap(find.text('Add loan').first);
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    expect(find.text('Add loan'), findsWidgets);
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

    // Save via the keyed sheet button (the empty-state CTA behind the modal
    // has the same label). It sits below the fold — scroll it into view.
    await tester.ensureVisible(find.byKey(const Key('loan-editor-save')));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('loan-editor-save')));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    expect(find.text('Loan added'), findsOneWidget);
    expect(find.text('Bajaj Finserv'), findsOneWidget);
    expect((await repo.loansOnce()), hasLength(1));

    await clearSnackbars(tester);
    await unmount(tester);
  });

  testWidgets('delete shows Undo and restoring brings the loan back',
      (tester) async {
    await seedLoan();
    await pumpScreen(tester);

    await tester.tap(find.byTooltip('Delete loan'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    expect(find.text('HDFC Personal deleted'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    expect(find.text('No loans tracked'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    expect(find.text('Loan restored'), findsOneWidget);
    expect(find.text('HDFC Personal'), findsOneWidget);
    expect((await repo.loansOnce()), hasLength(1));

    await clearSnackbars(tester);
    await unmount(tester);
  });
}
