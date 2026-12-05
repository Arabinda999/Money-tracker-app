# Changelog

All notable changes to arabinda_money will be documented in this file.

## v1.0.5

- **Bug fixes & math engine rewrite**: Rewritten `loan_math.dart` with correct EMI rounding (rupee, not paise), `EmiRounding` enum with `rupee` (default) and `paise` modes, `PrepayMode` enum (reduce-EMI / shorten-term), effective flat rate calculation, residue-free schedule sweep, `dueDay` anchoring, foreclosure payoff (principal + one month accrued interest + charges + GST), and charges/GST/minimum/payoff support in prepay flow.
- **New LoanPrepayments table**: Schema migration v10 with `LoanPrepayments` table tracking prepayments per loan, including mode, charges, GST, and payoff amounts.
- **Repository & provider updates**: `LoanRepository.applyPrepay`/`markPaid` with cascading delete; `LoanDetailData` carries prepayment stream, interest splits, payoff amount, and effective flat rate; `LoanDetailScreen` stats card, prepayment history, "How this is calculated" sheet, and prepay sheet with mode toggle/charges/foreclosure.
- **UI updates**: `LoanEditorSheet` live EMI preview with effective rate hint; dashboard `skipLoadingOnReload`; bottom nav single-line labels; chips & Quick Add redesign; all 690 tests passing.

## v1.0.4

- Quick Add redesign shipped; amount TextEditingController; chips set/add via long-press; single scroll row; amount intrinsic/right-aligned in rows; bottom nav labels single-line; 360/411dp + 200% text tests pass; dashCacheProvider/skipLoadingOnReload/180ms AnimatedSwitcher fix; `_Body` always renders both sections; FAB chooser; `PersonLedgerSheet`; dropdown overflow fixed.

## v1.0.3

- Initial release features.