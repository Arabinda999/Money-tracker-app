# Arabinda Money — Deep Audit, Steps 1–5

**Date:** 2026-12-01  
**Commit basis:** `main` (working tree dirty — Gold Tracker uncommitted)  
**Stack:** Flutter 3.x / Dart 3.12, Riverpod 3.5, Drift 2.35, int-paise money, ISO `dateKey`s  
**Analyzer:** 0 errors after repairing the Gold feature; 4 pre-existing info-level lints remain  
**Tests:** `flutter test` — see §1.10 for the verified run (date-dependent failures)

> Scope note: this audit reads the code on disk, including the uncommitted Gold Tracker
> (`lib/features/gold/`, `lib/data/repositories/gold_repository.dart`,
> `lib/domain/models/gold_holding.dart`, schema v7). Where the dirty tree changes a
> conclusion (tests/analyze), it is called out explicitly.

---

## Step 1 — Code audit

### 1.1 README feature verification

| README claim | Verdict | Evidence / gap |
|---|---|---|
| 3-tap quick entry | **Complete** | `lib/features/quick_entry/quick_entry_sheet.dart` (`_QuickEntrySheetState._save`, keypad, chips). Bugs in §1.4. |
| Transactions + undo | **Complete** | `lib/features/transactions/transactions_screen.dart` (`_TxListState`, `_delete`, undo SnackBar). |
| Monthly + envelope budgets | **Complete (scope)** | `lib/features/budgets/budgets_screen.dart`, `budgets_providers.dart`, `lib/domain/models/budget_status.dart`. Rollover headline bug in §1.4. |
| Loans | **Complete** | `lib/features/loans/`, `lib/domain/models/loan_math.dart`, `loan_repository.dart`. |
| Credit-card statements/bills | **Complete** | `lib/features/cards/`, `lib/domain/models/card_math.dart`, `card_repository.dart`. |
| Reminders + notification actions (Mark paid / Snooze / Open) | **Complete** | `lib/features/reminders/reminder_notifications.dart`, action handling in `lib/features/shell/app_shell.dart:203-218`. Exact-alarm fallback caveat in §1.6. |
| Reports: swipe months, heat-map, yearly chart, category/merchant/highlight breakdowns, full-text search, PDF/CSV export | **Complete** | `lib/features/reports/reports_screen.dart`, `report_charts.dart`, `report_search_screen.dart`, `export_service.dart`, `export_sheet.dart`. |
| Multi-account | **Complete** | `Accounts` table + account pickers across entry flows. |
| Demo-data mode | **Complete** | `lib/data/services/demo_data_service.dart`, `isDemo` columns, `wipeAllData`/`clearDemoData`. |
| Salary-day month windows | **Complete (math), stale UI (bug)** | `lib/core/formatting/app_date.dart` (`MonthWindow.fromCustomStart`); invalidation gap in §1.4. |
| Privacy mode | **Complete** | `lib/core/widgets/amount_text.dart`; exports intentionally unmasked. |
| Light/Dark/AMOLED + 6 accents | **Complete** | `lib/core/theme/app_theme.dart` (`accentOptions`, `AppTheme.dark(amoled:)`). |
| PIN + biometric lock, auto-lock, screenshot blocking | **Complete, with weaknesses** | `lib/features/security/security_controller.dart`, `screen_security_controller.dart`, `app_lock_overlay.dart`. §1.6. |
| Encrypted backup/restore `.ambackup` | **Complete** | `lib/features/backup/backup_service.dart` (AES-256-GCM, PBKDF2-HMAC-SHA256 120k, authenticated header). |
| CSV import | **Complete** | `lib/features/import/csv_import_service.dart`, mapping editor + presets. |
| English/Hindi/Odia (beta) | **Stub in practice** | Only 101 keys and 5 `AppStrings.of` call sites vs **269 hardcoded `Text('…')` literals**; Gold/Reports/Budgets/Settings largely English. §1.7. |
| Launcher icon + splash | **Complete** | `pubspec.yaml:81-97`, `assets/icon/`, `assets/splash/`. |
| SMS capture: review queue, background receiver, sender allow-list | **Complete** | `lib/features/sms_capture/` (`sms_reader`, `sms_pending_store`, `sms_sender_allow_list`, `sms_scan_service`), `android/.../SmsReceiver.kt`. Policy risk in §1.6. |
| Net-worth tracking | **Complete, buried** | `lib/features/net_worth/`; only reachable from Settings → Tools (`settings_screen.dart:146`). |
| Split bills | **Complete, buried** | `lib/features/bill_split/`; Settings-only entry (`settings_screen.dart:155`). |
| Recurring-bill detection | **Complete (bug)** | `lib/data/repositories/recurring_detection_service.dart`; dismissal bug in §1.4. |
| Tax-saver dashboard (80C/80D/24b) | **Complete, buried** | `lib/features/tax_saver/`; Settings-only entry (`settings_screen.dart:165`). |
| Home-screen widget | **Complete** | `lib/features/home_widget/home_widget_service.dart`, `MoneyWidgetProvider.kt`. |
| GST invoice scanning (ML Kit OCR + line items) | **Complete** | `lib/features/gst_scanner/`; Settings-only entry (`settings_screen.dart:204`). |
| PDF statement import with password | **Complete** | `lib/features/import/pdf_import_service.dart`, `pdf_text_extractor.dart`. |
| Import presets (HDFC/ICICI/SBI/Axis/Kotak/RBL/Federal + CSV mapping) | **Complete** | `lib/features/import/csv_mapping_presets.dart`, `csv_mapping_editor.dart`. |
| Gold Tracker (uncommitted, schema v7) | **Partial** | Data layer + UI exist, but not localized, no tests, no index, and rate service is a simulated fetch. |
| Voice Entry v2 | **Partial** | Saves, but crash/transfer/category/privacy bugs in §1.4. |

### 1.2 Architecture map

- Feature-first clean architecture: `lib/core` (formatting/theme/widgets), `lib/data` (Drift + repositories + prefs), `lib/domain` (pure models/math), `lib/features/*`.
- Riverpod 3 throughout (`NotifierProvider` for controllers; `StreamProvider` for lists).
- Money is **int paise** (`lib/core/formatting/money.dart`); dates are **ISO `yyyy-MM-dd` keys** with IST-safe helpers (`lib/core/formatting/app_date.dart`).
- 33 tables, schema v7 (`lib/data/db/tables.dart`, `app_database.dart:37-84`).
- 56 test files, predominantly repository/math tests plus widget tests.

**Structural weaknesses**

1. **God-widgets.** `quick_entry_sheet.dart` ≈ 1,100 lines, `gold_screen.dart` ≈ 834 lines, `_TxListState` mixes rendering, filtering, deletion, and undo. Business rules leak into `build()`.
2. **No application/use-case layer.** Widgets call repositories directly (e.g. `voice_entry_sheet.dart:141`, `settings_screen.dart:345+`), so validation and error policy are duplicated and inconsistent.
3. **Two sources of truth for onboarding:** `profiles` row (`bootstrap_provider.dart:6`) vs `onboarded` pref (`settings_store.dart:9`). They can disagree.
4. **No `.select()` anywhere in `lib/`.** Every `ref.watch(provider)` subscribes to the whole object; combined with `IndexedStack`, a single write rebuilds far more UI than needed.
5. **No background isolate for heavy work except backup** (`backup_service.dart` uses `Isolate`); PDF text extraction and GST OCR run on the platform side, but CSV parsing/report aggregation are main-isolate.

### 1.3 Data layer / migrations / money

**Correct**
- Int-paise math with explicit Indian grouping (`money.dart`).
- IST-safe date keys and month windows (`app_date.dart`), including month-end clamping.
- `wipeAllData()` is exhaustive and ordered children-first (`app_database.dart:88-115`), including `goldHoldings`.
- Migration chain 1→7 is additive and idempotent; `beforeOpen` enables FK enforcement (`app_database.dart:81-83`).

**Risks**
- **No migration tests.** There is no test that opens a v1…v6 schema and upgrades to v7. A missed `addColumn` would only surface on a real device.
- **Only 4 indexes.** `Transactions` has `idx_tx_date`, `idx_tx_account`, `idx_tx_category`; `CardStatements` has a unique cycle index. There is **no index on `reminders.due_date`**, `transactions.occurred_at`, `gold_holdings.is_sold`, or `net_worth_snapshots.date_key`. Report/reminder scans will table-scan as data grows.
- **Unique index creation in migration only** (`idx_cardstmt_cycle` at `app_database.dart:63-65`). Fresh installs get it from `@TableIndex`? Verify parity: the annotation at `tables.dart:187` should generate it on `createAll`, but a schema-diff test is absent.
- **Plaintext DB at rest** — `openConnection()` is `driftDatabase(name: 'arabinda_money', …)` with no SQLCipher (`app_database.dart:118-119`). "Private" is true for network, false for device forensic access/rooted devices.
- **Gold valuation mixes `double` grams with int paise** (`gold_holding.dart:43,129-131`). `(purchasePricePerGramMinor * grams).round()` is acceptable, but repeated rounding per item means portfolio totals can differ by a few paise from a single-pass calculation. Use `gramsMilli` integer math for determinism.
- **Gold demo rows reference `accountId: 1/2`** (`gold_repository.dart:114,127`) without checking those accounts exist; on a non-demo DB this violates the FK (`PRAGMA foreign_keys = ON`) and `insertDemoData()` throws.
- **Gold rate is fabricated**: `_fetchFromApi()` returns `650000 + (epoch % 50000)` (`gold_rate_service.dart:49-56`). The UI labels it "24K rate" and computes P&L from it. This is demo-only data presented as market truth.

### 1.4 Confirmed bugs and race conditions (ranked)

1. **P0 — Voice entry crashes on unparseable speech.** `onEdit: () => _openQuickEntry(context, state.parsed!)` (`voice_entry_sheet.dart:129`) is wired to a button rendered whenever `recognizedText.isNotEmpty` even when `parsed == null` (`:783-795`). Saying "hello" then tapping "Open in Quick Entry" throws `Null check operator used on a null value`.
2. **P0 — Voice transfers move money backwards.** `toId = accountId` (defaulted to `allAccounts.first`), then `fromId = allAccounts.where((a) => a.id != toId).first.id` (`voice_entry_sheet.dart:174-183`). "Transfer 2000" books money **from account #2 to account #1**.
3. **P0 — Recurring-pattern dismissals never match.** Keys are `"merchant|categoryId|amountMinor|frequency|interval"` (`settings_store.dart:57`) but persisted as a `|`-joined string and read back with `json.split('|')` (`:58-73`). Every key fragments into 5 pieces, so `dismissedKeys.contains(key)` is always false. Dismissing a pattern does nothing.
4. **P1 — Quick entry can silently double-save or fail silently.** `if (_amountMinor > 0) _save();` is not awaited (`quick_entry_sheet.dart:344`), `_save` has no `try/catch` (`:230-293`), and two taps in one frame can insert twice before `Navigator.pop`.
5. **P1 — Voice category/account resolution never awaits providers.** `ref.read(accountsProvider).value ?? const []` (`voice_entry_sheet.dart:161,169`) is `null` on a cold flow, so users see "Add an account first" while accounts exist; category falls back to the first expense category silently (`:201-208`).
6. **P1 — "Last used account" default is frozen to the first account.** The defaulting block runs in `build()` and reads an `autoDispose` `FutureProvider` before it resolves, then sets `_defaultedAccount = true` (`quick_entry_sheet.dart:375-383`), so history is ignored forever after the first sheet.
7. **P1 — Budget headline disagrees with envelope rows when rollover is on.** `headlineBudgetMinor: overall?.amountMinor ?? envelopeSum` (`budgets_providers.dart:132`) ignores `BudgetStatus.effectiveMinor` (which includes `rolloverMinor`, `budget_status.dart:99`). The ring can say 130% while `overCount == 0`.
8. **P1 — Editing a budget truncates paise.** `(widget.editing!.amountMinor ~/ 100).toString()` (`budgets_screen.dart:674`) turns ₹1,234.50 into "1234"; Save rewrites ₹1,234. The "nearest ₹100" suggestion uses `ceil` (`:727`), always rounding up.
9. **P1 — Transaction list lies about completeness.** `txListProvider` calls `watchFiltered` with no limit, so the repository default `limit = 600` (`transaction_repository.dart:123`) silently truncates. The header says `'${rows.length} entries'` and shows "Nothing here yet" when the current month is empty even if years of history exist (`transactions_screen.dart:73-99`).
10. **P1 — Income-day change leaves Budgets/Dashboard stale.** `settings_screen.dart:568` invalidates only `homeSummaryProvider`; `budgets_providers.dart:137-138` and `dashboard_providers.dart:182-183` listen only to transactions/budgets, not `prefs`. Changing "Month starts on 25" updates Home but not the other tabs until a write occurs.
11. **P2 — Swipe-to-duplicate leaves an invisible ghost row.** `_delete` adds the id to `_hidden` (`transactions_screen.dart:355`), `_duplicate` does not (`:373`); the `Dismissible` has collapsed to zero height and keeps its `tx_<id>` key, so the original row stays in the tree invisible.
12. **P2 — Charts repaint on every rebuild.** `shouldRepaint(...) => true` in both `_DonutPainter` and `_BarsPainter` (`dashboard_section.dart:445,551`), allocating `TextPainter`s per paint (`:536-548`).
13. **P2 — Settings async handlers use `ref` after dispose.** `_toggleDemo`, `_confirmWipe`, `_pinWidget` await with no `mounted` guard before `ref.invalidate` (`settings_screen.dart:345-413`). Pop Settings during a wipe and the invalidation throws. `_ProfileCard` leaks two `TextEditingController`s per edit (`:503-570`).
14. **P2 — Onboarding `try/finally` has no `catch`.** `_finish` (`onboarding_screen.dart:57-81`) can leave `profiles` created but categories unseeded; `bootstrapProvider` then reports onboarded and the category chips render "Loading categories…" forever.
15. **P2 — Currency picker is decorative.** Onboarding stores `profile.currency`, but every write path hardcodes `'INR'` (`quick_entry_sheet.dart:85`, `voice_entry_sheet.dart:194,225`) and formatting uses `Money.inr`. Picking USD records INR rows.
16. **P2 — Reports pager is calendar-year-capped and double-animates.** `_lastPage` is `monthsBetween(_firstMonth, DateTime(now.year, 12, 1))` (`reports_screen.dart:33`), so in December the "Next" arrow is disabled and January of the next year is unreachable (the year view is calendar-year-bound, not trailing-12-months). Separately, `_goToMonth` animates and the `ref.listen` in `build` also animates while `_pager.page` is fractional (`:72-94,116-126`), so programmatic jumps can restart mid-flight.

### 1.5 Race conditions and lifecycle

- **Unawaited writes**: quick entry save, transaction duplicate/delete, voice save — all fire-and-forget with no error surface.
- **Provider `.value` reads in event handlers** assume data is already loaded (voice entry, gold account picker). Use `await ref.read(provider.future)`.
- **`ref` after `await` without `mounted`** in Settings/Profile/Onboarding (see 1.4 #13/#14).
- **`IndexedStack` keeps 6 tabs mounted** (`app_shell.dart:256`): Home (4 queries), Dashboard (6), Budgets (6), Transactions, 2–3 report pages, Gold all subscribe simultaneously; each `tableUpdates` emission reruns them sequentially with no debounce. A bulk import multiplies this by every inserted row.
- **Reminder reconciliation** cancels/reschedules alarms from a `ref.listen` on every reminder change (`app_shell.dart:231-247`); with rapid edits this causes cancel/schedule storms and occasional inexact fallbacks.
- **Gold streams** `watchAll`/`watchActive`/`watchSold` each map rows independently; the screen subscribes to active + sold + summary, so one write triggers three queries + portfolio recompute.

### 1.6 Security review

**Strengths**
- PIN is PBKDF2-HMAC-SHA256, 120k iterations in release, 16-byte random salt, 256-bit output (`security_controller.dart:13-48`). Comparison is constant-time (`:52-59`).
- Secrets live in `flutter_secure_storage` (Android Keystore-backed) (`security_store.dart:13-27`).
- 5-attempt lockout, 30 s (`security_controller.dart:17-18,216-225`).
- Biometric unlock uses `BiometricPrompt` via `FlutterFragmentActivity` (`MainActivity.kt:15`).
- Screenshot blocking is a real FLAG_SECURE implementation (`screen_security_controller.dart`).
- Backups: AES-256-GCM + PBKDF2 120k, 12-byte nonce, 16-byte salt, authenticated header HMAC checked before parsing payload (`backup_service.dart:17-19,30-135`). Minimum passphrase 8.
- `android:allowBackup="false"` and `fullBackupContent="false"` (`AndroidManifest.xml:33-34`), so ADB/cloud backup cannot exfiltrate the DB.

**Weaknesses**
1. **Database is not encrypted at rest.** A rooted device, ADB backup bypass, or forensic image exposes every transaction, account, SMS draft, and note. The README says "private"; the code says "private on the wire, plaintext on disk". This is the single biggest security gap.
2. **Lockout state is memory-only.** `SecurityState.build()` starts with `failedAttempts: 0` and no `lockoutUntil` (`security_controller.dart:117-126`). Force-stop the app after 4 wrong PINs and the counter resets — unlimited 4-digit guesses at 120k PBKDF2 each. If the Keystore-protected hash is ever extracted, the 10,000-value PIN space is brute-forceable.
3. **4-digit PIN only** (`kPinLength = 4`, `:16`). No alphanumeric passcode option.
4. **`persistAcrossBackgrounding: true`** (`security_store.dart:54`) keeps biometric auth valid across background/foreground; combined with the 30 s auto-lock grace (`kAutoLockGrace`), the window is wider than it looks.
5. **SMS permissions are Play-restricted.** `READ_SMS` + `RECEIVE_SMS` (`AndroidManifest.xml:14,20`) require a Permissions Declaration Form and Google approval; most finance apps are rejected unless SMS is core functionality. The receiver is exported with `BROADCAST_SMS` protection (`:100-107`), which is correct, but policy risk is product-level.
6. **`INTERNET` permission + `onDevice: false`** (`voice_entry_service.dart:174`) means speech audio may go to Google/Apple servers, contradicting the "fully offline" class doc (`:50-55`).
7. **Release builds silently fall back to debug signing keys** (`android/app/build.gradle.kts:48-54`). A CI run without the four env vars produces an installable APK signed with the public Android debug key — unacceptable for distribution.
8. **R8/minify disabled** (`build.gradle.kts:61-62`) and `proguard-rules.pro` is missing. Code is easier to reverse; APK is larger.
9. **No certificate pinning / no network at all** is fine for privacy, but the gold-rate "API" placeholder and voice cloud fallback are the only network surfaces.
10. **Backup passphrase policy is length-only** (`kBackupMinPassphrase = 8`); no strength meter, no confirmation-typo guard beyond UI.

**Security score: 6.5/10** — strong crypto hygiene around PIN/backup, undermined by plaintext DB, resettable lockout, and debug-key release risk.

### 1.7 Localization completeness

- String tables: **English 101 keys, Hindi 100, Odia 100** (`lib/core/i18n/app_strings.dart`). `appName` exists only in English.
- `AppStrings.of(context)` is used in **5 places** (`app_shell`, `quick_entry_sheet`, `recurring_detection_screen` ×3).
- **269 hardcoded `Text('…')` literals** across `lib/`. Settings, Reports, Budgets, Loans, Cards, Gold, Net Worth, Tax Saver, Bill Split, GST, Import, SMS Capture are essentially English-only.
- No pluralization (`Intl.plural`), no localized dates/numbers (hardcoded `₹`, `Money.inr`), no RTL concerns (hi/or are LTR), no font fallback for Odia beyond the platform font.
- The language selector therefore promises more than it delivers; a Hindi/Odia user gets a translated shell and an English app.

**Localization score: 3/10.**

### 1.8 Accessibility

- **Zero `Semantics(` widgets in `lib/`.** Only implicit Material semantics from standard buttons/tiles.
- Swipe-to-delete/duplicate is the only path (`transactions_screen.dart:417-460`) with no `customSemanticsActions`; TalkBack users cannot delete a transaction.
- Filter chips and quick-entry pills are bare `GestureDetector`s without `button`/`selected` semantics (`:121-147,203-235`; `quick_entry_sheet.dart:821,890`).
- Accent swatches are 38×38 (below 48 dp) with no labels (`settings_screen.dart:84-98`, `onboarding_screen.dart:369-383`).
- Dashboard donut/bars are raw `CustomPaint` with no semantic summary (`dashboard_section.dart:342-371,585-598`).
- Motion respects `MediaQuery.disableAnimations` in `AppMotion.maybe` and the FAB (`app_shell.dart:257-261`), but many `Animated*`/`PageRoute` usages bypass it.
- No tests at 200% text scale; fixed-height rows and `Row` layouts are likely to overflow. No contrast audit; `AppColors.success = #2E9E6B` on light surfaces is borderline for small text.

**Accessibility score: 3.5/10.**

### 1.9 Performance / rebuild hotspots

- `IndexedStack` with 6 live tabs (`app_shell.dart:256`) → ~20 queries per write, no debounce/coalescing.
- No `.select()` in `lib/` (0 occurrences) → whole-object watches everywhere; `dashboard_section.dart:561` and `home_screen.dart:117` watch the entire `themeControllerProvider`.
- `shouldRepaint => true` on both chart painters (`dashboard_section.dart:445,551`).
- `ref.watch(txQueryProvider)` in the screen `build` (`transactions_screen.dart:40-41`) → every keystroke rebuilds AppBar, filter bar, and the full grouped list; filtering is O(n) over up to 600 rows per character.
- `ListView` + `for`-loop children instead of `.builder` in several screens (Gold holdings, budgets envelopes) → all rows built eagerly.
- Cold start does `SharedPreferences.getInstance()` **and** notification initialization **before** `runApp` (`main.dart:15-30`), so first frame waits on platform channels.
- PDF/GST are platform-side; CSV import parses on the UI isolate; report aggregation runs per page (`reports_screen`).
- No image assets beyond icon/splash, so APK size is dominated by Flutter + ML Kit + PDFium.

### 1.10 Test quality (verified today)

- **56 test files** covering money, dates, loan/card math, budget status, repositories, exports, SMS parsing, backup, security, and key screens. Verified run: **482 total, 478 pass, 4 fail**.
- Strength: pure math and repository tests are fast and deterministic in principle.
- Weakness: **4 tests fail on 2026-12-01** (verified):

| Test | Root cause | Fails on |
|---|---|---|
| `test/dashboard_section_test.dart` | seeds ₹34 at `now - 1 day` (`:59`) and expects it in "Spent this month"; on the 1st, that date is in the previous month | **day 1 of any month** |
| `test/reports_screen_test.dart` | the pager's last page is hard-capped at December of the current year (`reports_screen.dart:33`), so in December the "Next" arrow is disabled; the test taps it expecting January (`:162-166`) | **every day in December** |
| `test/recurring_detection_service_test.dart` | seeds the current occurrence at `DateTime(now.year, now.month, 15)` (`:74`); before the 15th it is in the future and excluded by the lookback window, leaving 3 of 4 expected occurrences | **days 1–14 of any month** |
| `test/recurring_detection_screen_test.dart` | same day-15 seed (`:37`) | **days 1–14 of any month** |

  The service should also reject future-dated transactions, which would make the test fail loudly instead of silently dropping rows.
- No migration tests, no golden tests, no accessibility tests, no integration tests, no performance regression tests in CI.
- README's "472 tests green" is not reproducible today; `docs/IMPLEMENTATION_PLAN.md`'s "482 tests + clean analyze" predates the Gold breakage.

**Test quality score: 6/10.**

### 1.11 Scores

| Dimension | Score /10 | Why |
|---|---|---|
| Architecture | **7.5** | Clear feature-first layering, pure math modules, repository pattern. Loses points for god-widgets, no use-case layer, duplicate onboarding truth, zero `.select`. |
| Performance | **6.0** | Claimed cold start 0.7–1.6 s and 27 MB APK are good, but 6 live tabs × queries per write, always-repainting charts, no query coalescing, O(n) per keystroke search. |
| UI polish | **7.5** | Coherent M3, six accents, AMOLED, good spacing/radius. Loses points for 269 hardcoded strings, emoji-as-icons in Gold, inconsistent empty/loading states, buried features. |
| Security | **6.5** | Excellent PIN/backup crypto and FLAG_SECURE; plaintext DB, resettable lockout, 4-digit PIN, debug-key release fallback, restricted SMS permissions. |
| Test quality | **6.0** | Broad coverage; four calendar-fragile tests, no migration/a11y/perf tests. |
| Accessibility | **3.5** | Zero explicit Semantics, gesture-only destructive actions, sub-48 dp targets, silent charts, no large-text tests. |
| Localization | **3.0** | 101 keys, 5 call sites, 269 hardcoded strings; hi/or are shell-deep only. |
| **Overall** | **5.9** | A genuinely capable offline app with strong data discipline and crypto, held back by a plaintext database, shallow localization/a11y, and rebuild amplification. |

---

## Step 2 — Gap analysis vs competitors

Benchmarks: **Walnut** (SMS-first, split, reminders), **Money Manager** (double-entry, budgets, backups), **Wallet by BudgetBakers** (bank sync, multi-currency, budget analytics), **Splitwise** (shared expenses), **Fi/Jupiter** (bank-linked analytics, auto-categorization). "Impact" = user value × risk reduction; effort in engineer-days.

### P0 — ship blockers / trust breakers

| # | Feature / fix | Why it matters | Impact | Effort | Risk | Benchmark |
|---|---|---|---|---|---|---|
| 1 | **Stop debug-key release signing** — fail the build if `RELEASE_*` is unset | Shipping with the public debug key blocks Play upload and enables impersonation | Critical | 0.5 d | **Low** — CI must hold secrets; local builds fail loudly (intended) | All competitors |
| 2 | **Encrypt DB at rest (SQLCipher)** + one-time migration | "Private" must survive device forensics/root | Critical | 2–3 d | **High** — losing the Keystore key bricks the DB; backup/restore and migrations must be re-tested | Walnut/Money Manager offer local-only; Wallet/Fi rely on servers |
| 3 | **Fix calendar-fragile tests + reject future-dated txs** | CI must be green every day; future rows corrupt forecasts | High | 0.5 d | **Low** — behavior change only for impossible future rows | Table stakes |
| 4 | **Recurring dismissal bug** (`|` delimiter) | Dismiss button is currently a no-op | High | 0.25 d | **Low** — old bad keys can be discarded | Walnut reminders |
| 5 | **Voice entry: null crash, transfer direction, awaited providers, `onDevice: true`** | Voice is a headline feature; current path can crash or move money backwards | High | 1 d | **Medium** — parser/account-selection behavior changes; needs new tests | Fi/Jupiter voice/NL entry |
| 6 | **Localization: finish hi/or or hide the selector** | A half-translated app erodes trust more than English-only | High | 3–5 d | **Medium** — translation quality and text expansion/overflow | Walnut (en/hi), Money Manager (many) |
| 7 | **SMS policy decision**: declare core use or move to optional Notification Listener/SMS Retriever | `READ_SMS`/`RECEIVE_SMS` can get the app rejected | High | 1 d + review | **High** — removing SMS breaks a headline feature; Play review is uncertain | Walnut built on SMS; new apps rarely approved |
| 8 | **Gold: real rate source or explicit "manual rate"**, indexes, tests, localization | Current P&L is computed from a fabricated rate | High | 2 d | **High** — external API licensing/availability; must label stale/manual rates | Wallet gold tracking, local jeweller apps |
| 9 | **Transaction list pagination + honest counts** | Silent 600-row cap makes the ledger look incomplete | Medium | 0.5 d | **Low** — cursor/offset must stay stable under concurrent inserts | Money Manager |
| 10 | **Budget headline uses `effectiveMinor` (rollover)** | Ring and rows contradict each other | Medium | 0.5 d | **Low–Medium** — users see different totals after upgrade | Wallet/YNAB-style rollover |

### P1 — high-value polish and correctness

| # | Feature / fix | Why it matters | Impact | Effort | Risk | Benchmark |
|---|---|---|---|---|---|---|
| 11 | **Query coalescing + `.select()` + lazy tabs** | Cuts ~20 queries/write to 2–4; restores 120 fps | High | 2 d | **Medium** — missed invalidation leaves stale widgets; cover with widget tests | All |
| 12 | **Accessibility pass**: Semantics, 48 dp, chart summaries, swipe alternatives | TalkBack users cannot delete entries today | High | 3 d | **Low** — additive; verify no duplicate announcements | Wallet/Fi |
| 13 | **Quick-add defaults from history** (fix frozen first-account bug) | 3-tap promise depends on sensible defaults | Medium | 0.5 d | **Low** — fallback to first account when history is empty | Walnut |
| 14 | **Swipe actions: confirm + undo + no ghost rows** | Destructive gesture without confirmation | Medium | 0.5 d | **Low** — keep swipe for power users, add menu | Money Manager |
| 15 | **Income-day change invalidates Budgets/Dashboard/Reports** | Window silently wrong after a settings change | Medium | 0.5 d | **Low** — one extra invalidation | All |
| 16 | **Surface Net Worth / Split / Tax Saver / Recurring / GST** on Home or a "Tools" tab | Five strong features are hidden in Settings | High | 1 d | **Low** — navigation only | Fi/Jupiter hubs |
| 17 | **Currency: implement or remove the picker** | Recording USD rows as INR is data corruption | Medium | 0.5 d (remove) / 3 d (implement) | **Medium** — never rewrite historical rows; display-only conversion is safer | Wallet multi-currency |
| 18 | **Migration tests v1→v7** | Protects existing users from upgrade data loss | High | 1 d | **Low** — test infrastructure only | Engineering hygiene |
| 19 | **Exact-alarm permission UX** (`ACTION_REQUEST_SCHEDULE_EXACT_ALARM`) | Android 14 silently downgrades reminders to inexact | Medium | 0.5 d | **Low** — inexact fallback already exists | All reminder apps |
| 20 | **Backup: strength meter, confirm passphrase, schema-downgrade guard** | Users can lock themselves out or restore incompatible data | Medium | 1 d | **Medium** — any format change needs a version bump | Money Manager |

### P2 — differentiators (evaluated)

| # | Idea | Why it matters | Impact | Effort | Risk | Benchmark |
|---|---|---|---|---|---|---|
| 21 | **On-device merchant/category model** trained from corrections | Auto-categorization improves with use, no cloud | High | 3–5 d | **High** — accuracy/UX; always keep a manual override | Fi/Jupiter |
| 22 | **Natural-language query** ("how much on food last month") over local DB | Makes reports conversational | High | 3 d | **Medium** — misinterpretation; show the parsed query for correction | Fi insights |
| 23 | **Subscription auditor** (detect price hikes, unused recurring) | High perceived value, uses existing detection | Medium | 2 d | **Medium** — false positives from irregular merchants | Walnut/Rocket Money |
| 24 | **UPI-aware entry** (parse `upi://pay` share intents, VPA history) | India-specific shortcut | Medium | 2 d | **Low–Medium** — intent/validation edge cases | Walnut |
| 25 | **Gold price alerts + live IBJA/MCX feed** | Completes Gold Tracker | Medium | 2 d | **Medium** — data licensing and offline staleness | Wallet |
| 26 | **Tax pack export** (80C/80D/24b PDF + CSV for CA) | Freelancer/salaried differentiator | Medium | 2 d | **Low** — reporting only | ClearTax |
| 27 | **Shared household ledger** (local multi-profile or encrypted sync) | Splitwise-style but private | High | 5–8 d | **High** — key management, conflict resolution, privacy claims | Splitwise |
| 28 | **Home-screen widgets v2** (quick add, budget ring, gold rate) | Retention surface | Medium | 2 d | **Low** — Android-only, keep privacy masking | Wallet |
| 29 | **Receipt attachment OCR → line items** | Better GST/expense records | Medium | 3 d | **Medium** — OCR accuracy; store originals | Money Manager |
| 30 | **"Safe to spend" daily number** (income − bills − goals) | Answers the real question | High | 2 d | **Medium** — define committed bills conservatively to avoid false comfort | Fi/Jupiter |

---

## Step 3 — UI/UX redesign

### 3.1 Design system

**Colour tokens** (extend `AppTheme`, keep seed-based M3):

| Token | Light | Dark | Use |
|---|---|---|---|
| `surface` | `#FAFAFC` | `#0B0B10` | App background |
| `surfaceContainerLow` | `#F3F3F8` | `#121218` | Cards |
| `primary` | seed | seed | Actions, FAB |
| `success` | `#1F8A5B` | `#3DDC97` | Income/positive P&L (AA on both) |
| `danger` | `#C62B32` | `#FF6B70` | Expense/negative (AA) |
| `warning` | `#9A6400` | `#F5C451` | Due soon |
| `gold` | `#B8860B` | `#E8C15A` | Gold accent only |
| `chart1…6` | categorical palette derived from seed + fixed hues | same | Charts |

Rules: never use raw `Colors.red/green/amber` (Gold screen does); always go through `AppColors`/`scheme`. Add a contrast test for `success`/`danger` on `surface` and `surfaceContainerLow`.

**Type scale** (Inter/Noto Sans; tabular figures for money):

| Role | Size/line | Weight |
|---|---|---|
| Display (portfolio) | 32/38 | 800, `-0.6` tracking |
| Title L | 20/26 | 700 |
| Title M | 16/22 | 700 |
| Body | 14/20 | 400 |
| Label | 12/16 | 600 |
| Caption | 11/14 | 500 |

Money: `FontFeature.tabularFigures()` everywhere `AmountText` renders, so columns align.

**Spacing / radius / elevation**

- 4-pt grid: 4, 8, 12, 16, 20, 24, 32.
- Radius: 12 (chips/inputs), 16 (cards), 20 (hero cards), 28 (sheets).
- Elevation: 0 for cards (border/tint), 1 for sticky headers, 3 for FAB/sheets. No shadows on dark; use `surfaceContainer` steps.

**Icons**

- Replace emoji-as-icon in Gold (`🥇/🥈/🪙`) and category chips with **Material Symbols Rounded** (`savings`, `diamond`, `payments`). Emoji render differently per OEM and are not themeable.
- One icon per concept: `add`, `edit`, `delete_outline`, `sell_outlined`, `calendar_today`, `account_balance_wallet`.

**Charts**

- One chart library (custom painters are fine) with shared tokens: 2 px lines, 12% area fill, 4 px rounded bars, no gridlines except a baseline, labels at 11 px tabular.
- Always pair color with a label/pattern (donut legend, bar value) — never color-only encoding.

### 3.2 Screen-by-screen

**Home**
- Hierarchy: greeting + month switcher → **"Safe to spend" hero** (income − committed bills − goal contributions) → spent/income/saved row → budget ring → top 3 categories → recent 5 → insight card.
- Replace the six-tab `IndexedStack` dump with a scrollable feed; add a "Tools" row for Net Worth, Split, Tax, GST, Recurring.
- Move `privacyMode` watch to `.select`; make the donut/bars semantic (`Semantics(label: 'Food ₹1,250, 42% of spend')`).

**Quick Add**
- Keep the 3-tap promise: amount keypad → category chips (recents first, searchable) → Save. Account/date/note in a collapsible "More" row.
- Fix default account from `lastUsedAccountId` *after* it resolves (show a skeleton chip until then).
- Add a visible "Voice" mic and a "Scan SMS/Receipt" action; disable Save until amount > 0.
- Guard double-submit (`_saving` flag) and wrap insert in `try/catch` with a retry SnackBar.
- 48 dp minimum for every key; add `Semantics(button: true, label: 'Backspace')`.

**Transactions**
- Sticky search + filter bar; show `"Showing 600 of 3,142 — load more"`.
- Replace swipe-only actions with a trailing overflow menu and long-press; add `customSemanticsActions` to the `Dismissible`.
- Group headers sticky by date; running daily total on the right.
- Duplicate/delete confirm via `confirmDismiss` or undo SnackBar; never leave ghost rows.
- Empty state differentiates "no entries this month" vs "no entries at all" with a period switcher CTA.

**Budgets**
- Hero: total budget, spent, left/over using `effectiveMinor` (rollover included), with a segmented ring.
- Envelope rows: name, spent/limit, remaining, rollover badge; tap to edit in a sheet that preserves paise (`amountMinor / 100` with 2 decimals).
- "Suggest ₹X" uses round-half-up to the nearest ₹100, not `ceil`.
- Add a "carryover from last month" explainer; show unbudgeted spend separately so the ring cannot exceed 100% while `overCount == 0`.

**Loans & Cards**
- Split into two tabs under one destination; loan card shows outstanding, next EMI, progress bar, rate type.
- Amortization preview in a bottom sheet with a month-by-month table (virtualized).
- Card shows statement cycle, due date, minimum due, utilization bar; "Mark paid" with undo.
- Empty states explain the difference between a loan and a card.

**Reports**
- One month pager with a single source of truth (`reportsMonthProvider`); remove the double-animate listener or make `_goToMonth` update state only.
- Heat-map with a legend and tap-to-day detail; yearly view toggles from the same header.
- Category/merchant/highlight as segmented tabs, not stacked cards.
- Export sheet: PDF/CSV, date range, include/exclude transfers, password note.

**Settings**
- Group: Profile, Appearance, Privacy & Security, Data (Backup/Import/Export/Wipe), Notifications, Tools, About.
- Language: hide Hindi/Odia until coverage > 90%, or label "Beta — partial".
- Add "Database encryption" status and "Signed by" build info (release channel).
- Every destructive action: typed confirmation or hold-to-confirm, `mounted` guards, progress + error states.

### 3.3 Motion spec

| Interaction | Duration | Curve | Reduce-motion |
|---|---|---|---|
| FAB press | 120 ms | `easeOut` | 0 ms |
| Sheet open/close | 240 ms | `easeInOutCubic` | 0 ms |
| Page push | 240 ms | `ZoomPageTransitionsBuilder` | 0 ms |
| List item insert/remove | 180 ms | `easeOutCubic` | 0 ms |
| Chart draw | 300 ms max | `easeOutCubic` | instant final frame |
| SnackBar | 200 ms in / 150 ms out | `easeOut` | 0 ms |
| Success check | 400 ms | `easeOutBack` | static check |

Rules: nothing exceeds **300 ms**; all durations go through `AppMotion.maybe(context, …)`; no looping animations except an explicit refresh spinner; honor `MediaQuery.disableAnimations` and `TickerMode` for offscreen tabs.

### 3.4 Accessibility acceptance criteria

- Every interactive element ≥ 48×48 dp and has a label (icon-only buttons get `tooltip` + `Semantics`).
- Destructive gestures have a menu/semantic action equivalent.
- Charts expose a text summary; donut legend is readable.
- Test at 200% text scale: no overflow, buttons wrap, sheets scroll.
- Contrast ≥ 4.5:1 for body, ≥ 3:1 for large text/icons.
- Focus order logical; dialogs trap focus; SnackBars announced (`Semantics(liveRegion: true)`).
- Reduce-motion and TalkBack manual test script in `docs/`.

---

## Step 4 — Speed plan (measurable)

### 4.1 Targets

| Metric | Current | Target | How to measure |
|---|---|---|---|
| Cold start (release, mid-range) | 0.7–1.6 s (emulator) | **< 1.2 s p90** | `adb shell am start -S -W` ×20, discard outliers |
| Warm start | n/a | **< 400 ms** | same |
| Jank (120 Hz) | unverified | **< 1% missed frames** | `flutter run --profile` + DevTools timeline |
| Queries per write | ~20 | **≤ 4** | Drift `logStatements` count during one save |
| Transactions list build | O(600) per keystroke | **< 4 ms** | DevTools frame chart |
| Report month switch | unverified | **< 100 ms** | timeline |
| APK (arm64) | 27.2 MB | **< 25 MB** | `flutter build apk --split-per-abi` |
| DB size per 10k txs | unverified | **< 8 MB** | file size |

### 4.2 Work items, in order

1. **Kill startup work before `runApp`.** Move `SharedPreferences` and notification init behind the first frame (splash already exists). Start DB open lazily (it already is). Target −150–300 ms.
2. **Coalesce DB streams.** Add a 50–100 ms debounce in repositories or a `_coalesce` helper around `watchFiltered`/summary streams; or use Drift's `tableUpdates` with a single aggregate query per tab. Target 20 → 4 queries/write.
3. **Lazy tabs.** Replace `IndexedStack` with a `PageView`/lazy cache that builds a tab on first visit and keeps at most 3 alive; wrap offscreen tabs in `TickerMode(enabled: false)`. Target −40% idle work.
4. **Add `.select()`** at every `themeControllerProvider`/`txQueryProvider` watch (0 today). Target: no whole-object watches outside `app.dart`.
5. **Indexes**: `reminders(due_date)`, `transactions(occurred_at)`, `gold_holdings(is_sold, created_at)`, `net_worth_snapshots(date_key)`; verify with `EXPLAIN QUERY PLAN`. Target: no `SCAN TABLE` on hot paths.
6. **Search**: debounce 200 ms, filter in SQL (`LIKE` on note/merchant) instead of Dart over 600 rows, or precompute a lowercase search column.
7. **Painters**: implement real `shouldRepaint` (compare data + theme) and cache `TextPainter`s. Target: zero repaints on privacy toggle when data unchanged.
8. **Lists**: convert `for`-loops to `ListView.builder`/`SliverList` in Gold, Budgets, Reports.
9. **CSV/report work off the UI isolate**: use `Isolate.run` for parsing/large aggregations (backup already does).
10. **APK**: enable `isMinifyEnabled`/`isShrinkResources` with a real `proguard-rules.pro` (keep Drift/ML Kit/notifications), and `--split-per-abi`. Target −2–4 MB.
11. **Const-ify** hot widgets and hoist `TextStyle`s; run `dart fix --apply` for `prefer_const_constructors`.
12. **Regression guard**: add a `test/performance/` smoke test that times 1k-row aggregation and fails above a budget.

---

## Step 5 — Roadmap

### Sprint 1 — Quick wins & bug fixes (week 1, ~4 days)
1. Release signing fails closed; add a CI check.
2. Fix the 4 calendar-fragile tests; service ignores future-dated txs.
3. Recurring dismissal storage (JSON encode/decode).
4. Voice entry P0s: null guard, transfer direction, awaited providers, `onDevice: true`.
5. Transaction list pagination + honest counts.
6. Budget paise preservation + rollover headline.
7. `mounted`/`try-catch` in Settings/Profile/Onboarding.
8. Surface Tools on Home.

**Exit:** `flutter analyze` 0 errors, `flutter test` green on any calendar day, release APK signed.

### Sprint 2 — Top P0 trust work (weeks 2–3, ~8 days)
1. SQLCipher migration (schema v8), key in Keystore, one-time re-encrypt, backup compatibility. ❌ not effective — `sqlcipher_flutter_libs` was already EOL (no cipher in the bundled `libsqlite3.so`), so the DB stayed plaintext and the `PRAGMA key` calls were no-ops. v1.0.2 removed the no-op calls (they froze startup on upgraded installs) and documented the plaintext-at-rest status; encrypted `.ambackup` exports remain supported. A real cipher needs a supported library + one-time migration.
2. Persist lockout/attempt counters (or exponential backoff in secure storage). ✅ done
3. Localization decision: finish hi/or to ≥90% of user-visible strings, or hide the selector. ✅ done (English-only until coverage clears 90%; `kEnablePartialLocalization`)
4. SMS policy: Play declaration or optional path. ✅ done (`docs/PLAY_STORE_SMS_POLICY.md`)
5. Gold: real rate source or "manual rate" labeling; indexes; tests; localization. ✅ done (manual rate + v9 index + tests)
6. Migration tests v1→v8; backup downgrade guard + strength meter. ◐ partial (v8→v9 migration test, newer-schema guard test, passphrase strength meter; full v1 chain still needs drift schema snapshots)
7. Exact-alarm permission UX. ✅ done (banner + Android 14 Settings fallback)

**Exit:** DB unreadable without Keystore; security review sign-off; localization honest.

### Sprint 3 — UI, motion, accessibility (weeks 4–5, ~8 days)
1. Design tokens + icon replacement + chart tokens. ✅ done (AppPalette/AppChart/AppType + WCAG tests)
2. Home "Safe to spend" hero + Tools row. ✅ done (hero + mini stats + tools, phone-width overflow guard, 4 tests)
3. Transactions sticky search, menus/semantics, pagination UI. ✅ done (SQL search, cumulative paging + honest count, row menu, 6 tests)
4. Budgets ring/rollover redesign. ✅ done (segmented ring, effective-limit headline, unbudgeted note, paise-safe editor, carryover explainer, 4 tests)
5. Reports pager rewrite + heat-map legend. ✅ done (single-provider pager with no double-animate, December→January page, legend peak + day detail with entry counts, tests)
6. Motion audit (all ≤300 ms, reduce-motion). ✅ done
7. A11y: Semantics, 48 dp, 200% text tests, contrast test.

**Exit:** TalkBack script passes; 200% text scale has no overflow; 120 fps scroll.

### Sprint 4 — AI & India-specific (weeks 6–8, ~12 days)
1. On-device merchant/category model from corrections. ✅ done (pure-Dart `MerchantLearningModel`: `keyFor` from longest keyword or full note, weighted corrections per merchant, `maxKeys=300` cap, JSON round-trip; `MerchantLearningStore` in SharedPreferences mirrors `SmsPendingStore`; `SmartSuggest.guessCategory` gets `learned` param — learned beats habit/keyword; `_learnTarget` in sheet fires on edit-refile and insert-override; 11 model tests + 3 widget tests)
2. Natural-language local query. ✅ done (pure-Dart `NaturalQuery` parser: kind + amount comparisons + date windows; chips in search; 48 parser tests + 5 screen tests)
3. Subscription auditor + price-hike alerts.
4. UPI share-intent entry + VPA history.
5. Tax pack export for CA.
6. Gold alerts + real feed.
7. Receipt OCR line items.

**Exit:** three differentiators shipped behind toggles, all offline.

### Five "wow" ideas
1. **"Safe to spend today"** — one number that accounts for bills, goals, and salary-day window; updates live.
2. **Private household ledger** — multi-profile on one device with per-profile encryption, no server.
3. **Explain-my-month** — a local, template-based narrative ("You spent ₹3,200 on delivery; 18% more than November") generated from SQL, no cloud LLM.
4. **Gold + goal simulator** — "If you sell 5 g today and invest in your goal, you hit it 4 months earlier."
5. **Receipt-to-GST in one shot** — scan, split line items, categorize, attach, and export a filing-ready CSV.

---

## Immediate state of the tree

- I repaired the uncommitted Gold feature so the app compiles again: fixed `dbProvider`/`prefsProvider` imports, replaced the removed `StateProvider` with `NotifierProvider`, removed the duplicate `goldRateProvider`, made the screen watch the rate `int` instead of treating the service as `AsyncValue`, and removed unused locals/imports.
- `flutter analyze`: **0 errors**, 4 pre-existing info lints (`bill_split_screen.dart:601`, `tool/generate_assets.dart` prints).
- `flutter test`: date-dependent failures documented in §1.10; the Gold feature has **no tests yet**.
- Nothing has been committed; the working tree still contains the uncommitted Gold work.

**Next:** tell me which item(s) to build first. My recommendation is Sprint 1 items **1, 2, 3, 4** (signing, calendar-fragile tests, dismissal bug, voice P0s) — they are small, high-signal, and make the tree trustworthy before larger work.
