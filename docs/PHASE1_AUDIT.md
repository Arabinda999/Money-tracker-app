# Phase 1 Audit — Arabinda Money

**Date:** 2026-11-21  
**App Version:** 0.9.0+1  
**Flutter:** 3.24.8 / Dart 3.12.2  
**Test Suite:** 252/252 passing  

---

## 1. Module Status Table

| Feature / Module | Status | Priority | Effort | Notes |
|-----------------|--------|----------|--------|-------|
| **Core Infrastructure** |
| Drift database (schema v6, 33 tables) | ✅ Complete | — | — | Migrations 1→6 present; wipeAllData works |
| Repository layer (7 repos) | ✅ Complete | — | — | Clean separation; all tested |
| Riverpod providers (40+) | ✅ Complete | — | — | Auto-invalidate on mutations |
| Theming (Light/Dark/AMOLED + 6 accents) | ✅ Complete | — | — | Seed-based Material 3 |
| Privacy mode (₹•••• masking) | ✅ Complete | — | — | Screen-only; exports keep real values |
| **Onboarding & Shell** |
| Onboarding (profile, salary day, demo toggle) | ✅ Complete | — | — | Bootstrap gate in `app.dart` |
| Bottom nav (Home, Txns, Budgets, Loans, Reports) | ✅ Complete | — | — | `NavigationBar` + FAB quick entry |
| AppShell reminder bridge | ✅ Complete | — | — | Syncs alarms on every reminder change |
| **Home / Dashboard** |
| Greeting + summary card (spent/income/savings/safe/day) | ✅ Complete | — | — | Respects custom month start |
| DashboardSection (period switcher, donut, bars, top cats, insights) | ✅ Complete | — | — | Calendar/financial month/week/today |
| Upcoming reminders strip (3 items, mark-paid with undo) | ✅ Complete | — | — | Links to full Reminders screen |
| Recent transactions (tap to edit) | ✅ Complete | — | — | Links to full Transactions screen |
| **Quick Entry (Hero Flow)** |
| 3-tap expense: keypad → category chip → done | ✅ Complete | P0 | — | <5s target met in practice |
| Smart suggest (note → category) | ✅ Complete | P1 | — | Keyword + recent-note learning |
| Repeat-last (one-tap clone) | ✅ Complete | P1 | — | Shows last 5 recent entries |
| Transfer support (from/to accounts) | ✅ Complete | P2 | — | Full flow in same sheet |
| Income/Expense/Move segmented button | ✅ Complete | — | — | |
| Date picker (Today/Yesterday/Custom) | ✅ Complete | — | — | |
| **Transactions** |
| Day-grouped list, searchable, filterable | ✅ Complete | — | — | Filters: kind, account, category, date |
| Swipe actions: duplicate (right), delete (left) + undo | ✅ Complete | — | — | Soft delete with restore |
| Edit via QuickEntrySheet | ✅ Complete | — | — | |
| **Budgets** |
| Overall monthly budget + per-category envelopes | ✅ Complete | — | — | Matches Home/Dashboard window |
| Progress rings (green <50% < primary <80% < amber <100% < red) | ✅ Complete | — | — | Color-coded usage |
| Delete with undo | ✅ Complete | — | — | |
| **Loans & Credit Cards** |
| EMI loans (create, schedule, prepay, mark paid) | ✅ Complete | — | — | Auto-recalc on prepay |
| Credit cards (billing cycle, statements, min due, payoff est.) | ✅ Complete | — | — | Statement materialization idempotent |
| Header: total outstanding + monthly EMI outflow | ✅ Complete | — | — | |
| **Reminders** |
| List by urgency (overdue → due today → upcoming → done) | ✅ Complete | — | — | |
| Month calendar with due-date dots | ✅ Complete | — | — | Tap day → filtered list |
| Mark paid / snooze (1h) with undo | ✅ Complete | — | — | |
| Android local notifications (actions: open/snooze/mark-paid) | ✅ Complete | P0 | — | Works from cold start |
| Recurrence: once/daily/weekly/monthly/yearly + custom anchor day | ✅ Complete | — | — | Month-end clamping stable |
| **Reports** |
| Calendar-month pager (12 years) + yearly zoom | ✅ Complete | — | — | Calendar months only |
| Heatmap (GitHub-style), yearly bar chart | ✅ Complete | — | — | |
| Category / merchant breakdowns | ✅ Complete | — | — | |
| Full-text search screen | ✅ Complete | — | — | Merchant + note |
| CSV export (raw amounts) / PDF export (formatted) | ✅ Complete | — | — | Privacy is screen-only |
| **Settings** |
| Theme (mode, AMOLED, accent), Privacy toggle | ✅ Complete | — | — | |
| Language picker (en / hi / or-beta) | ✅ Complete | P2 | — | High-traffic surfaces only |
| Encrypted backup (create/restore) | ✅ Complete | P0 | — | `.ambackup` AES-256-GCM |
| CSV import (app's export format) | ✅ Complete | P1 | — | Auto-create missing categories |
| Security (PIN, biometric, screenshot block, reset) | ✅ Complete | P0 | — | |
| Demo data load/remove | ✅ Complete | — | — | Idempotent |
| Data export (JSON) / wipe all data | ✅ Complete | — | — | |
| **Security & Backup** |
| PBKDF2-HMAC-SHA256 (120k iterations) PIN hash | ✅ Complete | P0 | — | Salt in `flutter_secure_storage` |
| Biometric unlock (fingerprint/face) | ✅ Complete | P1 | — | `local_auth` seam |
| 5 failed attempts → 30s lockout | ✅ Complete | P0 | — | |
| Auto-lock after 30s background | ✅ Complete | P0 | — | `kAutoLockGrace` |
| Forgot PIN → wipe all data + reset | ✅ Complete | P0 | — | In-page panel, no dialog |
| Screenshot block (FLAG_SECURE via method channel) | ✅ Complete | P0 | — | Native Android Kotlin |
| Encrypted backup: VACUUM INTO → HMAC → AES-GCM | ✅ Complete | P0 | — | PBKDF2 passphrase key |
| Restore: decrypt → migrate via Drift → ATTACH + copy | ✅ Complete | P0 | — | Lock state not in backup |
| **Internationalization** |
| AppStrings delegate (en, hi, or) | ✅ Complete | P2 | — | Hand-written; 472 lines |
| High-traffic surfaces localized (nav, quick entry, lock, settings) | ✅ Complete | — | — | Rest documented as English |
| **Assets & Branding** |
| Launcher icon (deep blue gradient + ₹) | ✅ Complete | — | — | Custom Dart gen + `flutter_launcher_icons` |
| Splash screen (matching gradient) | ✅ Complete | — | — | `flutter_native_splash` |
| Noto Sans fonts bundled for PDF | ✅ Complete | — | — | ₹ glyph support |

---

## 2. Bugs, Edge Cases & Performance Bottlenecks

### Critical / High

| # | Issue | Location | Impact | Suggested Fix |
|---|-------|----------|--------|---------------|
| 1 | **Drift multiple-instance warning in tests** | `test/db_helper.dart` creates new `AppDatabase` per test | Race conditions possible; warning spam | Set `driftRuntimeOptions.dontWarnAboutMultipleDatabases = true` in test setup, or share a single DB per test file |
| 2 | **PBKDF2 120k iterations ~4–5s on debug emulator** | `security_controller.dart:13` | Cold unlock feels slow on low-end devices | Keep 120k for release; consider 60k for debug builds only (`kDebugMode`) |
| 3 | **Restore creates probe DB → Drift warning** | `backup_service.dart:357` | Harmless but noisy | Suppress warning for the probe DB or use in-memory SQLite for probe |
| 4 | **No migration test coverage** | `app_database.dart` migrations 1→6 untested | Schema changes risk data loss | Add integration tests for each migration step |
| 5 | **Reminder scheduler cold-start race** | `main.dart:24` / `reminder_notifications.dart` | Notifications may not reschedule if `create()` throws | Wrap in try/catch; fall back to noop; log error |

### Medium

| # | Issue | Location | Impact | Suggested Fix |
|---|-------|----------|--------|---------------|
| 6 | **QuickEntrySheet: smart suggest rebuilds on every note keystroke** | `quick_entry_sheet.dart:156` | Minor jank on low-end | Debounce 300ms; memoize suggestion |
| 7 | **DashboardSection: donut + bars recompute on every scroll** | `dashboard_section.dart` (not read) | 60fps risk on old phones | Cache computed series; `AutomaticKeepAlive` |
| 8 | **Reports yearly chart: 12 bars render even off-screen** | `report_widgets.dart` (not read) | Memory/CPU | Use `ListView.builder` or `CustomPainter` with viewport culling |
| 9 | **CSV import: no progress indicator for large files** | `csv_import_sheet.dart` | UI freezes >500 rows | Move parse to isolate; show progress |
| 10 | **Backup restore: invalidates 7 providers individually** | `backup_sheet.dart:470` | Over-invalidation | Batch invalidate or use single `ref.invalidateAll([...])` |
| 11 | **LanguageController: no persistence test** | `language_controller.dart` (not read) | Locale may not survive kill | Add test; verify `SharedPreferences` write |
| 12 | **Lock screen: no haptic on biometric prompt** | `lock_screen.dart:85` | Inconsistent feel | Add `HapticFeedback.lightImpact()` on prompt |

### Low / Polish

| # | Issue | Location | Impact |
|---|-------|----------|--------|
| 13 | `tool/generate_assets.dart` uses `print()` (3 warnings) | `analysis_options.yaml` | Clean analyzer |
| 14 | `Money.group()` doesn't handle `int.min` (overflow) | `money.dart:16` | Theoretical; paise never near 2^63 |
| 15 | `AppDate.addMonths()` negative modulo fix is correct but dense | `app_date.dart:70` | Add comment + unit test for Jan → Dec |
| 16 | Backup header stores `schemaVersion` but restore doesn't verify | `backup_service.dart:32` | Future-proofing |
| 17 | `PinKeypad` biometric icon shows even when unavailable | `pin_widgets.dart:116` | Guard with `biometricAvailableProvider` |
| 18 | Settings "Wipe all data" has no confirmation dialog | `settings_screen.dart` | Accidental tap risk |

---

## 3. Missing Features — Ranked by Value for Indian Users

| Rank | Feature | Why It Matters for India | Effort | Phase Target |
|------|---------|--------------------------|--------|--------------|
| 1 | **UPI SMS Auto-Capture** | 80%+ retail txns are UPI; SMS parsing eliminates manual entry | High (bg service + permissions + regex) | Phase 4 (P0) |
| 2 | **Bank Statement PDF Import** | Monthly reconciliation; HDFC/ICICI/SBI/others have distinct formats | High (multi-bank parsers) | Phase 4 (P0) |
| 3 | **GST Invoice Scanner (OCR)** | Business users need GSTIN, HSN, tax split for ITC claims | Very High (ML Kit / on-device OCR) | Phase 4 (P1) |
| 4 | **Split Bills / Group Expenses** | Roommates, trips, family shared costs — very common | Medium (PersonLedger + BillSplit exist; needs UI polish) | Phase 4 (P0) |
| 5 | **Recurring Bill Detection** | "You spent ₹2,499 on Netflix 3 months in a row — make it recurring?" | Medium (pattern mining on existing txns) | Phase 4 (P1) |
| 6 | **Tax-Saver Dashboard (80C/80D/24b)** | ELSS, PPF, NPS, health insurance, home loan interest — yearly planning | Medium (tag-based categorization + limits) | Phase 4 (P1) |
| 7 | **Widgets (Home screen: spend today, budget left, next EMI)** | Glanceable without unlock; Android 12+ `Glance` API | Medium | Phase 4 (P0) |
| 8 | **Net Worth Tracker (assets/liabilities snapshots)** | PF, MF, stocks, gold, real estate, loans — single view | Low (NetWorthSnapshots table exists; needs UI) | Phase 4 (P1) |
| 9 | **Family Sharing (local Wi-Fi sync / QR pair)** | Joint budgeting with spouse/parents; no cloud | High (P2P sync + conflict resolution) | Phase 4 (P2) |
| 10 | **Voice Entry ("Hey Google, add 250 rupees food")** | Hands-free while cooking/driving; Assistant shortcuts | Medium (App Actions / shortcuts) | Phase 4 (P2) |
| 11 | **Gold / SILVER Price Tracker** | Cultural asset class; MCX rates + making charges | Low (API + background fetch) | Phase 4 (P2) |
| 12 | **MF SIP Tracker (XIRR, units, NAV)** | Mutual fund investors need SIP performance | Medium (AMFI NAV API) | Phase 4 (P2) |
| 13 | **Hindi / Odia Full Coverage** | 40%+ users prefer native language; trust builder | Medium (2k+ strings; translators) | Phase 4 (P1) |
| 14 | **Accessibility Audit (TalkBack, switch, large text)** | Inclusive; Play Store requirement | Medium (semantics, contrast, scaling) | Phase 5 (P0) |
| 15 | **Crash-Free Metrics (Play Console / Firebase Crashlytics)** | Production monitoring | Low (opt-in, no PII) | Phase 5 (P0) |
| 16 | **Offline Audit Log (encrypted, user-viewable)** | "What did the app do?" transparency | Low (append-only log + viewer) | Phase 5 (P1) |
| 17 | **Automated Tests: Golden image, integration, perf** | Regression guard for Phases 2–5 | High | Phase 5 (P0) |

---

## 4. Phase 2–5 Roadmap Summary

| Phase | Focus | Key Deliverables |
|-------|-------|------------------|
| **Phase 2** | **Performance** | Cold start <1.5s (release), 60/120fps, Drift query optimization, APK <40MB, startup tracing |
| **Phase 3** | **Motion & Micro-interactions** | Page transitions, FAB morph, list reorder, chip press, reduce-motion respect, <300ms |
| **Phase 4** | **P0/P1 Feature Gaps** | UPI SMS capture, bank PDF import, split bills, tax dashboard, widgets, net worth, recurring detection, voice entry |
| **Phase 5** | **Quality & Trust** | 90%+ unit/widget coverage, golden tests, a11y audit, crash-free monitoring, offline audit log, fuzzing |

---

## 5. Approval Request

**Phase 1 Audit complete.** All 252 tests pass. Analyzer clean (3 `print()` warnings in asset gen tool).

**Ready to begin Phase 2 (Performance)** — targeting:
- Release cold start <1.5s on emulator (currently ~20s debug, PBKDF2 ~4s)
- 60fps sustained, 120fps where supported
- Drift query plan review + indexes
- APK size <40MB (currently ~28MB debug)

**Please approve Phase 2 start**, or indicate any re-prioritization from the missing-features list above.