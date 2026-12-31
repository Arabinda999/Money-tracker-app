# Dhan Diary — Product Roadmap

_Last updated: 2026-12-27 (v2.2.0 released: B4 onboarding, B1 spending forecast, B2 month recap, B3 bill calendar, B6 UPI autopay / mandate tracker, B7 round-up reminder, Home redesign, motion tokens and B5 localisation phases 1-9 complete and Sync surface fully localised)_

This document is intentionally short and honest. It records where the app
really is, what the competition does better, what we will build next (and in
what order), and how we will know whether it worked.

---

## 1. Where Dhan Diary stands today

**What is already strong**

- **Offline-first and private by construction.** No sign-in, no developer
  backend, no ads, no analytics SDK. Records stay in the app-private SQLite
  database (`allowBackup="false"`), backups are passphrase-encrypted
  `.ambackup` files, and folder sync is credential-free and encrypted.
- **Broad manual money toolkit.** 3-tap quick entry, envelopes and overall
  budgets, EMI loans with amortisation and prepayment analysis, credit cards
  with bills/utilization, gold, goals, net worth, assets, reminders, reports
  with PDF/CSV export, CSV/PDF import, on-device document OCR and payment
  message parsing (paste/share on Play; opt-in inbox scan on sideload).
- **Full data ownership.** Local backup/restore, CSV export, delete-all-data
  (including attachments and keys), and an undo snackbar for transactions.

**What is still weak (candidly)**

- **Home is dense and was not inset-safe.** The header used to scroll under
  the system status bar and collide with the clock. Fixed in v2.1.0 with a
  pinned translucent top bar.
- **Not every screen is localised.** Navigation, quick entry, Settings,
  Profile, the app-lock manager / PIN / lock-screen flow, Home, Goals, Net
  Worth, Budgets, Cards detail, Loans/Reports/Transactions labels and Reminders
  have en/hi/or strings. **Sync and SMS capture are now fully localised en/hi/or**,
  while older surfaces (Assets, Gold, import, GST scanner, bill split, voice
  entry, tax saver and secondary labels inside partially localised screens) are
  still English. The in-app language switcher is all-or-nothing, so mixed-language
  screens may remain visible; B5 phases 1-9 completed, but native Hindi/Odia
  review continues.
- **Advice is thin.** The app records and reports well, but does little to
  help a user decide what to do next. The new savings-rate insight and
  round-up planner are first steps; there is no forecasting or nudge engine.
- **No automatic account or balance awareness.** Everything is manual or
  imported. There is no bank balance sync, and that is a deliberate privacy
  trade-off rather than an accident.
- **Sharing is one-way.** CSV/PDF export and the new monthly text summary let
  a user send data out, but there is no way to track shared household expenses
  or split a bill inside the app.
- **Onboarding was minimal (fixed in v2.2.0).** A new user used to land on
  Home with demo data / empty states. Guided first-run onboarding (language,
  name, income day, first budget, optional demo data) shipped in v2.2.0; see
  `docs/ONBOARDING_GUIDE.md`.
- **Metric visibility is limited by our own privacy promise.** Without
  analytics we cannot see in-app retention directly; we rely on Play Console
  aggregate data, moderated testers and voluntary feedback.

---

## 2. Target user

An Indian salaried or self-employed adult (25–45) who tracks money on an
Android phone, receives salary once a month, pays EMIs and credit-card bills,
uses UPI for most spending, and cares about privacy. Secondary user: a
budget-conscious household member who wants a simple shared view without
connecting a bank account.

**Non-negotiable product rules**

1. Adding an expense stays **under 5 seconds and 3 taps**.
2. Offline-first: every core flow works with no network. No sign-in, no ads.
3. Money math lives in one tested library; no floating-point rupee totals.
4. No shaming copy, no streak guilt, no dark patterns.
5. Data leaves the device only when the user explicitly exports or shares it.
6. Every new surface ships with en/hi/or strings, TalkBack labels, 360 dp and
   200% font checks, and respects reduce-motion.

---

## 3. Competitor gaps

Observed from public positioning and common user expectations; not a feature
audit of every tier. "Gap for us" means what a user coming from that app would
miss, or what we can credibly do better.

| App | What they do well | Where they fall short for our user | Gap for Dhan Diary / opportunity |
| --- | --- | --- | --- |
| **Walnut** | SMS-based automatic expense capture, bill reminders, split expenses, loans/cards on Android | Cloud account required; SMS parsing and cloud storage raise privacy concerns; less depth for manual loan schedules, prepayment and offline use | Match the "it just captures spends" feeling on sideload with on-device parsing, and win on privacy + EMI depth. Our Play build needs paste/share import to stay compliant. |
| **Money Manager** | Simple manual double-entry style tracking, desktop companion, long track record | Dated UX, weak Indian EMI/card/goal specifics, no on-device SMS or document import | Faster entry, better Indian money maths (reducing/flat EMI, foreclosure, gold), and modern accessibility. |
| **Wallet by BudgetBakers** | Bank connections, multi-currency accounts, strong budgeting and reports | Subscription for pro features, bank aggregation depends on third parties/network, account required | Own your data locally with no subscription lock-in; add clearer forecasts and month recaps without bank credentials. |
| **Splitwise** | Shared expenses, groups, settle-up, receipts | Not a personal finance app; no budgets, assets, loans/EMIs or net worth | A future offline "shared expenses" ledger for households/friends could cover the common case without a social network. |
| **Fi** | Neobank experience, salary-account view, automated insights, savings tools | Tied to Fi's banking/account aggregation and cloud; not a neutral diary for cash/other banks | Provide "safe to spend"/savings-rate guidance locally on whatever data the user already tracks. |
| **Jupiter** | UPI-first neobank, rewards, spend insights, goal pots | Needs account/UPI linkage; cloud; incentives around spending | "Found money" (round-up planner) and goals without opening a new account or linking UPI. |
| **CRED** | Credit-card bill management, rewards, payment reminders | Credit-card-only, cloud, payment/rewards centric; not a full expense diary | Keep deep card bill/utilization tracking local; do not chase payments/rewards. |

**Where we can win:** privacy-first offline depth + Indian money maths +
fast manual capture + honest guidance. **Where we should not compete:** bank
aggregation, bill payments, rewards marketplaces, social feeds.

---

## 4. RICE-scored backlog

Scoring: **RICE = (Reach × Impact × Confidence) ÷ Effort**.

- **Reach (1–10):** share of active users who would touch it each quarter.
- **Impact (0.25–3):** expected lift in the north-star or retention for those
  users (1 = moderate, 2 = high, 3 = massive).
- **Confidence (0.5–1.0):** how sure we are about reach/impact.
- **Effort (person-weeks):** implementation + tests + en/hi/or strings +
  accessibility review.
- RICE is a prioritisation aid, not a promise. Items that risk privacy, cold
  start or entry speed are rejected regardless of score.

### 4.1 Shipped in v2.1.0 (top 3 low-effort, high-impact picks)

| ID | Item | R | I | C | E (weeks) | RICE | Status |
| --- | --- | --- | --- | --- | --- | --- | --- |
| A1 | **Savings-rate insight on Dashboard** — `(income − spent) / income` card with factual tone, deficit handled without shaming, privacy-masked amounts | 8 | 2.0 | 0.9 | 0.5 | **28.8** | Shipped |
| A3 | **Share monthly summary as text** — clean share sheet text from Reports, localised labels, no data leaves device unless tapped | 4 | 1.5 | 0.8 | 0.4 | **12.0** | Shipped |
| A2 | **Round-up savings planner on Goals** — rounds this month's expenses to next ₹10/₹20/₹50 (step persisted), shows spare change and prefills a 12-month goal | 5 | 2.5 | 0.8 | 1.0 | **10.0** | Shipped |

Why these three: all are **≤1 person-week**, need **no new permissions or
backend**, reuse existing tested data (`DashData`, transaction rows,
`monthReportProvider`), work offline, and directly address "the app records but
does not help me save". Other high-RICE ideas were already built in earlier
releases (no-spend insights, category donut, top categories, duplicate
transaction, last-month budget hint, login streak, subscription audit, bill
split, dashboard section), so they were excluded from this cycle. A1, A3 and
A2 are the three highest-scoring items that are both unbuilt and ≤1 week of
effort.

### 4.2 Remaining backlog (ranked by RICE)

| Rank | ID | Item | R | I | C | E (weeks) | RICE | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| **Shipped in v2.2.0** | B4 | **Guided first-run onboarding** (language, income day, first budget, optional demo data) | 10 | 2.0 | 0.8 | 2.0 | **8.0** | 4-step wizard in en/hi/or, shipped in v2.2.0 (`docs/CALCULATIONS.md`). Only shown on first run, so cold start is unchanged. Demo data is explicit opt-in. |
| **Shipped in v2.2.0** | B1 | **30-day spending forecast** on the Home hero ("at this pace, month-end spend is ₹X") | 7 | 2.0 | 0.7 | 1.5 | **6.5** | Pure linear pace on existing daily spend, shipped in v2.2.0 (`docs/CALCULATIONS.md`). Hidden in the first 4 elapsed days, on the last day of the window, and when nothing is spent; always labelled "≈ / estimate", never stated as fact. |
| **Shipped in v2.2.0** | B2 | **"What changed this month" recap** (optional local reminder / Home card comparing category shifts) | 7 | 1.5 | 0.7 | 1.5 | **4.9** | Home card only (no reminder in this pass), shipped in v2.2.0 (`docs/CALCULATIONS.md`). Like-for-like days vs last month; top 3 shifts ≥₹500 and ≥20%; hidden with <5 days, no baseline or no real shift. Computed locally; no telemetry. |
| **Shipped in v2.2.0** | B3 | **Bill calendar month view** (EMIs, card due dates, reminders on one month grid) | 6 | 1.5 | 0.8 | 1.5 | **4.8** | Read-only month grid merging unpaid loan EMIs, unpaid card statement balances and active standalone reminders, shipped in v2.2.0 (`docs/CALCULATIONS.md`). Linked loan/card reminders are skipped to avoid double counting; opened from Home's Upcoming strip and the Reminders menu. Computed locally; no telemetry. |
| **Shipped in v2.2.0** | B6 | **UPI autopay / mandate tracker** (from imported statements + manual add) | 6 | 2.0 | 0.7 | 2.5 | **3.4** | Local mandate tracker in Settings → Automation, shipped in v2.2.0 (`docs/CALCULATIONS.md`). Manual add/edit/pause/resume/delete plus review-only suggestions from explicit autopay markers in imported expense rows; distinct from subscription audit/recurring detection (no duplicate pattern logic). Additive `upi_mandates` table (schema v17), no network, privacy-masked amounts. |
| **Phases 1-9 completed; B5 open** | B5 | **Finish hi/or localisation** of remaining surfaces and run native review | 9 | 1.5 | 0.8 | 4.0 | **2.7** | **Phases 1–9 finished:** phase 1 covers the Settings screen, Profile page and sheets, preference summaries, app-lock / block-screenshots tiles and startup error screen; phase 2 covers the app-lock manager, PIN setup/change/disable sheets, lock screen (including forgot-PIN reset and lockout messages), localized biometric prompt reason and PIN keypad icon semantics; phase 3 covers the Quick Entry (3-tap add) sheet (title, segments, empty states, step headers, button labels, success toast, semantic labels, Undo snackbar; `entryRemoved` and `updated` getters backfilled); phase 4 covers the Home screen (greeting, privacy/reminders/settings tooltips, forecast sheet, recap card, upNext tools strip, safe-to-spend breakdown, upcoming bills strip); phase 5 covers Goals (list, empty state, wizard steps, detail actions, add-money dialog), Net Worth (app bar, empty state, liabilities heading, customise sheet, Done), Budgets (app bar, category envelopes header, empty state, envelope editor, roll-over switch), Cards detail (title, load/not-found states, cycle and statement headings, Pay bill), Loans detail and editor sheets (cost summary, APR/IRR explainers, charges, prepayment, sanction scan, lender fields) and Reports/Transactions export and list labels (PDF/CSV, range/month/year, Load more, title); phase 6 localises `AppDate` month and weekday names (31 new keys; 769 keys at full parity) so transaction dates, report charts/summaries, bill calendar, reminders and export month labels follow the in-app language; phase 7 localises Reminders — list, calendar day header, notification-health banners, reliability guide, editor, kind and repeat labels, due/lead/time labels and notification channel/actions/test copy (85 new keys; 854 keys at full parity), with `ReminderMath` labels following the active language like `AppDate`; phase 8 localises the Assets hub and Gold Tracker (67 new keys; 921 keys at full parity); phase 9 localises Bill Split, Tax Saver and the GST invoice scanner (92 new keys; 1013 keys at full parity). AI drafts pending native review; `test/localization_core_test.dart`). **Still open:** Sync, SMS capture, document/CSV/PDF import, voice entry and human native Hindi/Odia review. Required before release notes claim "available in Hindi and Odia". |
| **Shipped in v2.2.0** | B7 | **Round-up reminders** ("set aside ₹X this week") | 3 | 2.0 | 0.6 | 2.0 | **1.8** | Optional weekly reminder on the Goals round-up card (off by default): Monday 09:00 prompt for this Monday–Sunday week's spare change at the saved ₹10/₹20/₹50 step. Opt-in switch asks for notification permission; denied permission keeps it off with a short explanation. No automatic debits, no network; a week with no spare change cancels the prompt. Privacy-masked amount, en/hi/or copy, 360 dp / 200% text checked. See `docs/CALCULATIONS.md`. |
| 8 | B10 | **Multi-device sync pairing UX** (QR/key exchange on top of encrypted folder sync) | 3 | 2.5 | 0.7 | 4.0 | **1.3** | Strong privacy-preserving sync story, small reach. |
| 9 | B9 | **Investment / MF price tracking** (manual folio + optional daily NAV fetch) | 4 | 2.5 | 0.6 | 6.0 | **1.0** | Network fetch conflicts with the offline promise; needs opt-in and caching. |
| 10 | B11 | **Bank account aggregation (AA)** | 9 | 3.0 | 0.4 | 12.0 | **0.9** | High compliance, cost and privacy risk. Evaluate only as explicit opt-in later; never default. |
| **Shipped in v2.4.0** | B8 | **Offline shared-expense ledger** for households/friends (Splitwise gap) | 4 | 2.0 | 0.6 | 6.0 | **0.8** | Shipped in v2.4.0 (`docs/b8_plan.md`). Settings -> Tools -> Split bills is a full offline ledger with per-member settle-up, outstanding totals and settled state; encrypted `.dhanShare` export/import uses PBKDF2-HMAC-SHA256 + AES-256-GCM and merges by date + normalised title while preserving local state. No accounts, network or new permissions; en/hi/or copy. |

**Not doing now:** ads, credit-card bill payment, rewards, lending, social
feeds, cloud storage of plaintext data, dark-pattern streaks.

---

## 5. Three-release plan

### v2.1.0 — Trust, polish and quick wins (released 2026-12-20)

Theme: make the existing app trustworthy and give users one clear next step.

- Reliable loan delete (single transaction, undo, broken-loan repair) and
  corrected loan/card totals (see `docs/LOAN_DELETE_ROOT_CAUSE.md`).
- Home money-tips card: 252-tip multilingual catalog, persisted shuffle bag,
  context rules, quiet settings, share-as-image
  (`docs/TIPS_GUIDE.md`, `docs/TIPS_TRANSLATION_REVIEW.md`).
- Quick wins A1 savings-rate insight, A2 round-up planner, A3 shareable
  monthly summary.
- UI fixes: pinned status-bar-safe Home top bar; Loans has one primary add
  action (FAB chooser) instead of duplicate section CTAs.

Exit criteria: all tests green, release-mode phone checklist passed, no data
loss on upgrade from v2.0.0.

### v2.2.0 — Activation and habit (current release, 2026-12-25)

Theme: help a new user reach their first useful insight in under two minutes.

- Guided first-run onboarding (language, income day, first budget, optional
  demo data) — shipped in v2.2.0.
- 30-day spending forecast, "What changed this month" recap, bill calendar
  month view, UPI autopay / mandate tracker and the optional weekly round-up
  reminder — shipped in v2.2.0.
- Home redesign (compact pinned header, Safe-to-Spend hero with days-left
  chip and mini-stats, quick-action tools row, recap, tips, dashboard,
  upcoming bills, recent activity) plus shared motion/design tokens and
  count-up animation on the dashboard spent figure — shipped in v2.2.0.
- Localisation phases 1–8 (Settings, Profile and sheets, app-lock / screenshot
  tiles, app-lock manager / PIN sheets, lock screen, startup error screen,
  Quick Entry, Home, Goals / Net Worth / Budgets / Cards / Loans / Reports /
  Transactions labels, localised `AppDate` month/weekday names, Reminders,
  Assets and Gold Tracker) — shipped in v2.2.0. Remaining surfaces and native
  Hindi/Odia review are still open under B5.
- Complete hi/or localisation of remaining surfaces + native translation
  review; accessibility sweep (TalkBack labels, 200% font, 360 dp) on all
  screens touched.
- Success gate: D7 retention +5 pp and median entries per active week ≥3 in
  the moderated test group.

### v2.3.0 — Saving and sharing (following quarter)

Theme: turn tracking into outcomes and let households share without accounts.

- Round-up reminder shipped early in v2.2.0; goal contribution streaks
  shown factually (no shaming) remain open.
- Offline shared-expense ledger / settle-up for households and friends
  (shipped in v2.4.0, see `docs/b8_plan.md`).
- Improved encrypted multi-device sync pairing UX.
- Only if privacy review passes: opt-in investment price refresh.
- Success gate: ≥15% of goal owners create a round-up goal; export/share
  usage up; crash-free sessions ≥99.5%.

### v3.0+ — Deliberate evaluation only

- Account aggregation (AA) or any network price/bank feed requires a written
  privacy + compliance review, explicit consent, and an offline mode that
  remains fully functional. No cloud custody of plaintext data.

---

## 6. Success metrics

Because Dhan Diary has no analytics SDK, metrics come from (a) Play Console
aggregate and Android vitals, (b) moderated tester cohorts with written
consent, and (c) voluntary feedback. If we ever add local counters, they stay
on-device and are shared only with explicit opt-in.

**North-star:** weekly active users who record **≥3 entries per week**.

| Metric | Why it matters | Baseline (v2.0.0 planning) | v2.2.0 target |
| --- | --- | --- | --- |
| D1 / D7 / D30 retention | Habit formation | Not measured (no telemetry); to be baselined in first moderated cohort | D7 +5 pp; D30 ≥20% |
| Entries per active week | Core value of a diary | Estimated low single digits; to be measured | Median ≥3, p75 ≥7 |
| Time to add an expense | Product rule (<5 s, 3 taps) | Manual stopwatch in usability sessions | ≤5 s for 9/10 tasks |
| First-session setup | Budget/goal/income set in first session | Not measured | ≥40% of new users set income day or a budget |
| Tip card engagement | Is guidance welcome, not noisy | New in v2.1.0 | ≥25% tap "Next" or a tip action; <10% disable tips |
| Goal creation | Savings action | Tracked in cohort survey | ≥20% of active users own a goal; round-up goals ≥15% of goal owners |
| Share/export usage | Word-of-mouth loop | Not measured | ≥10% of monthly actives share/export in a month |
| Crash-free users | Trust | Tracked by Play vitals | ≥99.5% |
| Cold start | Must not regress | Regression-tested in QA | ≤2.5 s on a mid-range phone |
| APK size | Direct-download friction | Reported per release | No unexplained growth >3% per release |

**Anti-metrics we refuse to optimise:** time-in-app, daily notification taps,
streak length at the cost of guilt, or anything that requires sending
transactions to a server.

---

## 7. Risks and open questions

- **Localisation debt:** partial hi/or coverage makes the language selector
  show mixed screens. Guided onboarding (B4) and B5 phases 1-9 (Settings,
  Profile, preference sheets, app-lock / screenshot tiles, app-lock manager /
  PIN sheets, lock screen, startup error, Quick Entry sheet, Home, Goals,
  Net Worth, Budgets, Cards detail, Loans detail/editor, Reports/Transactions
  export/list labels, Reminders list, calendar header, health banners,
  reliability guide, editor, kind/repeat labels and notification copy, Assets
  and Gold Tracker, plus localised `AppDate` month and weekday names) ship
  en/hi/or strings; the language switch updates the app locale and
  `ThemeSettings` together. Remaining feature surfaces (Sync, SMS capture,
  import, GST scanner, bill split, voice entry, tax saver and secondary labels
  inside partially localised screens) are still English, so B5 stays open and
  the selector still shows mixed screens until the remaining surfaces land.
- **Translation quality:** Hindi and Odia strings added for tips, v2.1.0
  quick wins, guided onboarding, the spending forecast, the month recap, the
  bill calendar, the UPI autopay / mandate tracker, the weekly round-up
  reminder (7 keys) and B5 phases 1-9 (Settings
  / Profile / security tiles / startup error plus app-lock manager / PIN
  sheets / lock screen / Quick Entry / Home / Goals / Net Worth / Budgets /
  Cards / Loans sheets / Reports-Transactions labels, localised `AppDate`
  month/weekday names, Reminders labels, editor, reliability guide and
  notification copy, plus Assets and Gold Tracker; 921 keys at full parity)
  are machine-assisted and flagged for native
  review in `docs/TIPS_TRANSLATION_REVIEW.md`; new UI strings follow the same
  rule and should join that review before release notes claim full support.
- **Privacy vs automation:** the competitor gap on automatic capture can only
  be closed on-device (sideload SMS parsing) or via explicit user paste/share
  (Play). Any cloud or AA step needs a separate review.
- **Test device coverage:** release-mode phone checks still need a physical
  device; emulator logcat is unavailable when adb is unauthorised (see
  `docs/LOAN_DELETE_ROOT_CAUSE.md`).
- **Measurement:** without telemetry, retention claims must stay modest and
  be backed by tester cohorts, not vanity numbers.

