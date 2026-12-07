# Changelog

All notable changes to arabinda_money will be documented in this file.

## v1.2.0

- **Wealth Hub + Profile**: Complete Wealth Hub implementation with 4 tabs (Overview, Holdings, Net Worth, Goals), tested `lib/core/calc/` math library (EMI, FD, RD, PPF, SIP/lumpsum, CAGR, XIRR, inflation, GST), auto-calculated Net Worth with preset filters & trend charts, 3-step Goal creation wizard with live inflation & return math, interactive "How is this calculated?" formula sheets, and expanded Profile screen (Hero avatar transition, photo picker/crop, money profile, streaks & badges, language switcher).
- **Five Phone-Visible Fixes**: Gold summary 22K/24K rate pill & purity chip, Home compact header with single-line ellipsized rows, quick-action tools row ShaderMask right-edge fade with 96dp bottom padding, AppShell FAB auto-hide on scroll down, and Safe-to-Spend inclusive days-left formula.
- **Database Schema v12**: Generic Assets table supporting all wealth asset types, extended Goals table (inflation/return/planned/paused/linked assets), and Profiles table extension for money profile settings.

## v1.1.0

- **Loan Charges (processing fee, insurance, APR/IRR)**: Added `processingFeeMinor`, `insuranceMinor`, `otherChargesMinor`, `chargesIncludeGst` columns to Loans table (schema v11). New `LoanCostSummary` with total cost, total interest, total charges, APR (nominal & XIRR), and effective flat rate. `LoanEditorSheet` has collapsible Charges section with live EMI/APR preview. `LoanDetailScreen` Cost Summary card. 27 unit tests for math + repository.
- **Add to Reminder (Loan/Card)**: AppBar action in `LoanDetailScreen` & `CardDetailSheet` pre-fills `ReminderEditorSheet` with `linkType` ('loan'/'card') and `linkId`. No migration needed (columns exist since v8).
- **Transactions Filter Bar + Period Filter**: Added `TxPeriod.custom` with `customStart`/`customEnd` fields. Filter bar shows "Custom" chip with date-range picker dialog. Providers handle custom ranges end-to-end.
- **Gold → Assets (Wealth Hub)**: New `AssetsScreen` with two tabs — Gold (holdings + live 22K/24K rates from Metals.dev) and Net Worth (accounts + gold + cash summary). Nav label updated from "Gold" to "Assets".
- **Credit Card Annual Fee with GST**: `CardEditorSheet` adds annual fee (₹, incl. 18% GST) + renewal date picker. `CardDetailScreen` shows fee card with due-soon/overdue badges. "Add annual fee reminder" action pre-fills reminder with fee amount + GST. Uses existing `annualFeeMinor`/`feeRenewalDate` columns (since v8).

## v1.0.5

- **Bug fixes & math engine rewrite**: Rewritten `loan_math.dart` with correct EMI rounding (rupee, not paise), `EmiRounding` enum with `rupee` (default) and `paise` modes, `PrepayMode` enum (reduce-EMI / shorten-term), effective flat rate calculation, residue-free schedule sweep, `dueDay` anchoring, foreclosure payoff (principal + one month accrued interest + charges + GST), and charges/GST/minimum/payoff support in prepay flow.
- **New LoanPrepayments table**: Schema migration v10 with `LoanPrepayments` table tracking prepayments per loan, including mode, charges, GST, and payoff amounts.
- **Repository & provider updates**: `LoanRepository.applyPrepay`/`markPaid` with cascading delete; `LoanDetailData` carries prepayment stream, interest splits, payoff amount, and effective flat rate; `LoanDetailScreen` stats card, prepayment history, "How this is calculated" sheet, and prepay sheet with mode toggle/charges/foreclosure.
- **UI updates**: `LoanEditorSheet` live EMI preview with effective rate hint; dashboard `skipLoadingOnReload`; bottom nav single-line labels; chips & Quick Add redesign; all 690 tests passing.

## v1.0.4

- Quick Add redesign shipped; amount TextEditingController; chips set/add via long-press; single scroll row; amount intrinsic/right-aligned in rows; bottom nav labels single-line; 360/411dp + 200% text tests pass; dashCacheProvider/skipLoadingOnReload/180ms AnimatedSwitcher fix; `_Body` always renders both sections; FAB chooser; `PersonLedgerSheet`; dropdown overflow fixed.

## v1.0.3

- Initial release features.