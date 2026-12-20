# Loan delete did nothing — root cause & fix (v2.1.0, Item 2)

## Symptom

- Tapping the trash icon on a loan card appeared to do nothing.
- Broken loans (e.g. an imported ICICI loan with no EMI schedule) could not be
  deleted and card text could claim "All EMIs paid" with 0 of N paid.
- Monthly EMI outflow could under-report (broken loan contributed 0).

## Root cause (code-confirmed)

1. **Foreign-key violation on loan attachments.**
   `LoanRepository.deleteLoan()` cleared `transactions.loanId`, deleted
   `loan_prepayments` and `loan_installments`, then deleted the `loans` row,
   but never touched `attachments.loanId`. `AppDatabase.beforeOpen()` runs
   `PRAGMA foreign_keys = ON`, so any loan with an encrypted scanned document
   attached hit `FOREIGN KEY constraint failed` and the whole delete aborted.
   Reminders linked to the loan (`linkType='loan', linkId`) were also left
   behind, and the multi-statement cascade was not wrapped in a transaction.
2. **Failure was silently swallowed.** `_deleteWithUndo` in
   `loans_cards_screen.dart` had no `try/catch`, and the trash `IconButton`'s
   `onPressed` fired an unawaited async future. The exception became an
   unhandled async error with no dialog, snackbar or log surfaced to the user
   — so the UI looked like "delete does nothing".
3. **Incomplete loans were treated as complete.** `LoanSummary` had no notion
   of a missing schedule; `_LoanCard` defaulted `dueLabel = 'All EMIs paid'`
   whenever `nextInstallment == null`. `updateLoan` returned the stored EMI
   without regenerating when the schedule was empty. `LoansViewData.monthlyEmiMinor`
   summed `nextInstallment?.emiMinor ?? 0`.
4. **Payoff today had no breakdown.** `LoanMath.foreclosurePayoff` computed a
   single opaque number; the detail sheet could not itemise outstanding,
   accrued interest and foreclosure charges.

## Logcat evidence caveat

`adb devices` reported the only emulator as `unauthorized` (no physical phone
connected), so a release-mode `adb logcat` capture of the live crash could not
be obtained in this environment. The failure path is reproduced deterministically
in `test/loan_repository_test.dart` ("failed delete rolls back every change")
using a SQLite trigger to force the same FK/constraint failure, and the
pre-fix missing `attachments` cascade is directly visible in the diff of
`LoanRepository.deleteLoan`.

Later, the shipped v2.1.0 release APK was exercised on an Android 15 x86_64
emulator: creating a loan, deleting it from the trash icon (confirmation
dialog with the keep/delete-EMI choice), Undo restoring it with totals
intact, and a clean `adb logcat` (no `FATAL EXCEPTION` / `E/flutter`). That
run did not contain a real imported broken loan or encrypted attachment, so
the FK rollback and broken-loan repair remain covered by the automated tests
listed above. See `docs/RELEASE_v2.1.0_CHECKLIST.md`.

## Fix

- **Schema v16** (`Loans.deletedAt` nullable, additive, idempotent migration):
  tombstone row stays for the Undo window and cloud-sync compatibility.
- **One DB transaction** in `LoanRepository.deleteLoan`: soft-deletes the loan,
  hard-deletes schedule, prepayments, reminders and attachment rows, and either
  clears `loanId` (default — keep EMI expenses) or soft-deletes linked
  transactions ("Delete them too"). Returns a `LoanDeletePayload`; any failure
  rolls everything back.
- **`LoanDeleteService`** quarantines encrypted attachment blobs (`*.deleted`)
  for undo, re-syncs reminder alarms immediately (`ReminderScheduler.sync`),
  restores on Undo, and purges tombstone + blobs when the 8-second Undo
  snackbar closes or after 30 days (`purgeStale`).
- **Never silent failures**: confirmation dialog lists exactly what is removed
  (loan + schedule, reminders with alarms cancelled, encrypted document copies,
  charge records, linked EMI expenses) with the keep/delete EMI radio choice
  (default: keep). Errors show a specific message plus "Copy diagnostics".
- **Every entry point** uses the same flow: trash button (48 dp + tooltip),
  swipe, detail overflow menu, long-press.
- **Broken-loan repair**: `loanIsIncomplete` detects empty schedule / missing
  core terms; cards show "Schedule incomplete" (never "All EMIs paid"); detail
  shows "This loan is incomplete - Fix" opening the prefilled editor, whose
  save regenerates the schedule. `LoansViewData` exposes `incompleteCount` and
  sums stored EMI for schedule-less active loans with a header warning.
- **Payoff today** uses `LoanMath.foreclosureBreakdown` and shows outstanding,
  accrued interest and foreclosure charges (incl. GST) under the total.
