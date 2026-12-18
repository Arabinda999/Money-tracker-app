# Loan document scan — root-cause report (Step 0)

> Status: investigation complete, no product code changed yet.
> Branch: `fix/loan-scan-create` (from `main` `9d5670a`).
> Device used: OnePlus CPH2691, Android 17, arm64-v8a, release sideload build
> 1.5.2 (versionCode 2013), package `com.dhandiary.app.sideload`.
> Real document used only for local reproduction. It lives outside the repo
> (`%TEMP%/dd_real_docs/`) and is never committed; this report contains no
> name, address, phone, e-mail, PAN, Aadhaar or full account number.

## 1. Reproduction

1. Loans tab → **Add** → **Scan the sanction letter** → **Choose PDF document**.
2. Pick the 7-page welcome letter from Downloads.
3. The review sheet opens after on-device extraction.
4. Only the four high-confidence rows are visible. The next section starts at the
   very bottom edge of the screen; **Cancel** / **Confirm & Save** are not on screen.
5. A normal upward swipe (an attempt to scroll to the buttons) dismisses the sheet.
6. The scan sheet is visible again. Closing it leaves the **Add loan** form empty.
   No loan is created.

The same run was captured with `uiautomator dump` and `adb logcat` on the
release build. Logcat contained no `FATAL`, `AndroidRuntime`, Dart exception or
SQLite error for the app process; the sheet disappearance is a dismissal, not a
crash. A second run reproduced the same hierarchy and the same dismissal.

> Note on the file: the PDF named `WELCOME_LETTER_PLUPUN0STP…pdf` is issued by
> **Poonawalla Fincorp Ltd** (`PLUPUN…` account prefix, "Greetings from
> Poonawalla Fincorp Ltd"). It is not an ICICI letter. The app nevertheless
> labelled the lender **ICICI** (see §4), which is itself a defect. The fix
> therefore targets a general *welcome letter* profile (Poonawalla + ICICI +
> other major lenders), with synthetic ICICI fixtures.

## 2. Symptoms

| # | Symptom | Severity |
|---|---------|----------|
| S1 | Review sheet cannot be scrolled; Confirm/Cancel are below the viewport | Blocker |
| S2 | Swiping to reach the buttons dismisses the sheet and loses the scan | Blocker |
| S3 | After dismissal the Add loan form is empty; no loan and no message | Blocker |
| S4 | "Keep encrypted copy" defaults on but is unexplained; failure is a transient snackbar with no retry | High |
| S5 | Lender, borrower and repayment mode can be confidently wrong (≥ 0.75–0.95) | High |
| S6 | First EMI date, due day, processing fee, documentation charges and foreclosure % are not extracted even though printed | High |
| S7 | Every source snippet says page 1 on a 7-page PDF | Medium |
| S8 | Sheet is painted with a success/green surface instead of the app surface; warning colours are hard-coded | Medium |
| S9 | Save path is not one transaction; double-tap can create duplicates; no Undo, reminder or duplicate check | High |

## 3. Review-sheet evidence (S1–S3, S8)

Release-build UI hierarchy while the review sheet was open (1264 × 2780 px):

```
[548,140][716,308]  Dismiss
[56,336][571,672]   Review extracted fields
[571,469][998,539]  Keep encrypted copy
[200,746][372,816]  Warnings
[102,844][1126,900] Tenure was derived from the loan amount, rate and EMI.
[119,1015][382,1099] Looks good  4
[56,1141][1208,1505] Lender / Required / ICICI / 95%
[56,1505][1208,1929] EMI / Required / … / 94%
[56,1929][1208,2349] Annual rate / Required / … / 90%
[56,2349][1208,2706] Account (last 4) / … / 85%
[119,2762][414,2780] Please verify  7      ← clipped at the screen edge
```

There is **no node** for the seven "Please verify" rows, **Cancel** or
**Confirm & Save**. After `adb shell input swipe 632 220 632 2600 250` (a scroll
gesture) the hierarchy was the scan sheet again, i.e. the review route had been
dismissed. No exception was logged.

### Causes

1. **Non-scrollable content inside a full-height modal.**
   `lib/features/doc_import/doc_review_screen.dart:103-113` opens a
   `showModalBottomSheet(isScrollControlled: true)`; the body is
   `Padding > Column(mainAxisSize: MainAxisSize.min)` at lines **567-663** with
   no `SingleChildScrollView`/`ListView`. The action row is at **639-659**,
   below 11 field tiles and the warning box. In release Flutter clips the
   overflow; in debug it would be a RenderFlex overflow. This alone makes
   S1 deterministic for a 7+ field document at 360 dp and worse at 200 % text.
2. **Drag-to-dismiss is left enabled.** `showModalBottomSheet` defaults
   `enableDrag: true` and `isDismissible: true`; the review sheet sets neither.
   Because the body is not scrollable, the vertical drag is claimed by the
   sheet, not by a list. Result: the natural "scroll to the buttons" gesture
   pops the route with `null` (S2).
3. **Dismissal is silent.** `lib/features/doc_import/doc_scan_sheet.dart:329`
   is `if (outcome == null || !mounted) return;` — no error, no snackbar, no
   state change. The scan sheet is simply visible again.
4. **The editor only fills on a non-null draft.**
   `lib/features/loans/loan_editor_sheet.dart:92-94` returns early when
   `outcome.loan == null`; the form was never populated. The scan sheet's
   `show` returns `Future<void>` and carries no result, so the caller cannot
   distinguish "cancelled" from "failed". That is the empty Add loan form
   (S3).
5. **Green background / hard-coded colours.**
   `doc_review_screen.dart:108` and `:268` set
   `backgroundColor: AppPalette.of(context).success` (light theme
   `0xFF0D5A38`, `lib/core/theme/app_theme.dart:149`). Warnings use literal
   `0xFFF5C451/0xFF8A5A00/0xFF6B4B00` (`:609-626`); tier colours use
   `AppColors.success`/`AppColors.danger` and a literal amber (`:32-42`).
   None follow the app surface tokens, AMOLED or dark mode (S8).

## 4. Extraction evidence (S5–S7)

The project's own `PdfTextExtractor` + `DocumentExtractor` were run against the
real PDF in a throw-away test (file deleted before commit). It extracted 11
fields; all 11 are present in the review sheet's model, but only 4 fit on
screen. Field-level results:

| Field | Printed in letter | Extracted | Conf. | Verdict / cause |
|---|---|---|---|---|
| Lender | Poonawalla Fincorp Ltd (letterhead) | **ICICI** | 0.95 | **Wrong.** `_lenders` (`doc_extractor.dart:18-59`) has no Poonawalla entry; `_detectLender` (`:1007-1053`) takes the first known bank token anywhere, and "ICICI BANK" appears only as the lender's *collection account bank* in the payment block. The exclusion list (`:1017-1024`) covers "bank details"/"account holder" but not "Beneficiary / designated Bank Account / IFSC". |
| Principal | Loan Amount (Rs.) | correct | 0.82 | OK, but only medium confidence. |
| EMI | EMI Amount (Rs.) | correct | 0.94 | OK. |
| Annual rate | Annualized Rate of Interest (%) | correct | 0.90 | OK. |
| Account last 4 | Loan account number | correct | 0.85 | OK. |
| Loan type | Personal Loan | personal | 0.75 | OK. |
| Rate kind | Interest Type Fixed | reducing | 0.80 | Wrong kind, but the app only models flat/reducing; should be marked as an assumption, not extracted. |
| Start date | Interest Start Date | correct | 0.82 | OK. |
| Tenure | **Tenor 48 Months** | 48 (derived) | 0.60 | Value right, source wrong: label list (`:324-334`) has "tenure" but not **"tenor"**; the value came from the P/r/EMI solver (`:558-574`). |
| Borrower | (no borrower name in this block) | **"Nil charges."** | 0.80 | **Wrong.** `_detectBorrowerGeometry` (`:929-969`) fallback 1 splits "Borrower- Nil charges." from the foreclosure annexure and `_looksLikePersonName` (`:974-994`) accepts it (two words, no digits, blocked list lacks "nil"/"charges"). |
| Repayment mode | "Repayment Mode" row is blank | **"Cheque"** | 0.75 | **Wrong.** `_repaymentMode` (`:1117-1123`) matches "Cheque/Demand Draft" boilerplate in the T&Cs. |
| First EMI date | **First EMI Date 05-Dec-2026** | — | — | **Missing field.** No `DocFields` key and no label; `startDate` is the interest start date. The form derives the first due month from `startDate` (`loan_editor_sheet.dart:327-330`), so the schedule starts a month late. |
| Due day | **EMI Cycle Date 5 of every month** | — | — | Missing. Label list (`:336`) lacks "EMI Cycle Date"; "Due Date" matches the schedule header and the greedy same-line branch returns "Amount(₹) …", which fails `parseDueDay` and drops the field instead of trying the next line (`_findKV`, `:836-863`). |
| Processing fee | **Processing Fees 8,869.00** | — | — | Missing. Label list has singular "processing fee" (`:337`); `_labelIndex` (`:898-904`) is a whole-word match and rejects the plural "Fees". |
| Documentation charges | **Documentation Charges 590.00** | — | — | No field at all; not included in charges. |
| Foreclosure % | 4 % (annexure) | — | — | Missing. "Foreclosure/Pre-Payment Charges" does not match "foreclosure charges"; matching bare "foreclosure" returns the text after the label, which contains no `%`, so the field is dropped instead of continuing to the 4 % row. |
| Page provenance | charges/schedule on later pages | all "(p1)" | — | **Wrong.** `doc_ocr_service.dart:151-159` returns the whole text layer as a single `OcrPageText(pageNumber: 1)`. |

Other structural gaps:

* `LoanDraft` has no first-EMI-date field (`doc_models.dart:192-233`), and the
  `Loans` table has no place for borrower/repayment mode/account last-4
  (`lib/data/db/tables.dart:146-180`); the editor's scan callback ignores
  `borrowerName`, `repaymentMode`, `accountLast4`, `insuranceMinor` and
  `outstandingMinor` (`loan_editor_sheet.dart:88-136`).
* The review screen iterates only over `result.fields`
  (`doc_review_screen.dart:165-202`), so a field that was not found is not
  shown at all — there is no "Add" affordance and no way to see the complete
  loan shape.
* `keepCopy` is a bare switch (`:589-599`) with no explanation of what is
  stored, where, or for how long.

## 5. Persistence evidence (S4, S9)

* **Attachment before the loan.** `doc_scan_sheet.dart:331-356` encrypts and
  writes the blob during review, before the loan exists. On failure it shows a
  transient snackbar and continues with `attachment: null`; there is no retry.
* **Separate writes.** `loan_editor_sheet.dart:265-281` calls
  `LoanRepository.createLoan` and then `_saveAttachment`. `createLoan`
  (`repositories.dart:324-369`) inserts the loan and only then writes the
  schedule, with no `db.transaction`. A schedule failure leaves a loan with a
  partial/absent schedule. `_saveAttachment` (`:138-156`) inserts the
  attachment row after the loan; a failure there throws out of `_save` after
  the loan row exists.
* **No double-tap guard.** `_save` (`:223-308`) has no `_saving` flag and the
  button (`:736-743`) stays enabled while awaiting; two taps call `createLoan`
  twice. There is no draft id, no idempotency key and no duplicate check
  (lender + amount + first EMI date).
* **No Undo and no reminder.** `_save` shows `Loan added` with no action;
  `deleteLoan` (`repositories.dart:683-693`) removes loan/prepayments/
  installments but not attachments or reminders. No reminder is created for
  the new loan, so there is no permission banner to show.
* **No draft persistence.** Closing either sheet loses everything; there is no
  "Edit in form" and no "Resume your scan draft".

## 6. Answers (a)–(f)

**(a) Why are fields missing / the scan does not become a loan?**
Two independent causes. (1) The review sheet is a non-scrollable full-height
`Column`; 7 of 11 rows and both action buttons are laid out below the screen,
so Confirm cannot be reached. (2) A drag to scroll dismisses the modal (drag is
enabled, no scrollable claims the gesture); `_extractAndReview` treats the null
result as "do nothing" (`doc_scan_sheet.dart:329`), and the editor only fills on
a non-null draft (`loan_editor_sheet.dart:92-94`). The Add loan form therefore
stays empty. Extraction also genuinely misses first EMI date, due day, processing
fee, documentation charges and foreclosure %, and emits confident-but-wrong
lender/borrower/repayment-mode values.

**(b) Why is the review screen unusable at 360 dp / 200 % text / landscape?**
Fixed-height, non-scrollable `Column`; action row last; no `SafeArea` around
the buttons (only `viewInsets` padding at `:567-573`); no bottom-bar
separation; warning box and field tiles grow with text scale; the nested
per-field sheets add a third layer of modals. Nothing constrains the sheet to
the viewport or pins the actions.

**(c) Why is extraction inaccurate / provenance wrong?**
Rule-based label matching with (i) a lender list that lacks the actual lender
and no exclusion for payment-instruction blocks, (ii) exact singular labels
("processing fee", "tenure") that miss printed plurals/synonyms ("Processing
Fees", "Tenor"), (iii) a greedy same-line value branch that aborts a field when
the first candidate is a unit/heading instead of falling through to the next
line/column, (iv) borrower/repayment-mode heuristics that scan the whole
boilerplate, and (v) a PDF text path that collapses every page into
`pageNumber: 1`. There is no welcome-letter table profile and no
confident-but-wrong gate.

**(d) Why are failures silent / why is there no useful error?**
The review's `null` is swallowed; `DocumentScanSheet.show` returns `void`; the
editor's callback returns on `d == null`; `_save` has no `try/catch`, so a
database/attachment exception escapes with no plain-language message, no "Fix
it" and no diagnostics. Attachment failure is a 4-second snackbar while the
loan may still be created without the copy.

**(e) Why can data be partial / duplicated?**
Loan insert, schedule write and attachment insert are three separate
statements, not one transaction; there is no idempotency key or saving guard;
Undo is not wired to loans; reminders are never created. A failure between
steps leaves an orphan loan or file, and a double tap duplicates the loan.

**(f) Why does the sheet look wrong in dark/AMOLED/light?**
The sheet and field sheets use the *success* colour as their background
(`:108`, `:268`); warnings and tiers use literals instead of `AppPalette`;
"Required" and source chips also use success green. The result is a green
sheet that ignores the app surface tokens and the AMOLED theme.

## 7. Fix plan and risk

| Symptom | Root cause | Fix (step) | Risk / guard |
|---|---|---|---|
| S1, S2 | Non-scrollable body, drag dismissal | Full-height sheet with header + `Expanded(SingleChildScrollView)` + pinned `SafeArea` bottom bar; `isDismissible: false`, `enableDrag: false`; close button asks "Discard scan?" when edited (Step 1) | Low. Widget tests at 360 dp/200 % text, landscape, gesture + 3-button nav. |
| S3 | Silent null + empty editor | Review returns an explicit outcome; scan flow is started from Loans (not on top of the empty form); "Edit in form" opens the prefilled editor; draft is persisted and resumable (Steps 1–2) | Medium: flow restructure. Regression test: loan count +1, Add loan form not shown after a scan. |
| S4 | Attachment handled outside creation | Attachment encrypted last inside the create use case; on failure roll back and offer retry; explain the copy in the UI (Step 2) | Medium: file/DB atomicity. Forced-failure tests for schedule/reminder/attachment. |
| S5, S6, S7 | Weak profile / greedy matcher / page collapse | Welcome-letter profile: lender table incl. Poonawalla, exclusion for payment blocks, label synonyms + table parsing, first EMI date/due day/charges, page-aware PDF text, consistency solver, accuracy gate (Step 3) | Medium: extraction regressions. Synthetic fixtures + golden tests; no value ≥ 0.85 may disagree with the fixture. |
| S8 | Hard-coded colours | Surface tokens + `AppPalette.warning`; semantic warning colour; no success background (Step 1) | Low. Theme widget tests (light/dark/AMOLED). |
| S9 | Three writes, no guard | One validated use case in a single DB transaction (loan, schedule, charges, reminder, attachment last); draft id + unique index for idempotency; duplicate warning; Undo cascade; highlight + snackbar (Step 2) | High: schema v16 + migration. Migration test from v15; forced-failure tests; undo test. |
| UX | No progress/cancel/haptics/i18n | Page progress ("Reading page 2 of 4"), cancel, summary, haptics, reduced motion, TalkBack labels, English/Hindi/Odia strings, docs (Step 5) | Low. Golden/widget tests. |

## 8. Baseline gate (before any change)

* `flutter analyze`: **19 pre-existing info lints**, 0 errors, 0 warnings
  (the command exits 1 because infos are fatal by default; `--no-fatal-infos`
  is clean).
* `flutter test`: **869 tests passed**.
* No product code, fixture or real document was committed in Step 0. The
  throw-away probe test was removed before the commit; the real PDF stays in
  `%TEMP%/dd_real_docs/`.
