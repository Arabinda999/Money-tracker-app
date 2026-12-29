# Bugs 1–4, 6–7 Root Cause: Confirmed via Code Exploration (2026-12-27)

Major finding: **several Step 2 "bugs" are already handled in the current codebase.**
They are NOT live defects in v2.2.0 — they were fixed during v2.2.0 development or
are already guarded. Below is the evidence.

## Bug 1 — Loan delete from trash / swipe / detail

**ALREADY IMPLEMENTED. All three entry points funnel into one shared flow.**

Entry points:
- Card trash icon — `lib/features/loans/loans_cards_screen.dart:503-516`
  (`onPressed: requestDelete`)
- Swipe-to-delete (Dismissible) — `loans_cards_screen.dart:428-451`
  (`confirmDismiss` → `confirmAndDeleteLoan`, returns false so the row is NOT dismissed)
- Long-press — `loans_cards_screen.dart:463`
- Detail overflow menu "Delete" — `loan_detail_screen.dart:62-110` (case `'delete'` line 69-81)

Shared flow — `lib/features/loans/loan_delete_flow.dart`:
- `confirmAndDeleteLoan(...)` line 21
- Confirmation `AlertDialog` lines 78-183, **radio to keep/remove linked EMI transactions** (`keepEmi`)
- Calls `service.delete(...)` line 189
- **8-second Undo** snackbar lines 209-233
- Invalidates loansViewProvider, loanDetailProvider, homeSummaryProvider, recentTxProvider,
  netWorthBreakdownProvider, reportsViewProvider, monthReportProvider, yearReportProvider,
  goalsWithSavedProvider (lines 240-250)

Service / cascade — `lib/features/loans/loan_delete_service.dart`:
- `preview()` line 53 counts installments, prepayments, attachments, reminders, transactions
- `delete()` line 79 → `repo.deleteLoan(...)`, quarantines attachments, **re-syncs reminders (cancels alarms)** line 94
- `undo()` line 99, `purge()` line 116

Repository cascade (one DB transaction) — `lib/data/repositories/repositories.dart`:
- `deleteLoan(...)` lines 770-848: deletes loanInstallments (809-811), loanPrepayments (812-814),
  attachments (815-816), reminders linkType='loan' (817-819), linked transactions soft-deleted (821-827)
  or unlinked (829-835), loan row **tombstoned** (deletedAt set, 805-807) so Undo can restore.
- `restoreLoan(...)` lines 853-935; `purgeDeletedLoan` 940-945.

**Conclusion: Bug 1 requirements are met** — confirmation lists what is removed, has a
"keep recorded EMI expenses" choice, cancels alarms, 8-second undo. Verify on device.

## Bug 2 — Loan saved without a schedule ("All EMIs paid" at 0/0, "Monthly EMI outflow" Rs 0)

**ALREADY GUARDED.**

- `loanIsIncomplete()` returns true when `rows.isEmpty` (`repositories.dart:239-252`).
  An empty schedule therefore shows the **incomplete banner**, NOT "All EMIs paid" at 0/0.
  (`loans_cards_screen.dart:396-416`: `if (sum.incomplete) dueLabel = 'Loan schedule incomplete'`
  → `else if (next != null) ...` → `else dueLabel = 'All EMIs paid'`).
- The `0/0 paid` count only appears for incomplete loans (`loans_cards_screen.dart:495`).
- Detail screen header `0/0` guarded by `d.incomplete` at `loan_detail_screen.dart:267-270`.
- "Monthly EMI outflow" (`loans_cards_screen.dart:302-312`) computed in `loans_providers.dart:74-77`
  from active loans only; broken loans fall back to stored `emiMinor` (not 0).

Schedule generation:
- `LoanMath.emiMinor(...)` `lib/domain/models/loan_math.dart:181-203`; `LoanMath.schedule(...)`
  lines 280-351; `_dueForMonth` day clamp 699-711.
- Tenure parsed `int.tryParse` in `loan_editor_sheet.dart:187`, validated 1–360 at line 256.
- `createLoan(...)` `repositories.dart:392-437` computes EMI (409), inserts, `_writeSchedule` (435).
- `_writeSchedule(...)` 1017-1053 → `LoanMath.schedule(...)` with `finalSeq` clamp.

**Conclusion: Bug 2 requirements met** (no 0/0 "All EMIs paid"; correct monthly EMI outflow).
Verify on device with a real loan.

## Bug 3 & 4 — Scan-to-create loan; review screen Create button

**Create button CANNOT be hidden — bug 4 already fixed.**

- `lib/features/doc_import/doc_review_screen.dart` `_BottomBar` lines 1206-1217:
  `FilledButton(key: Key('review-create'), onPressed: onCreate, Text(createLabel))`.
  `createLabel = 'Create loan'/'Create asset'` (line 715); `onCreate: () => _create(editInForm: false)` (716).
  There is **no flag that conditionally hides the Create button**.
  The only conditional is the secondary "Edit in form" OutlinedButton (appears only for loans,
  lines 717, 1218-1231).
- Scan flow: `loan_editor_sheet.dart:368-378` scan tile (hidden when editing); `_scanDocument()`
  lines 98-146 → `DocumentScanSheet.show(...)` → `onConfirmed` fills form.
- `doc_scan_sheet.dart` `_extractAndReview(...)` lines 313-398 → `DocumentReviewScreen.show(...)` line 343.
- Extractor `doc_extractor.dart` `_extractLoan(...)` lines 208+; `LoanDraft` built 506+.
- Review `_create()` lines 403-443 (validates, derived-check dialog, returns `ReviewOutcome`).

**Conclusion: Bug 4 met (button always visible, above nav bar). Bug 3 (loan created with schedule)**
depends on the OCR parser producing a valid LoanDraft — needs a real scan to confirm, but the
creation path and derived-check are implemented.

## Bug 6 — Safe-to-spend day count

**ALREADY IMPLEMENTED per the spec.**

- `lib/domain/models/home_summary.dart`:
  - Doc comment lines 9-15: `remaining = income + openingBalance − spent − committedOutflows − savingsTarget`;
    `safe/day = max(0, remaining) / max(1, daysLeft)`; `daysLeft` **includes today**.
  - `remainingMinor` getter lines 66-71; `safePerDayMinor` lines 75-78; `compute(...)` lines 80-108.
- Day count `lib/core/formatting/app_date.dart` `MonthWindow`:
  - `daysElapsed(now)` lines 130-135; `daysLeft(now)` lines 142-146 (includes today, comment 137-141).
- Committed outflows `lib/features/home/home_providers.dart:121-160` (unpaid loan EMIs + card
  statements + standalone reminders in window).
- HomeSummary assembled `home_providers.dart:26-51`.

**Conclusion: Bug 6 requirements met** (today included, IST via app dates, month-start-day setting).
The only open item is whether "month-start-day" (income day) is user-configurable and correctly
drives the MonthWindow — verify on device.

## Bug 7 — Transaction filter chips (40dp, "This month" not clipped)

**ALREADY MEETS THE 40dp SPEC.**

- `lib/features/transactions/transactions_screen.dart`:
  - `_TypeFilterRow` lines 198-237: `SizedBox(height: 48)` tap area, horizontal scroll strip.
  - `_FilterChip` lines 241-310: visual pill `AnimatedContainer(height: 40)` lines 264-278;
    label `Text(label, maxLines: 1)` lines 290-301; `mainAxisSize: min` in scrollable strip.
  - Period control lines 329, 365-375: `maxLines: 1, overflow: TextOverflow.ellipsis`.
  - Period picker bottom sheet lines 509+, `ListTile`s (not chips), `txPeriodNameKey(...)`
    `tx_period.dart:172-187`.

**Conclusion: Bug 7 requirements met** (40dp pill, 48dp target, centred, ellipsized period label).
The only gap: the period picker is a bottom-sheet of ListTiles, not the "compact 40dp chips"
the user described. Whether that's a defect or a design choice — the user asked for "compact 40 dp
chips, centred labels, a period selector". The **period selector** in the spec lists many periods
(Today, This week, ... Custom). The current `TxPeriod` enum may not have all of them — verify.

## Summary

| Bug | Status in code |
|-----|----------------|
| 1 Loan delete (trash/swipe/detail, confirm, keep-EMI, undo 8s, alarms) | ✅ Implemented |
| 2 No 0/0 "All EMIs paid"; correct Monthly EMI outflow | ✅ Guarded |
| 3 Scan-to-create ends in created loan | ✅ Path exists (needs real scan) |
| 4 Review Create button always visible, above nav bar | ✅ Fixed |
| 6 Safe-to-spend includes today, IST, month-start | ✅ Implemented |
| 7 Filter chips 40dp / centred / not clipped | ⚠️ Chips OK; period list may need expansion |

This means Step 2's "fix everything found" is mostly **verification**, not new fixes — the
code already implements the requested behaviour. Remaining real work: confirm on device,
and decide on the period-selector scope (chip-style + full period list) for bug 7.
