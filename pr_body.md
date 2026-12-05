## Summary

Fixes 5 bugs with root-cause analysis, tests, and migrations:

1. **Bug 1** — Quick Add chips now update the visible TextField (added `TextEditingController`)
2. **Bug 2** — Transaction row amounts right-aligned; bottom nav labels never wrap (custom `AppBottomNav` with `FittedBox`)
3. **Bug 3** — Dashboard no longer flickers on period reload (`skipLoadingOnReload`, unified `dashCacheProvider`)
4. **Bug 4** — Loans & Cards screen always shows both sections with own CTAs; FAB chooser; `PersonLedgerSheet`; dropdown overflow fixed
5. **Bug 5** — **Major**: Loan math engine rewritten
   - EMI rounds half-up to rupee (`EmiRounding.rupee` default), not paise
   - `PrepayMode.reduceEmi` / `shortenTerm` with charges/GST/min/foreclosure
   - Effective flat rate, residue-free sweep, `dueDay` anchoring
   - New `LoanPrepayments` table (schema v10 + migration)
   - `LoanDetailScreen`: stats card, prepayment history, "How calculated" sheet, prepay sheet with mode toggle
   - `LoanEditorSheet`: live EMI preview + effective rate hint

**Testing**: 690 tests pass, `flutter analyze` clean (info only)
**Artifacts**: APKs (arm64: 52.1MB, armv7: 46.3MB, x86_64: 54.1MB) + AAB (97.1MB)
**Signing**: Same keystore as v1.0.4