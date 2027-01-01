# Changelog

All notable changes to Dhan Diary will be documented in this file.

## v2.4.1 (2027-01-01)

Part 1 UI, accounting and localization fixes. No new Android permissions, no
accounts, no network calls, and no schema change on top of v2.4.0 (schema v18).

### UI and interactions

- **One primary add action per screen:** the shell Quick Add FAB only appears on
  Home, History and Reports; Budgets gets its own FAB (header duplicate removed).
  Loans uses a single chooser for Loan / Credit card / lent / borrowed / scan and
  never opens the expense sheet.
- **Shared create + Undo:** creating a loan or credit card shows an 8-second
  Undo snackbar. Undoing a card also removes its freshly auto-created card
  account if still unused.
- **Pinned actions and scroll cues:** the goal wizard keeps Back / Next / Create
  goal pinned below a scrolling body with a bottom fade; long lists fade where
  content continues.
- **Manage categories & accounts:** new Settings -> Tools screen to add, edit
  (name, kind/type, colour, icon) and archive/restore with Undo, in en/hi/or.

### Accounting

- **Total assets** counts positive holdings only; negative balances are surfaced
  as a warning/action, while net worth keeps a liability adjustment.
- Investment gain/loss and XIRR show an em dash when not computable; opening
  balance prompt for accounts with history; gold rate age/CTA with no fake rate.
- **Safe-to-spend** includes itemised committed outflows and explains a below
  zero result calmly.
- **EMIs:** only instalments due on or before today auto-mark paid; future ones
  require "Pay in advance" confirmation and carry a visible tag.

### Localization and formatting

- ICU plural resolver (`=N`, `one`, `other`) used for en/hi/or plurals.
- Single Indian-grouping money formatter across the app; raw `₹${...}` and
  duplicate grouping removed, enforced by `scripts/check_raw_money.dart` and a
  Dart test.
- Real en/hi/or key + placeholder + plural parity gate in
  `scripts/check_parity.dart`, wired into CI, Release and tests.

## v2.4.0 (2026-12-31)

Offline shared-expense ledger and settle-up (roadmap B8). No new Android
permissions, no accounts, no network calls, and no schema change on top of
v2.3.2 (schema v18 already carried the additive columns).

### Shared-expense ledger and settle-up

- **Settings -> Tools -> Split bills** is now a complete offline ledger. Each
  row shows the paid count, outstanding amount, progress and an **All settled**
  badge; tapping opens a live detail sheet with per-member shares, settle-up
  checkboxes, **Settle all**, edit and export.
- **Consistent balances:** a member who has not paid owes their share
  (`netOwedMinor = -shareMinor`), settling zeroes it and stamps `paidOn`; a
  split's `owedMinor` is the sum of unpaid shares and `isSettled` is true only
  when it has members and every one is settled. Create, edit, paid toggles,
  settle-by-name, settle-all and import all recompute these in one transaction.
- **Privacy-masked amounts:** every share, total and outstanding figure uses the
  app's `AmountText`, so privacy mode hides shared-expense money too.

### Encrypted `.dhanShare` files

- **Export one split** from the detail sheet after choosing a passphrase (at
  least 8 characters, entered twice). The file is written through the system
  save picker to a location the user chooses.
- **Import** from the list app bar, empty state or a received file. Files are
  validated strictly before anything is written; wrong passphrases, tampered
  envelopes and malformed payloads fail with a clean message and leave the
  database untouched.
- **Encryption:** PBKDF2-HMAC-SHA256 (120,000 iterations, random 16-byte salt)
  derives a 256-bit key; AES-256-GCM uses a fresh random 12-byte nonce and
  binds the envelope AAD. The payload contains only the split title, date,
  total, note and member names/shares/paid state - no device or account ids,
  no absolute paths.
- **Safe merges:** splits match by date and normalised title (trimmed,
  case-insensitive); existing local members and settled state are preserved,
  missing members are added, and re-importing the same file is idempotent.
  The same title on another date stays a separate split.
- **Removed dead stub:** the unwired `lib/features/shared_expense/` placeholder
  code is gone; the feature lives in `lib/features/bill_split/` and the
  existing localized Split bills entry.

### Localization and tests

- 13 new `sharedExpense*` strings in English, Hindi and Odia, and the Odia
  shared-expense copy was rewritten in proper Odia (it was previously
  machine transliteration).
- New `test/shared_expense_test.dart` (17 tests) covers codec round-trip,
  fresh salt/nonce, short passphrase, wrong passphrase, tamper, malformed
  envelopes, balance computation, settle/unsettle, settle-all, edit,
  paid-date updates, export/import round-trip, idempotent re-import, merge
  preserving local state, same-title-different-date, and the detail sheet
  settle-up flow.

## v2.3.2 (2026-12-30)

Scan-to-create for loans and CI/release pipeline fixes. No new permissions, no
schema change, and the Phase 1 quick-add, edit and undo flows are unchanged.

### Scan-to-create loan

- **Loans & Cards → + → Scan loan document** reads a sanction letter or
  statement on-device, opens the existing review screen, then creates the loan
  directly from the confirmed fields.
- **One transaction:** duplicate check, loan, amortization schedule and the
  optional encrypted scanned document are written together; a duplicate scan
  (same lender, amount and tenure) is rejected with a plain message.
- **First EMI date honoured:** when the document prints a first EMI date, the
  schedule starts on that exact date (day clamped for short months).
- **Undo:** an 8-second snackbar removes the new loan, schedule and attachment.
- **Edit in form:** opens the Add loan form prefilled from the scan and still
  requires an explicit Save.

### CI and release pipeline

- **Main is green again:** reverted the non-compiling loan-wizard and backup UI
  commits that introduced compile errors, and removed the unused imports flagged
  by CI.
- **Release workflow:** exposes `prev_tag` to the emulator install-matrix job and
  unpacks build artifacts at the workspace root where the script expects them.
- **Version:** bumped to 2.3.2+18.

## v2.3.0 (2026-12-29)

Bug-fix, feature and polish release (Steps 2–5 of the v2.3.0 plan): clearer
Transactions period filtering, safer exports, goal streaks, sync pairing UX,
tax-pack export for the CA, fuller Hindi/Odia coverage, and a reduce-motion /
UI polish pass. No new permissions and no cloud dependency.

### Fixes, exports and performance (Step 2)

- **Transactions period strip**: the period bottom sheet is replaced by a
  compact 40 dp chip strip with every supported period, so the selected period
  is always visible and one tap away.
- **Export sheet**: exports can be saved to a user-chosen file through
  Android's Storage Access Framework, with a result card (share / open / done)
  and localised copy in English, Hindi and Odia.
- **Backup round-trip smoke test**: host test covers the encrypted backup
  write → read → verify path so R8 minification cannot silently break it.
- **APK size guard**: release build keeps R8 + resource shrinking and the
  unused bundled ML Kit OCR model is excluded (unbundled Play-services OCR
  is fetched on demand), keeping the arm64 split near the 40 MB budget.

### Features and localisation (Step 3)

- **Goal contribution streaks**: factual streak display on goals (no shaming),
  with pure streak math in `lib/core/calc/goal_math.dart`.
- **Sync pairing UX**: clearer pairing / recovery-key flow on the folder-sync
  screen, including pairing helpers in `SyncService`.
- **Tax pack export**: one-tap 80C / 80D / 24(b) tax pack as PDF and CSV for a
  chartered accountant, generated fully on-device.
- **B5 localisation (en/hi/or)**: Sync (pairing, consent, recovery key),
  SMS capture, CSV/PDF import + column mapping, voice entry, bill split, GST
  scanner and tax saver are now translated with full key parity. Settings
  gained explicit Notifications and Tools section titles. AppStrings stays at
  100% en/hi/or parity.

### Animation and UI polish (Step 4)

- **Settings regrouped** into Profile / Appearance / Privacy & Security /
  Data / Notifications / Tools / About.
- **Loans & Cards** split into two tabs under one destination.
- **Quick Add polish**: visible mic and scan actions, double-submit save
  guard, 48 dp keypad targets, and a loading skeleton for the last-used
  account.
- **Shared `EmojiIcon` widget** replaces ad-hoc emoji styling in categories,
  Assets and Gold.
- **Chart semantics**: the reports donut exposes the top five categories with
  percentages to TalkBack.
- **Reduce motion**: FAB, shell and screen animations go through
  `AppMotion.maybe(context, …)` / `AppMotion` tokens (including
  `CountUpAnimation`), so `MediaQuery.disableAnimations` is respected; tabs
  use `TickerMode` to pause offscreen tickers.

### Release (Step 5)

- Version bumped to `2.3.0+17`; release pipeline, APK verifier and
  `docs/RELEASING.md` restored to the verified v2.2.0 flow (they had been
  replaced by a stub that could not sign or verify artifacts).
- `build_identity.dart` now imports `app_info.dart` prefixed so newer Flutter
  SDKs that export their own `appBuildNumber` from `services.dart` do not
  break analysis.
- GitHub Release `v2.3.0` ships sideload APKs (arm64-v8a, armeabi-v7a,
  x86_64, universal) plus Play APK/AAB and `SHA256SUMS.txt`, signed with the
  same certificate as earlier releases.

## v2.2.0 (2026-12-25)

Activation and habit release: guided first-run onboarding, a 30-day spending
forecast, "What changed this month" recap, bill calendar, UPI autopay / mandate
tracker, expanded Hindi/Odia localisation, a redesigned Home, motion tokens and
an optional weekly round-up reminder.

### Bill Split, Tax Saver and GST Scanner localisation (roadmap B5, phase 9)

- **Bill Split**: 33 new `split*` keys for the bill-split screen (empty state,
  title, date, total, member editor, paid/mark status, create/edit/delete snackbars,
  remove chip), account-type picker (`accTypeCash`, `accTypeBank`, `accTypeUpi`,
  `accTypeWallet`, `accTypeCard`, `accTypeOther`), and copy parity with new
  `splitBillsTitle`, `splitNew`, `splitCreateFirst` keys.
- **Tax Saver**: 18 new `tax*` keys for FY selector (`taxFyTooltip`, `taxFyLabel`),
  load error, summary (`taxYourDeductions`, `taxTotalDeduction`, `taxSummaryOfTotal`,
  `taxHeadroomUsed`, `taxOfLimit`, `taxOverCap`, `taxRemainingHeadroom`),
  section headers (`taxSection80cTitle`, `taxSection80dTitle`, `taxSection24bTitle`),
  contribution label (`taxContributionOther` for 'Other'), empty state and disclaimer.
- **GST Scanner**: 35 new `gst*` keys for the scanner UI (`gstRescan`, `gstPickImageError`,
  `gstScanFailed`, `gstDraftFailed`, `gstReadingInvoice`, `gstScanTitle`, `gstScanIntro`,
  `gstCamera`, `gstGallery`, `gstRetake`, `gstRechoose`, `gstCouldNotScan`,
  `gstClearerPhotoHint`, `gstFieldGstin`, `gstFieldHsn`, `gstFieldInvoiceNo`,
  `gstFieldDate`, `gstFieldSupply`, `gstSupplyIntra`, `gstSupplyInter`,
  `gstFieldTaxable`, `gstFieldCgst`, `gstFieldSgst`, `gstFieldIgst`,
  `gstFieldTotalGst`, `gstFieldGrandTotal`, `gstParsedFields`, `gstNoFields`,
  `gstAddAsExpense`, `gstEmptyTitle`, `gstEmptyBody`, `gstInfoBanner`, `gstNoTextFound`,
  `gstOcrMobileOnly`, `gstOcrReadFailed`), parsed-field chips, supply type labels
  (`gstSupplyIntra`, `gstSupplyInter`) and OCR error messages in services via
  `AppStrings.currentLanguageCode`.
- **Key parity**: 92 new en/hi/or keys added (taking `app_strings.dart` from 921 to 1013),
  five GST field keys (`gstFieldGstin`, `gstFieldHsn`, `gstFieldCgst`, `gstFieldSgst`,
  `gstFieldIgst`) listed in `sameAcrossLanguages` for cross-language consistency;
  Hindi/Odia entries follow existing glossary and are machine-assisted drafts pending
  native review.
- **Tests**: `test/localization_bills_tax_test.dart` asserts formatted-key logic,
  Hindi/Odia translations differ from English, localized OCR/scan error messages
  in services, and widget renders for BillSplitScreen (hi), TaxSaverScreen (hi/or) and
  GstScanScreen (or). `test/localization_core_test.dart` maintains full parity
  across all 1013 keys.


### Weekly round-up reminder (roadmap B7)

- **Optional weekly round-up reminder** on the Goals round-up card, off by
  default: a switch schedules a Monday 09:00 local prompt to "set aside ₹X
  this week", where X is this Monday–Sunday week's spare change at the saved
  ₹10/₹20/₹50 step. Turning the switch on asks for notification permission
  when needed; if permission is denied it stays off and a short snackbar
  explains why. The pref is stored locally (`roundup.reminder.enabled.v1`).
- **No automatic debits, no network**: the reminder only notifies; nothing is
  moved into a goal or debited from an account. A week with no spare change
  cancels the pending prompt.
- **Scheduling and resync**: one dedicated local notification on a separate
  `roundup_reminders` channel repeats weekly (Monday 09:00) and is reconciled
  with the current plan on app start, when the Goals round-up card opens or
  its week's data / step changes, and when privacy mode or language changes.
  See `docs/CALCULATIONS.md`.
- **Privacy, localisation, accessibility**: privacy mode masks the amount as
  `₹••••` and posts with private visibility; 7 new `roundupReminder*` strings
  in en/hi/or (Hindi/Odia machine-assisted, pending native review); the switch
  is a 48 dp+ `SwitchListTile.adaptive` with a TalkBack label; 360 dp at 200%
  text verified by widget test. Tests cover next-prompt math, opt-in/out,
  denied permission, privacy masking and notification copy.

### Settings and Profile localisation (roadmap B5, phase 1)

- **Settings and Profile now speak English, Hindi and Odia**: the Settings
  screen (appearance, theme/accent, home-screen widget, privacy & security,
  wealth, automation and data sections), the Profile page and all its sheets
  and dialogs (avatar picker, personal/money profile fields and validation,
  insights and streaks, preferences, language / theme / notification sheets,
  import sheet, delete-all dialog) plus the app-lock and block-screenshots
  settings tiles and the startup error screen use `AppStrings` instead of
  hardcoded English. Deeper app-lock manager / PIN sheets, `AppDate`
  month/weekday names and all other feature screens stay English for later
  phases; **B5 remains open**.
- **Strings and helpers**: 128 new en/hi/or keys and 12 previously missing
  Hindi/Odia entries backfilled (572 keys at full parity across en/hi/or);
  added reusable `AppStrings.format(key, params)` and `AppStrings.accentName`
  helpers, plus the `allKeys` inventory. Three unused English values were
  refined for clarity (`longestStreak`, `totalActiveDays`,
  `deleteAllSubtitle`). All Hindi/Odia text is machine-assisted and pending
  native review in `docs/TIPS_TRANSLATION_REVIEW.md`.
- **Scope checks**: no schema, permission, network or telemetry changes; no
  release build or APK-size measurement (unmeasured) was performed for this
  phase. Tests cover full key/placeholder parity and localized Settings and
  Profile widget renders in Hindi/Odia.

### App-lock manager, PIN sheets and lock screen localisation (roadmap B5, phase 2)

- **App-lock flow now speaks English, Hindi and Odia**: the app-lock manager
  sheet (biometric switch, Change PIN, Lock now, Turn off app lock, security
  footer), PIN setup / change / disable flow (titles, prompts, validation and
  failure messages, biometric confirmation and recovery warning), all lock
  screen states (welcome/PIN entry, wrong-PIN and lockout messages, forgot-PIN
  reset panel, reset failure) and setup/change/disable toasts use `AppStrings`.
  The biometric prompt reason is localized as well.
- **TalkBack on the PIN keypad**: the icon-only fingerprint and backspace keys
  now expose localized semantic labels instead of being unlabeled.
- **Strings**: 39 new en/hi/or keys (611 keys at full parity across en/hi/or;
  placeholders `{s}` for lockout countdowns and `{error}` for reset failures).
  The existing Odia `appLock` label was harmonised from `ଏପପ୍ ଲକ୍` to
  `ଆପ୍ ଲକ୍` to match the rest of the new copy. All Hindi/Odia text is
  machine-assisted and pending native review in
  `docs/TIPS_TRANSLATION_REVIEW.md`.
- **Scope boundary**: other feature screens and `AppDate` month/weekday names
  remain English; **B5 stays open** pending those phases and native review. No
  schema, permission, network or telemetry changes; no release build or
  APK-size measurement was performed (unmeasured). Tests cover the lock screen
  and app-lock manager in Hindi/Odia, localized PIN keypad semantics and full
  key/placeholder parity.

### Quick Entry (3-tap add) localisation (roadmap B5, phase 3)

- **Quick Entry sheet now speaks English, Hindi and Odia**: the high-frequency
  3-tap add flow (Amount → Category → Account → Note → Review) uses `AppStrings`
  for the title, segment labels (Spend / Income / Move), empty states, step
  headers, button labels (Back / Continue / Save), success toast ("Saved!"),
  semantic labels, and Undo snackbar. The `entryRemoved` and `updated` getters
  now have table entries in all three languages.
- **Reuse-first key policy**: reused existing keys (`spend`, `income`, `move`,
  `account`, `close`, `onbBack`, `onbContinue`, `save`, `saveIncome`,
  `saveTransfer`, `saveExpense`, `saved`, `undo`, `goalReview`,
  `upiMandatesNoteLabel`, `quickAddTooltip`); added 18 new `quick*` keys for
  genuinely new surface text. Total 629 keys at full parity across en/hi/or.
- **Context capture fix**: the success timer captures `AppStrings` before
  `nav.pop()` so the Undo snackbar renders after the sheet dismisses.
- **Tests**: all 7 existing Quick Entry widget tests pass; accessibility test
  covers 200% text scale and semantics; `localization_core_test.dart` asserts
  full key/placeholder parity and the three new Quick Entry formatters.
- **Scope boundary**: `AppDate` month/weekday names remain English; **B5 stays
  open** pending remaining feature screens and native review. No schema,
  permission, network or telemetry changes; no release build or APK-size
  measurement was performed (unmeasured).

### Home screen localisation (roadmap B5, phase 4)

- **Home screen now speaks English, Hindi and Odia**: the high-visibility daily
  surface (greeting, forecast sheet, recap card, upNext tools, safe-to-spend
  breakdown, upcoming bills strip, and all icon tooltips) uses `AppStrings` for
  all user-visible text.
- **Reuse-first key policy**: reused existing keys (`income`, `spend`, `transfer`,
  `seeAll`, `close`, `privacyTooltip`, `remindersTooltip`, `settingsTooltip`,
  `forecastSheetTitle`, `forecastSheetExplain`, `forecastAtPace`, `forecastBasis`,
  `forecastSemantic`, `recapTitle`, `recapBasis`, `recapMore`, `recapLess`,
  `recapUncategorised`, `recapSemanticRow`); added 3 new `homeHeader*` keys for
  the mini-stat row labels (Income / Spent / Savings). Total 632 keys at full
  parity across en/hi/or.
- **Tests**: all existing Home widget tests pass; `localization_core_test.dart`
  asserts full key/placeholder parity and the new formatters.
- **Scope boundary**: `AppDate` month/weekday names remain English; **B5 stays
  open** pending other feature screens (Loans, Transactions, Reports, Reminders,
  more) and native review. No schema, permission, network or telemetry changes;
  no release build or APK-size measurement was performed (unmeasured).

### Reminders localisation and notification copy (roadmap B5, phase 7)

- **Reminders now speak English, Hindi and Odia**: the reminders list (app bar,
  list/calendar toggle, More menu, empty states, section headers, snooze
  label, mark paid/done tooltips, Undo snackbars), month calendar day header
  and empty-day copy, notification-health banners and the "Keep reminders
  reliable" guide, the reminder editor (fields, kinds, lead/repeat chips,
  active/muted hints, save/test/delete buttons, toasts) and notification
  channel/action/test copy use `AppStrings`. `ReminderKindUi` and `RepeatKindUi`
  labels now take `AppStrings`; so do the `ReminderMath` labels
  (`formatTime` am/pm, `leadLabel`, `dueLabel`), which follow
  `AppStrings.currentLanguageCode` like `AppDate`.
- **Notification countdown refactor**: notification bodies use a new
  `ReminderMath.notificationDueLabel` day-count helper ("Due in N days",
  "Due tomorrow", "Overdue by ..."), replacing the English `startsWith('Due ')`
  check. The scheduler builds channel name, description, actions and test body
  from the active language. Known limitation: an in-app language change affects
  already-scheduled notifications only after the next reminder sync/app launch.
- **Strings**: 85 new en/hi/or keys (list/editor/guide/banner copy, kind and
  repeat labels, due/overdue/lead labels, am/pm, notification channel/actions),
  taking `app_strings.dart` to 854 keys at full parity. Reused existing keys
  (`saveChanges`, `delete`, `undo`, `today`, `done`, `markPaid`, `loanOverdue`,
  `loanType`, `monthly`, `netWorthCustom`, `billKindEmi`,
  `upiMandatesPausedSection`, `loanDueToday`, `billCalendarOn`,
  `billCalendarToday`, `billCalendarNothingOnDay`, `billCalendarPrevMonth`,
  `billCalendarNextMonth`, `upiMandatesAmountLabel`). Brand-only guide titles
  (`Xiaomi / Redmi / POCO`, `Samsung`, `Oppo / Vivo / Realme / OnePlus`) stay
  identical in all three languages and are listed in `sameAcrossLanguages`.
  All Hindi/Odia text is machine-assisted and pending native review in
  `docs/TIPS_TRANSLATION_REVIEW.md`.
- **Tests**: full suite 1048/1048 passed; `test/reminder_math_test.dart` covers
  localized due/lead/time labels and notification countdowns in hi/or/en;
  `test/reminders_screen_test.dart` covers kind/repeat labels plus Hindi list and
  editor and Odia calendar renders; `test/localization_core_test.dart` keeps
  full key/placeholder parity. `flutter analyze` reports only the 19
  pre-existing infos/warnings.
- **Scope boundary**: Assets, Gold, Sync, SMS capture, document/CSV/PDF import,
  GST scanner, bill split, voice entry, tax saver and secondary labels inside
  partially localised screens remain English; **B5 stays open** pending those
  surfaces and native review. No schema, permission, network or telemetry
  changes; no release build or APK-size measurement was performed
  (unmeasured).

### Localised date names and month/weekday grids (roadmap B5, phase 6)

- **Dates now speak English, Hindi and Odia**: `AppDate` month and weekday
  names (`fmtDate`, `fmtDateShort`, `fmtMonthYear`, `fmtWeekday`,
  `monthsShort` / `monthsLong` / `weekdaysShort`) follow the active app
  language, so transaction dates, report charts and summaries, reminders,
  bill calendar headings, goals and export month labels all localise without
  per-screen changes.
- **Strings and delegate**: 31 new en/hi/or keys (12 short months, 12 long
  months, 7 Monday-first weekdays), taking `app_strings.dart` to 769 keys at
  full parity. `AppStrings.delegate.load` now updates
  `AppStrings.currentLanguageCode` and returns synchronously; English stays
  the default until a localised locale loads. All Hindi/Odia month and
  weekday names are machine-assisted drafts pending native review.
- **Tests**: `app_date_test.dart` checks English, Hindi and Odia formatting and
  key presence; `localization_core_test.dart` checks the delegate switches
  `AppDate` across hi/or/en; the date-rendering widget tests (bill calendar,
  reminders, reports, UPI mandates, Home, Tips, onboarding) still pass.
- **Scope boundary**: the English-query parser (`natural_query.dart`) still
  accepts English month words only; Reminders, Assets, Gold, Sync, SMS capture,
  document/CSV/PDF import, GST scanner, bill split, voice entry, tax saver and
  secondary labels inside partially localised screens remain English; **B5
  stays open** pending those surfaces and native review. No schema, permission,
  network or telemetry changes; no release build or APK-size measurement was
  performed (unmeasured).

### Goals, Net Worth, Budgets, Cards and Loans/Reports screen localisation (roadmap B5, phase 5)

- **Feature screens now speak English, Hindi and Odia**: Goals (list, empty
  state, goal wizard steps, goal detail actions and the add-money dialog),
  Net Worth (app bar, empty state, liabilities heading, customise sheet and
  Done action), Budgets (app bar, category envelopes header, empty state,
  envelope editor and roll-over switch) and Cards detail (title, error/not-found
  states, this-cycle / past-statements headings and Pay bill) use `AppStrings`
  instead of hardcoded English. Loans detail and editor sheets (cost summary,
  APR/IRR explainers, charges, prepayment, sanction scan and lender fields) and
  Reports/Transactions export and list labels (PDF/CSV, range/month/year,
  Load more, transactions title) were localised in the same pass.
- **Reuse-first key policy**: reused existing keys where they matched
  (`cancel`, `onbBack`, `netWorthTitle`, `netWorthCustomise`, `netWorthLiquid`,
  `netWorthTotal`, `netWorthCustom`, `goalReview`, `goalAddMoney`,
  `goalWithdraw`, `navBudgets`, `navLoans`, `loanDeleteConfirm`, `editLoan`,
  etc.); added 103 new English keys with matching Hindi/Odia entries. Total
  738 keys at full parity across en/hi/or. `pdf` / `csv` deliberately stay
  `PDF` / `CSV` in all three languages (listed in `sameAcrossLanguages`).
- **Tests**: all existing Goals, Budgets, Cards, Net Worth, Assets hub,
  Reports/Transactions and localization tests pass; `localization_core_test.dart`
  asserts full key/placeholder parity.
- **Scope boundary**: several secondary labels inside these screens (some
  tooltips, dialogs and report headings) plus Reminders, Assets, Gold, Sync,
  SMS capture, document/CSV/PDF import, GST scanner, bill split, voice entry,
  tax saver and `AppDate` month/weekday names remain English; **B5 stays open**
  pending those surfaces and native review. No schema, permission, network or
  telemetry changes; no release build or APK-size measurement was performed
  (unmeasured).

### Guided first-run onboarding (roadmap B4)

- **Four-step first-run wizard** instead of landing on an empty Home: language
  (English / हिन्दी / ଓଡ଼ିଆ, applies immediately and persists), name and
  currency; monthly income and salary day (1–31); optional first overall
  monthly budget and optional sample data; accent colour, theme, AMOLED and
  privacy mode. Finishing writes only local state (profile, defaults, optional
  budget, optional marked demo rows, `onboarded` flag); no schema migration and
  no network access. See `docs/ONBOARDING_GUIDE.md`.
- **Sample data is now explicit opt-in** (switch off by default) and, when
  enabled after a real budget is set, demo seeding skips the overall budget and
  any category envelope the user already budgets, so two active budgets never
  compete for the same target.
- **Validation and retry safety**: required name, positive income/budget when
  filled (inline errors, clear on edit); finishing updates an existing profile
  row on retry instead of duplicating it.
- **Language switching fixed**: `languageControllerProvider.setLanguage` now
  also updates `ThemeSettings.languageCode`, and the Settings language picker
  uses that controller, so switching language updates the app locale
  everywhere.
- **Accessibility and localisation**: all 40 new `onb*` strings in en/hi/or
  (Hindi/Odia machine-assisted, pending native review in
  `docs/TIPS_TRANSLATION_REVIEW.md`); TalkBack step-progress live region and
  accent labels; haptics on selection; reduce-motion aware transitions; 360 dp
  at 200% text verified by widget test.

### 30-day spending forecast on the Home hero (roadmap B1)

- **"At this pace" month-end estimate** on the Home hero: projects the current
  financial month's spending from the pace so far
  (`spent × daysInMonth / daysElapsed`, same salary-day window as
  safe-to-spend). Labelled as an estimate ("≈" + "Estimate from N days so
  far") and never stated as fact; the safe-to-spend breakdown sheet explains
  the formula and basis. See `docs/CALCULATIONS.md`.
- **Honest visibility rules**: hidden in the first 4 elapsed days (needs at
  least 5 days of data), on the last day of the window, and when nothing has
  been spent yet. Pure model in `lib/domain/models/spend_forecast.dart`, no
  new queries or network access.
- **Privacy, localisation, accessibility**: masked as `₹••••` in privacy mode;
  6 new `forecast*` strings in en/hi/or (Hindi/Odia machine-assisted, pending
  native review); TalkBack reads the estimate as one labelled sentence; hero
  line wraps at 360 dp / 200% text; breakdown sheet scrolls.

### "What changed this month" recap card (roadmap B2)

- **Factual category-shift card on Home**: compares category spending for the
  elapsed days of this financial month (salary-day window) with the same
  number of days last month, capped by the shorter previous month. Shows up to
  3 categories that moved by at least ₹500 and, when last month was non-zero,
  at least 20%. Pure model in `lib/domain/models/month_recap.dart`; computed
  locally from existing transactions, no telemetry, no network.
- **Hidden when meaningless**: fewer than 5 days to compare, no spending on
  either side, or no category clearing the thresholds. No overall-spending
  verdict and no overspending/warning copy; rows say "₹X more" / "₹Y less"
  with neutral icons. See `docs/CALCULATIONS.md`.
- **Privacy, localisation, accessibility**: amounts masked as `₹••••` in
  privacy mode (text and TalkBack); 6 new `recap*` strings in en/hi/or
  (Hindi/Odia machine-assisted, pending native review); each row is one
  TalkBack sentence; 360 dp / 200% text verified by widget test.

### UPI autopay / mandate tracker (roadmap B6)

- **Local mandate list** under Settings → Automation → "UPI autopay": add a
  merchant/biller manually (amount optional), frequency (monthly, quarterly,
  half-yearly, yearly) and anchor date; next debit is derived without drift so
  month-end anchors clamp in shorter months and return afterwards. See
  `docs/CALCULATIONS.md`.
- **Review-only suggestions from imported statements**: existing imported
  expense rows with explicit whole-word autopay markers (`autopay`, `mandate`,
  `e-mandate`, `NACH`, `ECS`, `standing instruction`) are grouped per merchant;
  "Track" opens the editor prefilled and "Dismiss" stays dismissed on this
  device. Tracked and dismissed merchants are filtered out, nothing is
  auto-tracked, and the existing subscription audit / recurring detection is
  not reused or duplicated.
- **Pause, resume, edit, delete with confirmation**: active mandates sort by
  next debit, paused mandates stay in a separate list; the summary shows
  active count, monthly equivalent and next debit.
- **Schema and storage**: additive Drift table `upi_mandates` (schema v17,
  migration creates the table only if missing; no existing rows touched).
  Local only; no network, banking credentials or UPI IDs; carried by existing
  encrypted backup/restore and folder-sync snapshots, cleared by wipe-all and
  demo cleanup.
- **Privacy, localisation, accessibility**: privacy mode masks mandate and
  suggestion amounts (`₹••••`) in text and TalkBack; 48 new `upi*` strings in
  en/hi/or (Hindi/Odia machine-assisted, pending native review); TalkBack
  labels for cards and merchant-qualified actions; selection haptics; editor
  sheet honours reduce-motion; 360 dp at 200% text verified by widget test.

### Bill calendar month view (roadmap B3)

- **Read-only month grid** of unpaid loan EMIs, unpaid card statement balances
  and active standalone reminders, opened from the Home "Upcoming" strip
  calendar action or the Reminders "More" menu. Tap a day to see what is due
  on it; month arrows move across months, and returning to the current month
  selects today. See `docs/CALCULATIONS.md`.
- **No double counting, no edits**: reminders linked to a loan or card are
  skipped because the EMI / card statement row already covers that due date.
  No new tables or migrations; card statements are materialised by the existing
  idempotent refresh.
- **Privacy, localisation, accessibility**: past unpaid entries show an
  "Overdue" label; privacy mode masks amounts in rows and TalkBack; 15 new
  `bill*` strings in en/hi/or (Hindi/Odia machine-assisted, pending native
  review); each day cell and bill row has a full TalkBack label; selection
  haptics; route transitions honour reduce-motion; 360 dp / 200% text verified
  by widget test.

### Gold Tracker and Assets localisation (roadmap B5, phase 8)

- **Gold Tracker and the Assets hub now speak English, Hindi and Odia**:
  holdings list, summary cards, rates and stale-rate hints, add/edit holding
  sheets, purity/making-charge labels, value previews, empty/error states and
  wealth-hub allocation labels use `AppStrings`; 67 new keys take
  `app_strings.dart` to **921 keys** at full parity across en/hi/or (Hindi/Odia
  machine-assisted, pending native review).
- **Tests and checks**: `test/localization_core_test.dart` keeps key and
  placeholder parity; `scripts/check_l10n.sh` and the Localization Quality Gate
  workflow were made executable on checkout so CI no longer fails on the gate
  script.

### Home redesign and motion tokens

- **Three-zone Home layout**: compact pinned header that grows with text scale,
  a Safe-to-Spend hero with days-left chip and mini income / spend / savings /
  budget stats, quick-action tools row (add expense, add income, import/scan
  SMS, budgets), then month recap, tips, dashboard, upcoming bills and recent
  activity. All amounts and labels respect privacy mode, en/hi/or strings and
  360 dp / 200% text.
- **Motion and design tokens**: shared `AppColors`, `AppMotion` (with
  reduce-motion-aware durations for sheets and dialogs) and `AppType` tokens,
  `CountUpAnimation` and `ShimmerSkeleton` widgets, and optional count-up
  animation on `AmountText` (enabled on the dashboard's spent figure and
  skipped in privacy mode).

## v2.1.0 (2026-12-20)

Trust, polish and quick-wins release: money tips, reliable loan delete with
undo, broken-loan repair and three small features that turn tracking into
saving.

### Money tips card (Home)

- **252 original one-sentence money tips** in English, Hindi and Odia,
  versioned in `assets/tips/tips_v1.json` across 20 categories. 240 are in the
  default pool; 12 time-sensitive facts carry `verify_by` and stay out of the
  default rotation until reviewed.
- **Persisted shuffle-bag rotation**: no tip repeats until the whole cycle is
  done, never the same tip twice in a row, and a 60-tip recent history is kept
  across restarts. A fresh tip is picked on app open, on opening again after
  4 hours, on pull-to-refresh, or by tapping the card / "Next tip".
- **Transparent context rules** (at most 1 in 3 picks, never shaming): EMI or
  card due within 3 days, budget over 80%, salary day, first week, festival
  season, no entries today, streak milestones.
- **Card UI**: category icon, fixed height, subtle cross-fade (disabled with
  reduce motion), TalkBack label, 360 dp and 200% font safe, bookmark
  favourites, optional deep-link action ("Set a budget", "Open Loans", ...),
  share as a clean PNG image without buttons, and quiet settings (off,
  categories, tip language) in Settings → Money tips.
- **Docs and gates**: `docs/TIPS_GUIDE.md`, `docs/TIPS_TRANSLATION_REVIEW.md`
  (all Hindi/Odia text is machine-assisted and pending native review), plus
  automated catalog/shuffle-bag/context/widget tests.

### Loans: reliable delete, broken-loan repair, correct figures

- **Root cause** documented in `docs/LOAN_DELETE_ROOT_CAUSE.md`: deleting a
  loan with an attached encrypted document hit a foreign-key violation
  (`attachments.loanId` was never cleared), reminders were left orphaned, the
  cascade was not transactional, and the unawaited call swallowed the
  exception. Incomplete loans produced misleading "All EMIs paid" labels and
  Monthly EMI outflow skipped schedule-less loans.
- **Delete end to end**: trash icon (48 dp + tooltip), card swipe, long-press
  and detail overflow menu all open one confirmation dialog that explains what
  is removed and offers "Keep the EMI expenses I already recorded in
  Transactions" (default) or "Delete them too". The delete runs in a single
  database transaction with cascade, cancels scheduled reminders, removes
  attachment files, invalidates providers immediately and shows a generic-free
  specific error with "Copy diagnostics" if anything fails.
- **8-second Undo** via `loans.deleted_at` soft delete (schema v16, migration
  idempotent); purged after the undo window or after 30 days. Restore brings
  back the loan, schedule and deleted EMI expenses.
- **Broken loans**: incomplete loans show "This loan is incomplete — Fix"
  which opens the prefilled editor and regenerates the schedule; incomplete
  loans can still be deleted. New loans are prevented from being saved
  incomplete.
- **Correct figures**: a loan is never "All EMIs paid" when it has no schedule
  or 0 of N paid — it shows "Schedule incomplete" or "0 of N paid". Monthly
  EMI outflow sums active loans including stored EMIs with no schedule (with
  a warning). Interest remaining and Payoff today use the same engine; Payoff
  today shows the breakdown of outstanding + accrued interest + foreclosure
  charges.

### Roadmap and quick wins

- **`docs/ROADMAP.md`**: honest product analysis, competitor gaps (Walnut,
  Money Manager, Wallet by BudgetBakers, Splitwise, Fi, Jupiter, CRED),
  RICE-scored backlog, three-release plan and success metrics.
- **Savings-rate insight on Dashboard**: `(income − spent) / income` card with
  factual tone for overspending, masked amounts in privacy mode, pure math and
  tests.
- **Round-up savings planner on Goals**: rounds this month's expenses up to
  the next ₹10 / ₹20 / ₹50 (choice persisted), shows the spare change and
  prefills a 12-month goal with the monthly amount.
- **Share monthly summary from Reports**: shares a clean text summary (spend,
  income, saved %, top category/merchant, entry count) using localised labels
  and the system share sheet.
- All new UI strings have English, Hindi and Odia entries; Hindi/Odia text is
  machine-assisted and joins the native review list.

### UI fixes

- **Home top bar**: Home now uses a pinned, translucent status-bar-safe top
  bar, so the header never scrolls under the clock and content scrolls beneath
  it. Pull-to-refresh starts below the bar. Toolbar height grows with font
  scale for 200% text safety. The money-tip card sits above the dashboard so
  it mounts and rotates on the first frame.
- **Loans**: removed the duplicate "Add loan" / "Add credit card" section
  buttons (and per-section header "Add" shortcuts). The FAB chooser is now the
  single primary add action on the screen.

### Release

- Version `2.1.0` (build `15`), same package IDs, flavors and signing key as
  v2.0.0. Phone checklist and APK checksums are recorded with the release.

## v1.5.2 (2026-12-17)

Install reliability, release hardening and build identity release.

- **Root cause of "App not installed" found:** the APK copy on the phone was
  corrupted/incomplete. Android rejected it with
  `INSTALL_PARSE_FAILED_NO_CERTIFICATES` (APK Signature Scheme v2 SHA-256
  digest of contents did not verify). The published asset, all previous APKs
  and the release key were valid and unchanged — there was no signing
  mismatch and no bad build. Re-downloading and checking SHA-256 fixes it.
- **Clear versioned asset names + checksums:** `DhanDiary-sideload-v1.5.2-arm64-v8a.apk`,
  `-armeabi-v7a.apk`, `-universal.apk` (phone ABIs only), `DhanDiary-play-v1.5.2.aab`
  / `.apk`, and `SHA256SUMS.txt`. The arm64-v8a split is the recommended
  download (~44 MB).
- **Smaller release APKs:** R8 minification + resource shrinking enabled
  (keep rules preserved), APK Signature Scheme v3 added alongside v2, and
  unused BouncyCastle PQC/X.509 resources trimmed. arm64-v8a split 54.1 MB →
  44.0 MB; armeabi-v7a 48.5 MB → 38.4 MB.
- **Verification everywhere:** `scripts/verify_apk.sh` checks signature, signer
  certificate SHA-256, package, versionName, split-per-ABI versionCode,
  min/target SDK, ABIs and non-debuggable for every APK, and the JAR
  signature/certificate for the Play AAB. Expected identity lives in
  `scripts/release-expectations.properties`.
- **CI release pipeline:** `.github/workflows/release.yml` builds, signs,
  verifies, checksums and publishes on `v*` tags (with configured secrets),
  rejects build numbers that are not higher than the previous tag, and runs
  `scripts/test_install_matrix.sh` on an emulator (update in place with
  database hash check, fresh install, Play + Sideload coexistence).
- **Settings → About build identity:** shows app, flavor, version, build
  number, package name and signing certificate SHA-256 prefix (read from
  PackageManager) with **Copy build info**.
- **Sideload first-run notice:** explains key-matched updates and incomplete
  downloads, with **Back up before updating** (opens the encrypted backup
  sheet) and a Sideload-only **Check for updates** link to the latest GitHub
  release.
- **Docs:** new `docs/INSTALL.md` (install guide, "Why did my install fail?"
  error-code table, OEM/phone blockers, backup → uninstall → install → restore
  when a key changes, phone checklist), `docs/SIGNING.md` (single release key,
  fingerprint, CI secrets, keystore backups and loss impact) and
  `docs/RELEASING.md` (release runbook, versionCode scheme, size breakdown).

## v1.5.1 (2026-12-16)

Data, backup and import reliability release. Everything is local: there is no
Google Drive, OAuth or cloud account in this build.

- **Profile → Data works end to end.** Export opens the real CSV/PDF sheet,
  Import opens CSV and bank-statement PDF import, Backup opens the local
  encrypted `.ambackup` sheet, and Delete all data now actually wipes the
  database, encrypted attachments and key, avatar, device settings,
  app-lock/sync secrets and internal safety snapshots. Settings uses the same
  wipe service.
- **Checksummed v2 encrypted backup.** The passphrase-locked `.ambackup` now
  carries the SQLite database, encrypted receipts/documents, the attachment
  key and the profile avatar, with a SHA-256 checksum, AES-256-GCM payload and
  authenticated header (PBKDF2-HMAC-SHA256). Attachment paths are rewritten on
  restore so Play ↔ sideload restores keep receipts working. Legacy v1
  (database-only) backups still restore. Restores write a pruned pre-restore
  safety snapshot before replacing live data.
- **Release-path isolate fix.** `createBackup` no longer captures the service
  and its drift database inside the background isolate closure; backup
  creation previously failed in release builds with an unsendable-isolate
  error. A regression test now runs the default background path.
- **Safer, undoable import.** CSV reads UTF-8/BOM, UTF-16 and Latin-1; detects
  comma/tab/semicolon/pipe delimiters; auto-detects Date, Account, Amount,
  Narration, Category, Type, DR/CR and separate Debit/Credit columns. A bare
  positive amount with no type/debit-credit hint is reported as ambiguous
  instead of guessed as income. CSV and PDF imports take a pre-import safety
  snapshot and offer **Undo**; new categories are cleaned up on undo.
- **Verified on the Android 15 emulator with the signed release sideload APK:**
  PDF export/share, CSV preview/import/undo, backup save through the system
  picker, restore preview/restore, and Delete all data returning to onboarding.
- **Tests:** 865 tests passing. `flutter analyze`: 0 errors, 0 warnings.

## v1.5.0 (2026-12-13)

Accurate, honest document scanning. The scan pipeline was rebuilt around
**quality-gated, multi-page input**, a layout-aware extractor and a review
screen that shows confidence and source text for every value.

- **Scan pipeline**: every image is checked for blur/exposure before OCR; a
  staging tray accepts camera, gallery and multi-page PDFs; scanned PDFs are
  rasterised at 300 DPI when there is no usable text layer; OCR runs in a
  background isolate.
- **PDF text layers**: subset-font PDFs produced by Word/Chrome are now
  decoded through their ToUnicode CMap instead of being rejected as
  "no selectable text". Password prompts, encrypted files and non-PDF input
  are distinguished in the error message.
- **Layout-aware extraction**: label/value matching uses word boundaries,
  geometry and the printed value above the label when forms are laid out that
  way. Pasted text and text-layer PDFs without OCR geometry are read in
  reading order instead of returning an empty form.
- **No invented fields**: a value is only kept when it really is money, a
  date, a plausible tenure or a person name. Application forms and profile
  sheets are detected and the "requested" amount is flagged low-confidence;
  the applicant's own bank account is not mistaken for the loan's last-4.
- **Repayment schedules**: when a schedule repeats a different installment
  than the first one, the regular EMI is used (the first installment often
  includes part-month interest) and both values remain selectable.
- **Review screen**: values grouped by confidence, alternative candidates,
  tap-to-see source line, and on-device learning that remembers the user's
  corrections.
- **Accuracy gate**: 14-document synthetic corpus, 116 fields, currently
  116/116 (100%) against a hard 85% threshold.
- **Tests**: 857 tests passing.

## v1.4.0 (2026-12-09)

Public launch as **Dhan Diary** (`com.dhandiary.app`), with an honest
Play/sideload split. Version numbers continue from the pre-rebrand 1.3.x line
so tags stay unique; the Play listing itself is a first upload.

- **Branding**: new “Ascending Ledger” mark, adaptive + monochrome launcher
  icons, Android 12+ splash, white notification icon, 512×512 Play icon,
  1024×500 feature graphic. Generated deterministically by `tool/gen_branding.dart`.
- **Two flavors**:
  - `play` — no SMS permissions at all (`tools:node="remove"`), imports through
    paste, Android share, CSV and manual entry.
  - `sideload` — optional `READ_SMS`/`RECEIVE_SMS` inbox capture; separate
    application ID so it can coexist with the Play install.
- **Paste / share import**: new review sheet parses one message on-device,
  ignores OTPs, failed payments and promotions, then hands off to Quick Entry.
- **Share intent**: `ACTION_SEND` (`text/plain`) to the app, plus a native
  `share` MethodChannel for initial and warm intents.
- **Runtime capability check**: the SMS screen switches to paste/share when the
  build declares no inbox permission. The home shortcut and Settings relabel to
  “Import SMS” and hide scan controls in the Play build.
- **Privacy accuracy**: removed false SQLCipher claims — the local database is
  documented as not encrypted at rest. Backup KDF (PBKDF2-HMAC-SHA256) and sync
  KDF (Argon2id) are now stated separately. Added an in-app privacy-policy link.
- **16 KB page sizes**: replaced the 4 KB-aligned JitPack `JP2ForAndroid`
  `libopenjpeg.so` with the maintained Maven Central `jp2-android:1.0.5`
  build, so all 64-bit native libraries are 16 KB aligned.
- **Target API 36** (compileSdk 36, targetSdk 36, minSdk 24).
- **Release hardening**: fail-closed signing guard, expanded `.gitignore`,
  `release/SIGNING.md`, `docs/PLAY_COMPLIANCE.md`, `docs/LAUNCH_CHECKLIST.md`.
- **Website**: static privacy policy, landing page and contact page in `site/`.
- **Tests**: 832 tests passing, including paste/share import and app-version
  sync.

## v1.3.0 (2026-12-07)

- **Optional End-to-End Encrypted Sync & Backup** (Item 3):
  - Credential-free folder backend: pick any local/synced folder (Google Drive, OneDrive, Dropbox, Syncthing) via `FilePicker.pickDirectory()`.
  - AES-256-GCM data encryption with Argon2id key derivation (memory=64MB, iterations=3, parallelism=4, 32-byte salt).
  - User passphrase (min 8 chars) or 24-word recovery phrase (192-bit entropy, fixed 256-word list) to unwrap the data key.
  - Android Keystore cache for biometric/PIN unlock after initial passphrase entry.
  - Recovery phrase generated once at setup; never displayed again.
  - Passphrase change re-wraps the data key (new salt + KDF params) and pushes updated vault to backend.
- **Sync Engine**:
  - UUIDv7 identifiers with microsecond timestamps for LWW ordering.
  - Outbox capture with exponential backoff retry (1m→2m→4m→8m→15m max).
  - Pull with per-entity cursors; idempotent apply via `synced_hash`.
  - LWW merge by `updated_at_us`; conflicts stored for manual resolution.
  - Schema v15 additive tables: `sync_records`, `sync_outbox`, `sync_kv`, `sync_conflicts`, `sync_devices`, `sync_snapshots`.
- **Encrypted Database Snapshots** (Grandfather-Father-Son retention):
  - `VACUUM INTO` → AES-256-GCM encryption → written to `snapshots/` folder.
  - Daily (keep 7), Weekly/Monday (keep 4), Monthly/1st (keep 6), Manual (never auto-deleted).
  - Restore from any snapshot; export/import encrypted snapshot files.
- **Multi-Device Management**:
  - Device registration with friendly names.
  - Revoke device → pushes revocation; revoked device can no longer sync.
  - Device list shows last seen, current device indicator.
- **DPDP Act 2023 Compliance**:
  - Sync is opt-in; app works fully offline by default.
  - Privacy Policy link in setup; clear consent before first sync.
  - Export all data (JSON + CSV) from Settings.
  - Double-confirm deletion: "Delete Cloud Data" (keeps local) and "Delete Account" (requires typing "DELETE").
- **Backup & Sync UI** (`SyncScreen`):
  - Setup wizard: folder picker → passphrase → recovery phrase (confirm) → test unlock.
  - Status chip: Not configured / Synced / Syncing / Error.
  - Manual sync button with progress; last sync timestamp.
  - Snapshot retention config (7/4/6) with live preview of next scheduled.
  - Manual snapshot button; list with kind badges, size, date; restore/export/delete.
  - Device management: list, revoke, current device badge.
  - Security: change passphrase (re-wrap), view recovery phrase (after auth).
  - Danger zone: Delete Cloud Data (double-confirm), Delete Account (type DELETE).
- **Tests**: 4 recovery phrase, 6 sync crypto, 4 sync engine, 5 sync snapshot, 1 v15 migration = 20 new tests.
- **Documentation**: `docs/SYNC_AND_SECURITY.md` (encryption model, data model, protocol, retention, backend, multi-device, DPDP).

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