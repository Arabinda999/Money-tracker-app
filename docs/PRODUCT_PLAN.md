# Arabinda Money — Product Plan & Phase Log

Personal finance app for Arabinda. Android-first (Flutter), INR default, offline-first,
private by design, speed-of-entry as the core principle.

## Core principles
1. **Add an expense < 5 seconds, ≤ 3 taps.** Everything else is secondary.
2. **Offline-first.** All data local (SQLite via Drift). No network needed for any core flow.
3. **Private.** No ads, no tracking. Card numbers/CVV/passwords are never stored.
4. **Indian by default.** ₹ with lakh/crore formatting, salary-day month windows.

## Screens (final IA)
| Screen | Contents | Phase |
|---|---|---|
| Onboarding (3 steps) | name, income, month start day, currency, accent/theme, privacy | 1 ✅ |
| Home | time-aware greeting, daily tip, month card (spent/income/savings, safe-per-day, budget ring), upcoming dues strip, recent 5 | 1 shell ✅, full 3 |
| Quick Entry sheet (FAB) | keypad, Expense/Income/Transfer, category chips, account picker, date (yesterday), note, photo, tags, repeat-last, voice | 2 |
| Transactions | searchable list, filters, swipe edit/duplicate/delete + undo | 2 |
| Budgets | overall + envelopes, 50/30/20 template, alerts, rollover | 4 |
| Loans & Cards | EMI loans + amortization, prepayment calc, person ledger; cards, cycles, utilization | 5–6 |
| Reminders | local notifications, exact alarms, actions, calendar of dues | 7 |
| Reports | month swipe view, heat-map, yearly chart, search, CSV/PDF | 8 |
| Settings | profile, appearance, privacy, backup, delete-all | 1 shell ✅, 9 |
| Extras | goals, subscriptions, bill splits, calculators, Report Card, i18n (en/hi/or) | 9 |

## Phase log
- **Phase 1 ✅ Foundation** — clean-architecture scaffold, 22-table Drift schema (v1),
  Indian money/date formatting (unit-tested), Material 3 theming (light/dark/AMOLED + 6 accents,
  instant-apply), privacy mode (₹••••), 3-step onboarding with seed data, app shell with
  bottom nav + FAB, live Home summary (reacts to DB), Settings with working theme/privacy/
  edit-profile/delete-all-data. Analyzer: clean. Tests: 30 passing.
- **Phase 2 ✅ Quick Entry + Transactions** — hero 3-tap keypad sheet (type amount → tap
  category chip saves instantly; Save button always visible), Spend/Income/Move kinds,
  From/To account pickers for transfers, Today/Yesterday/date picker row, note field with
  **SmartSuggest** auto-category (habit + keyword match, manual pick wins), one-tap
  **Repeat-last** chips, edit mode with delete + undo; Transactions screen with day-grouped
  list, live stats row, search, kind/period/account filters, swipe-right duplicate and
  swipe-left delete, all with undo; Home "See all" jumps to Txns, rows open the edit sheet.
  **Fix found on-device**: snackbars with an action persist forever in current Flutter
  (`SnackBar.persist` defaults to `action != null`), jamming the queue — now every
  confirmation auto-dismisses (4 s) and a new one replaces a visible one instantly
  (`core/widgets/snack.dart`). Analyzer: clean. Tests: **51 passing** (incl. 3-tap save+undo,
  suggestion path, income kind, snackbar auto-dismiss). Verified on emulator: 3-tap save,
  live ₹ updates, repeat, list, filters, swipes, edit sheet.
- **Phase 3 ✅ Dashboard** — Home dashboard section with Today/Week/Month `SegmentedButton`
  (Week = Monday-based, Month = profile incomeDay window), spend headline with a
  **trend pill** (▲/▼ % vs the previous same-length window; neutral "no spend …" pill),
  category **donut** (top-5 + Other, ring gaps, total in the centre), zero-filled
  **daily bars** (per-bar amounts when ≤8 days, peak label + thinned labels for month,
  today highlighted in the scheme primary), **top-5 categories** with proportional bars,
  and two **insight mini-cards** (biggest expense, busiest day). New schema v2 migration:
  `isDemo` flag on transactions + deterministic ~90-row **demo dataset** (salary/rent/SIP
  anchored to the month window, weekday chai + auto routine, Saturday Swiggy, one-offs,
  transfers — stamps clamped ≤ now), toggled from Settings (Data) or the one-tap
  "Try demo" empty-state button; hard-removes only `isDemo` rows, idempotent load,
  live via `tableUpdates({transactions, prefs})`.
  **Two fixes found on-device**: (1) both master streams (`dashProvider`,
  `homeSummaryProvider`) called `ref.read(...)` inside `compute()` *after* awaits —
  invalidation (period switch / pull-to-refresh) disposed the provider mid-flight and
  Riverpod threw "Cannot use the Ref … after it has been disposed"; repos are now captured
  once at stream start and compute() never touches `ref`. (2) a stray tap on the
  "Demo data" chip hard-deleted the dataset instantly — the chip's snackbar now offers
  **Undo** (restores via idempotent `load()`). Charts and all amounts fully mask in
  privacy mode (painters skip numeric labels; legends show percentages only).
  Analyzer: clean. Tests: **64 passing** (window maths, aggregates: category/day/biggest
  + inclusive-start/exclusive-end bounds, demo service incl. idempotency & clamping,
  dashboard widget: render / period switch / privacy mask). Verified on emulator: full
  walkthrough with demo data (month ₹26,673 ▲138%, week ₹4,060 ▼82% green, today ₹245
  ▼49%, donut Rent 45%…, bars peak ₹12,805, insights House rent ₹12,000 / Tue 3 Nov
  ₹12,805), pull-to-refresh, privacy masking everywhere, demo off→on cycles and chip
  Undo — logcat clean on the fixed build (shots 23–36).
- **Phase 4 ✅ Budgets** — overall monthly budget + per-category envelopes measured over the
  profile's income-day window (same window as Home and the dashboard). Pure, unit-tested
  `BudgetStatus` math: rollover = unused budget from the previous window (overspend never
  carries negative), health = on-track < 80% < watch < 100% < over, bar/ring colours mirror
  the shared `ProgressRing` thresholds. Budgets screen: status card (spend headline, big ring,
  budgeted/left, days left, over/watch alert line), overall-budget card, envelope rows with
  proportional bars, "Left/Over ₹x" status, "↻ +₹x rolled" notes, delete-with-Undo, and an
  editor bottom sheet (category dropdown for new envelopes, ₹-rounded "Last month" ActionChip
  + "This month" InputChip hints — hidden in privacy mode, rollover switch, save guard that
  never turns a missing pick into an overall budget). Demo dataset now seeds an overall
  ₹30,000 budget + 5 envelopes (Food/Groceries/Transport/Utilities/Entertainment) so the
  screen shows a green/watch/over mix; removed with the demo rows. Home ring falls back to
  the sum of envelopes when no overall budget exists. Schema v2→v3: `isDemo` on budgets.
  **Three fixes found while building/verifying**: (1) opening a fresh drift `watch()` query
  on every master-stream cycle both churned subscriptions and **wedged FakeAsync in widget
  tests** (a cancel-after-delivery of a data-bearing watch stream stalls the test zone's
  timers) — master streams now re-fetch with plain one-shot queries; `tableUpdates` remains
  the only reactivity channel. (2) the status-card alert overflowed 290 px on a 720 dp phone
  (now `Expanded` + ellipsis) and had a `'…$d.watchCount…'` interpolation bug rendering
  "Instance of 'BudgetsViewData'…" (now `${d.watchCount}`). (3) the envelope editor read a
  lazy stream's `.value` before its first emission (always null → false "every category has
  an envelope" guard) — it now awaits the provider's future; the picker uses a one-shot
  category snapshot. Analyzer: clean. Tests: **80 passing** (budget maths incl. rollover &
  thresholds, repository upsert/delete/restore/sums/join-order, demo budgets incl.
  idempotency, widget: render/health labels/alert, privacy mask, delete→Undo, add-envelope
  sheet, create-overall editor). Verified on emulator: full walkthrough with demo data
  (status card ₹27,413 of ₹30,000 = 91% watch; envelope mix Food 93% amber, Groceries 72%
  blue +₹20 rolled, Transport over ₹140 red, Utilities 83% amber, Entertainment over ₹120
  red; add Health ₹2,000 live; edit via ₹600 last-month chip; delete→Undo restores in sorted
  position; full ₹•••• masking; Home ring 91% + Safe/day ₹199) — logcat clean (shots 37–48).
- **Phase 5 — Loans** — EMI loans with a full amortization schedule and a prepayment
  calculator (person ledger intentionally deferred until after Cards). Pure, unit-tested
  `LoanMath`: `emiMinor` (reducing = P·r·(1+r)ⁿ/((1+r)ⁿ−1); flat = P·rate·n/12; zero-rate
  = P/n), `flatInterestMinor`, `schedule` (per-row integer paise with a drift-sweep rule
  that folds sub-rupee rounding into the last row — no stub months), `prepay` (extra lands
  with the NEXT installment, EMI unchanged → tenure shortens). Loans tab: summary header
  (total outstanding, monthly EMI outflow, active count), loan cards with progress bar,
  outstanding, next EMI, delete-with-Undo, and a Phase-6 Cards teaser; detail screen: ring
  header (% repaid), next-EMI "Mark paid" card, prepay card, schedule rows with P/I split
  and paid ticks; `PrepaySheet` shows live savings (interest saved, months earlier, EMIs
  remaining, outstanding after) before applying. Editor bottom sheet auto-computes the EMI
  (no manual override — live "Monthly EMI · reducing balance" preview), clamps due-day via
  `AppDate.daysInMonth`, first EMI = due-day of the month after start. Repository
  semantics: `updateLoan` recomputes the EMI from **outstanding over remaining months** so
  edited terms never generate a schedule past tenure (tail regeneration carries
  flat-principal/tenure overrides so term edits re-compute flat interest while
  prepayments keep the original); `markPaid` writes a real expense transaction (category
  "EMI & Loans" when present, only when the loan has an account); `restoreLoan` re-inserts
  with fresh ids. Demo dataset seeds an SBI car loan ₹4.5 L @9.2% reducing 48m (13 months
  in, due day 5) and an HDFC personal loan ₹2 L @13.5% reducing 24m (7 months in) with
  past EMIs marked paid silently; `isDemo` columns added (schema v3→v4). **Fix found while
  verifying**: `AppDate.addMonths` used Dart's truncating `~/`, so negative offsets
  crossing a year boundary landed in the wrong year (Jan − 1 month → Dec *next* year) —
  this silently corrupted the car loan's seed start and would also break previous-window
  budget/dashboard comparisons every January; fixed with an euclidean modulo year-step +
  regression tests. Analyzer: clean. Tests: **109 passing** (loan maths incl. reducing/
  flat/zero-rate/prepay/sweep, repository lifecycle, addMonths regressions, demo seeds,
  widget: render, mark-paid, prepay preview+apply, editor create, delete→Undo, privacy).
  Verified on emulator: full walkthrough — mark-paid advanced the schedule (₹3,43,923 →
  ₹3,35,319, 13/48 → 14/48) and posted an ₹11,241 "EMI & Loans" expense to Txns; prepay
  ₹10,000 preview showed ₹2,854 interest saved / 1 month earlier / ₹3,16,649 outstanding
  after, and applying turned EMI #15 into ₹21,241 "includes ₹10,000 prepayment" with the
  tenure shortening to 47; editor live preview ₹9,750 for ₹3 L @10.5% over 36m; delete →
  Undo restored the loan; privacy masked every amount to ₹•••• while keeping rates,
  counts and dates readable; logcat clean (shots 49–60).
- **Phase 6 — Cards ✅**. Credit cards live on the Loans & Cards tab. Schema v4→v5 adds
  `isDemo` to accounts/cards/statements plus `idx_cardstmt_cycle` — a **unique** index on
  `(card_id, cycle_start)` so re-materialising a cycle can never duplicate a bill. Pure
  `card_math`: last/next/previous statement dates, cycle windows, due-date roll (due day ≤
  statement day → next month), minimum due = 5% rounded **up** to the rupee with a ₹200
  floor (₹7,150 → ₹358), utilization bands (<30% healthy, <70% watch). `CardRepository`:
  owed = expenses − refunds/credits + transfers out; a statement's `totalDue` is its
  cycle's spend − refunds (payments settle bills, they do not rewrite cycle totals);
  `refreshStatements` is idempotent, skips zero-activity cycles and materialises back to
  the card's creation date; `_settlePayments` recomputes **every** statement from zero on
  each run and pours payments oldest-bill-first **with carry** (one payment can spill
  across several bills), so deleting a payment self-heals the bills; changing statement
  or due day wipes and re-derives history. Delete is FK-safe (transactions nulled first,
  statements then card) and Undo restores the card + bills with fresh ids. **Latent Phase
  5 bug found here**: `deleteLoan` left `transactions.loan_id` pointing at the removed
  loan — with FKs enforced that threw SqliteException(787) after mark-paid; fixed the same
  way. Demo seeds HDFC Millennia (₹1.5 L, stmt 5 / due 25) and Axis Ace (₹2 L, stmt 20 /
  due 5) with spends and bill payments — owed strip shows ₹8,288 of ₹3.5 L across two
  cards. **UI**: cards section under the loans on Loans & Cards (owed/limit strip, bill
  or Paid ✓ pill, utilization bar), card detail (utilization ring, statement card with
  min due, "this cycle so far", cycle list, past statements), pay-bill sheet (Full/Min
  chips, prefilled amount, pay-from account, owed-after preview), add/edit editor with
  live next-statement preview, reusable or auto-created card account, privacy masks every
  amount (₹••••). **Fix found while verifying**: the one-shot accounts snapshot was never
  invalidated after a card creates its account (or after demo load/remove and wipe), so
  editor dropdowns stayed stale for the session — now invalidated on save/toggle/wipe.
  Analyzer: clean. Tests: **158 passing** (card maths incl. due-date roll and min-due
  rounding, repository settle/carry/idempotency/migration, widget: render, detail,
  pay-bill, editor + account reuse, delete→Undo, privacy). Verified on emulator: paid the
  ₹3,869 HDFC bill (min ₹200 → Full chip) — owed fell ₹6,248 → ₹2,379, the card flipped to
  "All bills paid", both past statements showed Paid ✓ (₹3,869 and ₹7,150 with min 358)
  and the transfer appeared in Txns; added an ICICI Amazon Pay card (₹60,000 limit, ₹0
  owed) reusing its auto-created card account; privacy masked loans and cards; delete →
  Undo restored the card (fresh id, same account); logcat clean (shots 61–78).
- **Phase 7 — Reminders ✅**. Reminders open from a Home bell (badge = due-today + overdue
  count) and a live "Upcoming" strip — no sixth bottom tab. Schema v5→v6 adds `anchorDay`
  and `isDemo` to reminders (migration backfills `anchor_day` from `due_date`). The
  notification plugin is pinned to **flutter_local_notifications 22.0.0**: 23.x requires
  compileSdk 37, while this machine has android-34/35/36/36.1 only. Pure, unit-tested
  `reminder_math`: lead-day expansion (7/3/1/0) at the reminder's local `dueTime`,
  monthly repeat clamped through the picked anchor day (Jan 31 → Feb 28 → **Mar 31**, never
  drifts), "until paid" firing daily after the due date, snooze override, a 60-day horizon
  and at most 12 pending fires per reminder. `LocalReminderScheduler`: notification ids =
  `reminderId * 100 + slot`; a SharedPreferences id→fire-millis map means sync cancels only
  missing/changed ids instead of re-arming everything; `exactAllowWhileIdle` when exact
  alarms are granted, inexact fallback otherwise; channel `reminders`; payload
  `reminder:<id>`; actions **Mark paid / Snooze 1h / Open** are delivered in the foreground
  (`showsUserInterface: true`) so no background isolate ever opens the DB. Privacy mode
  masks the notification amount (`₹••••`). UI: Reminders screen with Overdue / Today /
  Next 7 days / Later / Done sections, a calendar view, permission + reliability banners
  with an OEM battery help sheet, an editor sheet (kind, amount, date, time, leads, repeat,
  live "reminder active" preview, Test notification, delete→Undo), mark-paid and reopen.
  The demo toggle seeds 5 removable reminders. **Bug found while verifying**: demo cleanup
  threw `SqliteException(787)` when real history referenced a demo card — `removeRows` now
  detaches `transactions.cardId` / `loanId` (sets NULL), deletes statements for demo cards
  (including legacy rows without the demo stamp), then deletes the card/loan, with a
  regression test. **Boot verified**: after a cold emulator reboot the plugin's
  BOOT_COMPLETED receiver ran ~3 minutes after boot (Android defers the broadcast) and
  restored 39 alarms. Analyzer: clean. Tests: **197 passing** (reminder maths, repository,
  demo seeding + FK-detach regression, widget: list/calendar/editor/privacy). Verified on
  emulator: add → `window=0 exactAllowReason=permission`, fired on time with all three
  actions, Snooze armed 08:53, Mark-paid from the shade moved the row to Done and cancelled
  the alarm, tapping the body opened Reminders, privacy showed `₹••••`, demo off/on clean
  (shots 79–94).
- **Phase 8 — Reports + export**. Reports opens as a swipeable calendar-month pager with
  chevrons, a tap-to-return-to-today header, and a Monthly ⇄ Yearly toggle that keeps its
  anchor in sync (the yearly chart's bar taps open that month). Calendar months were chosen
  over salary-day windows so the heat-map, month bars and export ranges all describe the
  same period; the pager spans 12 calendar years ending in December of the current year.
  Monthly page: spent/income/saved summary (savings-rate pill, per-day average that uses
  elapsed days for the current month and the full month once it has passed), a Monday-first
  spending heat-map with five intensity bands relative to the month's peak and
  tap-a-day detail, a category donut with legend (top 5 + Others), a merchant/note
  leaderboard and highlights (biggest expense, busiest day, active days, daily average).
  Yearly page: twelve zero-filled month bars (spent vs income), tap-to-open-month,
  year totals and highlights (best savings month, highest spend month, active months,
  monthly average). Empty/skeleton/error states throughout; privacy mode masks every
  figure as `₹••••` (exports are deliberately unaffected). Full-screen report search
  filters live over merchant, note, category, account, kind, date/weekday, formatted or
  raw amount and currency, with year chips, month-grouped lazy results showing counts and
  subtotals, a no-match state, and tap-to-edit through `QuickEntrySheet`. Export uses
  `share_plus` + `pdf`: a styled A4 statement (summary, category split, month-by-month
  table, top merchants, highlights) and a UTF-8-BOM CSV that Excel opens with ₹ intact;
  ranges are Month / Year / Everything, chosen from the Reports app bar (anchored to the
  visible period) or Settings (Everything). The PDF embeds Noto Sans Regular/Bold because
  the built-in PDF fonts have no ₹ glyph. The repository gained `inRange` (inclusive start,
  exclusive end, live rows newest-first) and `allRows`. Analyzer: clean. Tests:
  **225 passing** (pure report maths incl. month grids/heat levels, CSV escaping + PDF
  signatures, widget: monthly render, privacy, yearly zoom, arrows, export sheet, search).
  Verified on emulator: monthly report and heat-map, category/merchant/highlight sections,
  yearly chart → bar tap → month, search "amazon" → 3 rows in 2 months, export sheet →
  PDF generated and handed to the Android share sheet as `arabinda-money-2026-11.pdf`,
  Settings export row (defaults to Everything), and FAB clearance at the end of long
  report lists (shots 95–105).
- **Phase 9 ✅ Security, backup, extras, i18n, polish** — App lock (4-digit PIN + biometric, auto-lock after 30s background, 5-attempt lockout, "Forgot PIN" wipes data), encrypted backup/restore via `.ambackup` (VACUUM INTO snapshot + PBKDF2-AES-256-GCM), CSV import (app export format, category/account resolution, duplicate skip), i18n (English, Hindi, Odia beta) on high-traffic + Phase 9 screens, final launcher icon + splash (deep blue ₹ gradient), 27 new tests (13 security, 7 backup, 7 CSV). Analyzer clean. **252 tests green**. Verified on emulator: lock screen, biometric unlock, auto-lock grace, backup create/restore round-trip, CSV import with dedupe, language switch (en/hi/or), icon/splash display.

## Decision log (sensible defaults)
- **Storage**: Drift (SQLite). Amounts stored as **int paise** — never double. SQLCipher swap
  planned in Phase 9 (already compatible column layout).
- **Month window**: profile `incomeDay` (1–31). If user picks 29/30/31 it clamps to the
  month's real last day.
- **Day grouping**: `dateKey` text "yyyy-MM-dd" (device-local/IST) + epoch-ms timestamps.
- **Default accounts**: Cash, UPI/Bank, Credit Card, Wallet — seeded with categories.
- **Iconography**: emoji on tinted circles (zero asset weight, works on every device).
- **Windows/desktop target**: skipped (no Visual Studio on this machine); emulator + APK cover preview.

## Version 2 roadmap (prioritized)
1. **Cloud backup & multi-device** (end-to-end encrypted; Google Drive + WebDAV).
2. **UPI SMS auto-entry** with per-sender rules and a review queue (never auto-post silently).
3. **Widgets & shortcuts**: home-screen Quick-Add widget, notification shortcut, Wear OS glance.
4. **Voice entry v2**: offline STT with smart parsing ("spent 250 on groceries via UPI") — **shipped** via on-device `speech_to_text` + local parser → Quick Entry.
5. **Net-worth & goals v2**: asset classes, SIP projections, FIRE-style calculators.
6. **Shared/family mode**: two-way sync of budgets + bill splits via encrypted peer link.
7. **Plaid-free India bank import**: statement PDF/CSV importers (HDFC/SBI/ICICI/Axis formats) — **shipped** as Phase 4 import + presets.
8. **Premium one-time unlock**: unlimited custom categories, PDF themes (keeps core free, no ads).
