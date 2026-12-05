# Audit & Implementation Plan — v1.1.0

## Current State Summary

### Quick Entry (lib/features/quick_entry/)
- **Sheet** (`quick_entry_sheet.dart`): Custom numeric keypad implemented; taps amount → keypad, taps note → text field. Works but not a "hero" flow.
- **Providers** (`quick_entry_providers.dart`): Categories, accounts, usage counts, repeats, merchant learning — all solid.
- **Issues to fix for redesign**:
  - No step-by-step animated flow (amount → category → account → note → save)
  - No scrollable body with pinned Save bar
  - No haptics per step
  - No success animation / undo snackbar
  - No templates (quick repeats exist but not as templates)
  - Accessibility: reduce-motion, TalkBack labels, 200% font scale, landscape not explicitly handled

### Loans & Cards (lib/features/loans/, lib/features/cards/)
- **Loans tab** (`loans_cards_screen.dart`): Combined with Cards, shows total outstanding + monthly EMI. Loan cards navigate to detail.
- **Loan editor** (`loan_editor_sheet.dart`): Full CRUD with live EMI preview, reducing/flat toggle, due day chips, account picker. Good.
- **Loan detail** (`loan_detail_screen.dart`): Amortization schedule, mark paid, prepayment what-if sheet. Solid.
- **Providers** (`loans_providers.dart`): Streams with tableUpdates reactivity. Good.
- **Cards editor** (`card_editor_sheet.dart`): Full CRUD with live statement/due date preview. Good.
- **Cards detail** (`card_detail_screen.dart`): Utilization ring, min vs total due, billing cycle view, pay bill sheet. Good.
- **Providers** (`cards_providers.dart`): Streams with statement refresh. Good.

**Gaps for "Loans & Credit Cards UI — make reachable, add forms, reminders, dashboard/net-worth integration"**:
- Loans & Cards tab is reachable (bottom nav index 3) ✓
- Forms exist for both ✓
- **Missing**: Reminders integration (loan EMI due, card statement/due)
- **Missing**: Dashboard integration (monthly EMI outflow, card utilization)
- **Missing**: Net-worth integration (loan outstanding as liability, card owed as liability)
- **Missing**: "Money lent/borrowed" — `PersonLedger` table exists but no UI in Loans tab
- **Missing**: Prepayment calculator is in detail but could be more prominent
- **Missing**: Share reminder for money lent/borrowed

### Gold/Investments (lib/features/gold/)
- **Gold screen** (`gold_screen.dart`): Holdings list, portfolio summary, manual rate entry dialog. Works offline.
- **Gold rate service** (`gold_rate_service.dart`): Manual rate only, cached in SharedPreferences, stale after 24h. **No live API**.
- **Gold providers** (`gold_providers.dart`): Streams for active/sold holdings, portfolio summary, rate controller.
- **Gold editor** (`gold_editor_sheet.dart`): Full CRUD for physical gold (purity, grams, price, making charges, vendor).
- **Database** (`tables.dart`): `GoldHoldings` table with purity (18K/22K/24K), grams, purchase price, making charges, sold tracking.

**Gaps for "Investments section with live Gold rate API"**:
- **Missing**: Live Gold rate API integration (need to pick: GoldAPI.io / Metals.dev / MetalpriceAPI / Indian source)
- **Missing**: 24K/22K per g/10g, day change %, trend chart
- **Missing**: Cache + offline banner, build-time secret (--dart-define), optional toggle
- **Missing**: Jeweller-rate adjustment note
- **Missing**: Unit tests with mocked responses
- **Missing**: Silver, SIP, FD/RD, Stocks/MF manual, XIRR, portfolio total
- **Missing**: Investments section in bottom nav (currently only Gold at index 4)

### Database Schema (lib/data/db/tables.dart)
- Schema version 9 (migrations 1→9 defined in `app_database.dart`)
- Loans, LoanInstallments, CreditCards, CardStatements, GoldHoldings all present
- PersonLedger (money lent/borrowed) exists but no UI
- NetWorthSnapshots exists for trend chart
- No tables for: Silver, SIP, FD/RD, Stocks/MF, generic Investments

### Navigation (lib/features/shell/app_shell.dart)
- Bottom nav: Home(0), Transactions(1), Budgets(2), Loans & Cards(3), Gold(4), Reports(5)
- FAB opens QuickEntrySheet (tap) or VoiceEntrySheet (long-press)

---

## Implementation Order

### Phase 1: Quick Add Redesign (Hero Feature)
**Target**: ≤5s, ≤3 taps, system numeric keyboard, step-by-step animated flow, smart defaults, scrollable body, pinned Save bar, haptics, success animation, undo, templates, accessibility.

**Files to modify**:
1. `lib/features/quick_entry/quick_entry_sheet.dart` — Complete rewrite
2. `lib/features/quick_entry/quick_entry_providers.dart` — Add template provider
3. `lib/core/theme/app_theme.dart` — Ensure motion tokens respect reduce-motion
4. `lib/core/widgets/snack.dart` — Add undo snackbar variant

**Key changes**:
- Replace custom keypad with `TextField(keyboardType: TextInputType.number)` + system keyboard
- Step indicator: Amount → Category → Account → Note → Save
- Animate between steps (slide/fade, respect `MediaQuery.disableAnimations`)
- Smart defaults: last used account, most-used category for note, today's date
- Pinned bottom Save bar (always visible)
- Haptic feedback on each step completion
- Success: checkmark animation + "Added" toast with Undo (5s)
- Templates: "Quick templates" chip row from frequent (note, amount, category) combos
- Accessibility: semantic labels, TalkBack order, 200% font scaling tested, landscape layout

---

### Phase 2: Loans & Cards — Reachability, Reminders, Dashboard/Net-Worth Integration
**Target**: Loans & Cards tab fully integrated with reminders, dashboard, net-worth; PersonLedger UI added.

**Files to modify/create**:
1. `lib/features/loans/loans_cards_screen.dart` — Add PersonLedger section, reminder chips
2. `lib/features/loans/loan_detail_screen.dart` — Add "Set reminder" action
3. `lib/features/cards/card_detail_screen.dart` — Add "Set reminder" for statement/due
4. `lib/features/reminders/reminder_editor_sheet.dart` — Ensure Loan EMI / Card Due kinds work
5. `lib/features/dashboard/dashboard_providers.dart` — Add loan EMI outflow + card utilization
6. `lib/features/net_worth/net_worth_providers.dart` — Include loan outstanding + card owed as liabilities
7. `lib/features/loans/person_ledger_sheet.dart` — **New**: Add/edit money lent/borrowed with share reminder
8. `lib/features/loans/loans_providers.dart` — Add PersonLedger stream

**Database**: No schema changes needed (PersonLedger, Reminders tables exist)

---

### Phase 3: Investments + Live Gold Rate API
**Target**: Investments section with Gold (live rate), Silver, SIP, FD/RD, Stocks/MF, XIRR, portfolio total.

**Files to modify/create**:
1. `lib/features/gold/gold_rate_service.dart` — Add live API fetching (GoldAPI.io recommended)
2. `lib/features/gold/gold_providers.dart` — Add live rate provider, cache, offline banner
3. `lib/features/gold/gold_screen.dart` — Add live rate display, trend chart, 24K/22K per g/10g, day change %
4. `lib/features/gold/gold_editor_sheet.dart` — Add jeweller-rate adjustment field
5. `lib/features/investments/` — **New folder**: Investment types, providers, screens
6. `lib/data/db/tables.dart` — Add Investment tables (Silver, SIP, FD, Stock, MF)
7. `lib/data/db/app_database.dart` — Migration v10 for new tables
8. `lib/features/shell/app_shell.dart` — Add Investments to bottom nav (or merge with Gold)
9. Unit tests: `test/gold_rate_service_test.dart` with mocked HTTP responses

**API Key**: Pass via `--dart-define=GOLD_API_KEY=...` at build time. Add to CI/CD.

---

## Gold API Evaluation

| API | Free Tier | INR/g | 24K/22K | Frequency | Notes |
|-----|-----------|-------|---------|-----------|-------|
| GoldAPI.io | 50 req/mo | ✓ | ✓ (via conversion) | 1hr | Popular, USD base |
| Metals.dev | 100 req/mo | ✓ | ✓ | 1hr | Good docs |
| MetalpriceAPI | 250 req/mo | ✓ | ✓ | 1hr | Cheapest paid |
| IBJA (Indian) | Manual/CSV | ✓ | ✓ | Daily | Official but no free API |
| **Recommendation** | | | | | **Metals.dev** — best free tier (100/mo), INR native, 24K/22K, reliable |

**Decision**: Use **Metals.dev** with API key via `--dart-define`. Cache 1hr, show offline banner when stale > 24h.

---

## Migration Plan (Drift)

| Version | Changes |
|---------|---------|
| v10 (new) | Add `Investments` table (type: gold/silver/sip/fd/rd/stock/mf), `InvestmentValuations` for XIRR snapshots, `SilverHoldings`, `SipPlans`, `FdRdPlans`, `StockMfHoldings` |

Keep existing data safe: `onUpgrade` only `CREATE TABLE` / `ADD COLUMN`, never `DROP`.

---

## APK Size / Cold-Start Guardrails

- Gold API: HTTP call only when Gold screen opens (lazy), not at app start
- `http` package already in deps? Check `pubspec.yaml`
- Minify off; R8 keep rules as safety net (already)
- No new heavy deps — use `http` + `fl_chart` (already in deps for reports)

---

## Next Immediate Steps

1. **Start Phase 1**: Rewrite `quick_entry_sheet.dart` with step-by-step flow
2. **Add template provider** in `quick_entry_providers.dart`
3. **Test** on device: reduce-motion, TalkBack, 200% font, landscape

Let me begin with Phase 1.