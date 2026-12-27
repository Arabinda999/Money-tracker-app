# Money Tips — Translation Review Status

**Bottom line: every `text_hi` (Hindi) and `text_or` (Odia) string in
`assets/tips/tips_v1.json` is machine-assisted (AI-generated) and has NOT yet
been reviewed by a native speaker.** English (`text_en`) is the source of
truth. Treat Hindi and Odia as usable drafts, not as professionally verified
copy. The same applies to `label_hi` / `label_or` on categories and action
buttons.

## Scope

| Locale | Field(s) | Count | Authoring | Native review |
| --- | --- | --- | --- | --- |
| `en` | `text_en`, `label_en`, `categories.*.label_en`, `action.label_en` | 252 tips + 20 categories + 15 action labels | Original, written for this app | Source of truth |
| `hi` | `text_hi`, `label_hi`, `categories.*.label_hi`, `action.label_hi` | Same coverage (no empty strings) | Machine-assisted translation | **Pending** |
| `or` | `text_or`, `label_or`, `categories.*.label_or`, `action.label_or` | Same coverage (no empty strings) | Machine-assisted translation | **Pending** |

Every tip ships all three languages and every Hindi/Odia string is distinct
from its English counterpart; the quality gate in
`test/tips_catalog_test.dart` enforces completeness and script presence.
Completeness is **not** a claim of fluency or cultural fit.

## What was machine-translated

- All 252 Hindi and 252 Odia tip sentences.
- 20 category labels in both languages.
- 15 deep-link action button labels (budget, loans, assets, reports,
  transactions, reminder, quick add) in both languages.
- The 22 UI strings used by the tip card and settings sheet (see
  `lib/core/i18n/app_strings.dart`, keys starting `tips`), authored in the
  same pass and likewise pending native review.

### Other v2.1.0 strings outside the tips catalog

The same machine-assisted pass also added 27 UI strings for the v2.1.0 quick
wins and loan-delete flows in `lib/core/i18n/app_strings.dart`. They are not
part of `assets/tips/tips_v1.json` and are not covered by the catalog quality
gate, but they carry the same status: usable drafts pending native review.

- **Savings-rate card (5 keys):** `savingsRateTitle`, `savingsRateKept`,
  `savingsRateKeptSub`, `savingsRateOver`, `savingsRateOverSub`.
- **Round-up planner (8 keys):** `roundupTitle`, `roundupExplainer`,
  `roundupThisMonth`, `roundupFromExpenses`, `roundupEmpty`,
  `roundupCreateGoal`, `roundupGoalName`, `roundupStepSemantic`.
- **Share monthly summary (14 keys):** `shareSummaryTooltip`,
  `shareSummarySubject`, `shareSummaryHeader`, `shareSummarySpent`,
  `shareSummaryIncome`, `shareSummarySaved`, `shareSummaryOverspent`,
  `shareSummaryTopCategory`, `shareSummaryTopMerchant`,
  `shareSummaryTxCount`, `shareSummaryDayCount`, `shareSummaryFooter`,
  `shareSummaryEmpty`, `shareSummaryFailed`.
- **Loan delete / broken-loan repair:** strings added with the Item 2 commit
  (`a782405`), likewise en/hi/or drafts pending review.

### Guided onboarding strings (roadmap B4 / v2.2.0, `feat/guided-onboarding`)

The 40 `onb*` UI strings used by the first-run wizard in
`lib/features/onboarding/onboarding_screen.dart` were authored in the same
machine-assisted pass; Hindi and Odia are usable drafts pending native review.

- **Step chrome and errors (8 keys):** `onbStepOf`, `onbContinue`, `onbBack`,
  `onbStartTracking`, `onbFinishFailed`, `onbNameRequired`, `onbBudgetInvalid`,
  `onbIncomeInvalid`.
- **Step 1 language and identity (7 keys):** `onbLanguage`, `onbNamaste`,
  `onbWelcome`, `onbYourName`, `onbNameHint`, `onbCurrency`,
  `onbCurrencyInr`.
- **Step 2 money rhythm (8 keys):** `onbRhythmTitle`, `onbRhythmSubtitle`,
  `onbMonthlyIncomeOptional`, `onbIncomeHint`, `onbMonthStartsOn`, `onbDay`,
  `onbDayValue`, `onbFirstDay`.
- **Step 3 first plan and sample data (6 keys):** `onbPlanTitle`,
  `onbPlanSubtitle`, `onbFirstBudgetLabel`, `onbBudgetHint`, `onbDemoTitle`,
  `onbDemoSubtitle`.
- **Step 4 look and feel (11 keys):** `onbStyleTitle`, `onbStyleSubtitle`,
  `onbTheme`, `onbThemeSystem`, `onbThemeLight`, `onbThemeDark`,
  `onbAmoledTitle`, `onbAmoledSubtitle`, `onbPrivacyTitle`,
  `onbPrivacySubtitle`, `onbAccentLabel`.

Notes for reviewers:

- The English uses a warm, non-shaming register ("One small plan", "Your money
  rhythm"); keep Hindi/Odia equally gentle and informal-respectful.
- Currency label `₹  INR (Rupee)` is intentionally explicit; confirm whether
  local readers prefer the short form.
- `onbBudgetInvalid` and `onbIncomeInvalid` are short inline field errors, not
  shaming copy.
- `onbDay` / `onbDayValue` / `onbFirstDay` sit next to a 1–31 slider; keep
  "Day" consistent with the month-start wording on Home.

### Spending forecast strings (roadmap B1 / v2.2.0, `feat/spend-forecast`)

The 6 `forecast*` UI strings used by the Home hero estimate and its breakdown
section were authored in the same machine-assisted pass; Hindi and Odia are
usable drafts pending native review. English text keeps the word "estimate"
and the "≈" sign so the figure is never presented as fact.

- `forecastAtPace` (`{amount}`), `forecastBasis` (`{days}`),
  `forecastSemantic` (`{amount}`, `{days}`), `forecastSheetTitle`,
  `forecastSheetExplain`, `forecastSheetRow` (`{elapsed}`, `{total}`).

Notes for reviewers:

- "At this pace" is a gentle, factual phrase - keep it free of judgement and
  avoid words that sound like a warning or a promise.
- `forecastSheetExplain` contains the formula in words (spending so far ÷ days
  elapsed × days in the month) and must keep the "only an estimate" caveat.
- Keep the "≈" sign in `forecastAtPace` so the number is visibly approximate.

A parity test (`test/spend_forecast_test.dart`) ensures every forecast key
exists in English, Hindi and Odia and does not fall back to a key name; it does
not and cannot judge translation quality.

### Month recap strings (roadmap B2 / v2.2.0, `feat/month-recap`)

The 6 `recap*` UI strings used by the Home "What changed this month" card were
authored in the same machine-assisted pass; Hindi and Odia are usable drafts
pending native review.

- `recapTitle`, `recapBasis` (`{days}`), `recapMore` (`{amount}`),
  `recapLess` (`{amount}`), `recapUncategorised`, `recapSemanticRow` (`{name}`,
  `{change}`).

Notes for reviewers:

- Tone must stay factual and non-judgemental: "more" and "less" describe the
  comparison, not good/bad spending. Do not add warning or scolding words.
- `recapSemanticRow` combines a category name with `recapMore`/`recapLess`,
  e.g. "Food: ₹1,200 more than the same days last month". Check word order and
  the comparison phrase ("same days last month") read naturally in both
  languages and still make sense when the amount is masked as `₹••••`.
- `recapUncategorised` is the fallback label for spend without a category; it
  should match the wording already used elsewhere for uncategorised spend.

A parity test (`test/month_recap_test.dart`) ensures every recap key exists in
English, Hindi and Odia, substitutes its placeholders and contains no shaming
words in English; it does not and cannot judge translation quality.

A parity test (`test/roadmap_strings_test.dart`) ensures every new key exists
in English, Hindi and Odia and does not fall back to a key name; it does not
and cannot judge translation quality.

### Bill calendar strings (roadmap B3 / v2.2.0, `feat/bill-calendar`)

The 15 `bill*` UI strings used by the read-only bill calendar screen and its
entry points were authored in the same machine-assisted pass; Hindi and Odia
are usable drafts pending native review.

- `billCalendarTitle`, `billCalendarIntro`, `billCalendarPrevMonth`,
  `billCalendarNextMonth`, `billCalendarToday` (`{date}`), `billCalendarOn`
  (`{date}`), `billCalendarNothingOnDay`, `billCalendarEmptyMonth`,
  `billCalendarLoadFailed`, `billKindEmi`, `billKindCard`,
  `billKindReminder`, `billOverdue`, `billDayHas` (`{n}`), `billDayNone`.

Notes for reviewers:

- "EMI" stays in Latin script in Hindi/Odia, matching the rest of the app;
  check whether a short gloss helps first-time readers.
- `billDayHas` and `billDayNone` are spoken after the date in a day-cell label
  ("21 Dec 2026: 3 due" / "21 Dec 2026: nothing due"); check the colon pause
  and word order read naturally.
- `billCalendarOn` is the selected-day heading for past/future dates
  ("Due 20 Dec 2026"); `billCalendarToday` is used when the selected day is
  today.
- "Overdue" is factual, not scolding; keep the registered form consistent
  with the existing overdue wording on the Reminders screen.
- Grid weekday and date names come from the shared `AppDate` formatter and
  remain English until B5; do not add duplicate date tables for this screen.

A parity test (`test/bill_calendar_test.dart`) ensures every bill-calendar key
exists in English, Hindi and Odia, substitutes its placeholders and contains
no leftover key names; it does not and cannot judge translation quality.

### UPI autopay / mandate tracker strings (roadmap B6 / v2.2.0, `feat/upi-mandate-tracker`)

The 48 `upi*` UI strings used by the mandate tracker screen, editor sheet and
Settings entry were authored in the same machine-assisted pass; Hindi and Odia
are usable drafts pending native review.

- `upiMandatesTitle`, `upiMandatesSettingsSubtitle`, `upiMandatesIntro`,
  `upiMandatesAdd`, `upiMandatesSuggestionsTitle` (`{n}`),
  `upiMandatesSuggestionsHint`, `upiTrack`, `upiFromStatement`,
  `upiMandatesSummaryActive`, `upiMandatesSummaryMonthly`,
  `upiMandatesSummaryNext`, `upiMandatesNoneScheduled`,
  `upiMandatesNextOn` (`{date}`), `upiMandatesPausedLabel`,
  `upiMandatesActiveSection`, `upiMandatesPausedSection`,
  `upiMandatesEmptyTitle`, `upiMandatesEmptyMessage`,
  `upiMandatesLoadFailed`, `upiMandatesPause`, `upiMandatesResume`,
  `upiMandatesEdit`, `upiMandatesFrequencyMonthly`,
  `upiMandatesFrequencyQuarterly`, `upiMandatesFrequencyHalfYearly`,
  `upiMandatesFrequencyYearly`, `upiMandatesEditorNew`,
  `upiMandatesEditorEdit`, `upiMandatesMerchantLabel`,
  `upiMandatesMerchantHint`, `upiMandatesAmountLabel`,
  `upiMandatesFrequencyLabel`, `upiMandatesAnchorLabel`,
  `upiMandatesActiveSwitch`, `upiMandatesActiveOn`, `upiMandatesActiveOff`,
  `upiMandatesNoteLabel`, `upiMandatesNoteHint`,
  `upiMandatesMerchantRequired`, `upiMandatesSaveFailed`,
  `upiMandatesSaved`, `upiMandatesUpdated`, `upiMandatesDeleted`,
  `upiMandatesPausedToast`, `upiMandatesResumedToast`,
  `upiSuggestionDismissed`, `upiMandatesDeleteConfirmTitle`,
  `upiMandatesDeleteConfirmBody`.

Notes for reviewers:

- "UPI", "EMI", "NACH" and "ECS" style financial acronyms are kept in Latin
  script, matching the rest of the app; check whether the surrounding wording
  makes them clear to first-time readers.
- `upiMandatesSuggestionsTitle` is a section heading with a count
  ("From your statements (3)"); check the word order and bracket style read
  naturally as a heading.
- `upiMandatesIntro` explains that suggestions come only from explicit autopay
  words and nothing is tracked until the user chooses; keep that privacy
  promise and the non-judgemental tone intact.
- `upiMandatesDeleteConfirmBody` clarifies that imported statements are not
  changed; check the reassurance is clear.
- "Track" / "Dismiss" / "Pause" / "Resume" / "Edit" buttons are read with
  the merchant name after them in TalkBack ("Pause Airtel"); make sure the
  short verb forms sound natural when followed by a name.
- Date values come from the shared `AppDate` formatter and the anchor picker
  uses the platform date picker; both may remain English until B5.

A parity test (`test/upi_mandate_test.dart`) ensures every `upi*` key exists
in English, Hindi and Odia, substitutes its placeholders and contains no
leftover key names; it does not and cannot judge translation quality.

### Weekly round-up reminder strings (roadmap B7 / v2.2.0)

The 7 `roundupReminder*` UI strings used by the Goals round-up reminder
switch and its Android notification were authored in the same
machine-assisted pass; Hindi and Odia are usable drafts pending native review.

- `roundupReminderTitle`, `roundupReminderSubtitle`,
  `roundupReminderDenied`, `roundupReminderNotificationTitle`,
  `roundupReminderNotificationBody` (`{amount}`),
  `roundupReminderChannelName`, `roundupReminderChannelDesc`.

Notes for reviewers:

- `roundupReminderNotificationBody` is "Set aside {amount} this week" with the
  amount formatted as `₹11` (or masked as `₹••••` in privacy mode); check the
  word order and verb choice sound natural for a short notification line.
- `roundupReminderSubtitle` explains the Monday morning prompt and that it is
  about spare change; keep the tone factual and optional, with no pressure.
- `roundupReminderDenied` is shown in a snackbar when notification permission
  is not granted; it should read as a helpful next step, not a scolding.
- "Round-up" is kept as a transliterated loanword in Hindi/Odia, matching the
  existing planner strings (`roundupTitle`, `roundupGoalName`, etc.).

A parity test (`test/localization_core_test.dart`) verifies all seven keys
exist in English, Hindi and Odia with matching placeholders.

### Settings & Profile localisation strings (roadmap B5 phase 1 / v2.2.0, `feat/localisation-settings-profile`)

The first B5 slice localises the Settings screen, the Profile page and all
its sheets/dialogs, the app-lock and block-screenshots settings tiles and the
startup error screen. That added **128 new English keys** and **backfilled 12
previously missing Hindi/Odia entries** (140 hi/or entries in total), bringing
`lib/core/i18n/app_strings.dart` to **572 keys** with full en/hi/or parity.
All Hindi and Odia entries are machine-assisted drafts pending native review.

New keys by surface:

- **Appearance, theme & accent:** `setAppearanceTitle`, `themeSystem`,
  `themeLight`, `themeDark`, `amoledBlack`, `amoledSubtitle`, `accent`,
  `accentOption` (`{n}`, `{name}`), `accentIndigo`, `accentEmerald`,
  `accentOcean`, `accentSunrise`, `accentRose`, `accentViolet`.
- **Settings home widget, privacy & wealth:** `homeWidgetTitle`,
  `homeWidgetSubtitle`, `privacySecuritySection`, `privacyModeSubtitle`,
  `privacyPolicyTitle`, `privacyPolicySubtitle`, `wealthTitle` (existing),
  `netWorthTrackerTitle`, `netWorthTrackerSubtitle`, `splitBillsTitle`,
  `splitBillsSubtitle`, `taxSaverTitle`, `taxSaverSubtitle`.
- **Settings automation:** `automationSection`, `smsImportTitle`,
  `smsCaptureTitle`, `smsImportSubtitle`, `smsCaptureSubtitle`,
  `gstScannerTitle`, `gstScannerSubtitle`, `recurringBillDetectionTitle`,
  `recurringBillDetectionSubtitle`, `subscriptionAuditSettingsSubtitle`,
  `autoScanOnOpenTitle`, `autoScanOnOpenSubtitle`,
  `backgroundSmsCaptureTitle`, `backgroundSmsCaptureSubtitle`,
  `backgroundSmsPermissionRequired`.
- **Settings data & about:** `dataSectionTitle`, `demoDataTitle`,
  `demoDataSubtitle`, `exportCsvPdfTitle`, `exportCsvPdfSubtitle`,
  `documentImportTitle`, `documentImportSubtitle`, `backupSyncTitle`,
  `backupSyncSubtitle`, `encryptedBackupTitle`, `encryptedBackupSubtitle`,
  `importCsvSubtitle`, `importPdfSubtitle`, `demoLoadedToast`,
  `demoRemovedToast`, `widgetPinConfirm`, `widgetPinPicker`,
  `aboutOfflineBlurb`, `aboutAppLabel`, `aboutFlavorLabel`,
  `aboutVersionLabel`, `aboutPackageLabel`, `aboutSigningCertLabel`,
  `copyBuildInfo`, `buildInfoCopied`, `checkForUpdates`,
  `couldNotOpenBrowser` (`{url}`).
- **Security settings tiles:** `appLockPinRequired`,
  `appLockPinBiometricOn`, `appLockPinOn`, `blockScreenshotsTitle`,
  `blockScreenshotsSubtitle`.
- **Profile form, avatar & health/streaks:** `photoUpdated`,
  `photoRemoved`, `profileSaved`, `personalProfileTitle`,
  `nameRequiredLabel`, `nameHint`, `nameRequiredError`, `nicknameHint`,
  `taglineHint`, `enterValidAmount`, `choosePhoto`, `chooseEmoji`,
  `chooseColour`, `chooseEmojiTitle`, `chooseColourTitle`,
  `yourNamePlaceholder`, `youFallback`, `healthShort`,
  `financialHealthScore`, `healthExcellent`, `healthGood`, `healthSetUp`,
  `weekWarrior`, `monthlyMaster`, `currencyInr`, `currencyUsd`.
- **Preferences, notifications & data actions:** `themeAndAccent`,
  `privacyTitle`, `manageRemindersAlerts`, `enabledBiometricPin`,
  `disabledLabel`, `amountsHidden`, `amountsVisible`, `backupRestoreTitle`,
  `backupRestoreSubtitle`, `remindersTitle`, `remindersSubtitle`,
  `overdueAlertsTitle`, `overdueAlertsSubtitle`,
  `milestoneCelebrationsTitle`, `milestoneCelebrationsSubtitle`,
  `exportDataSubtitle`, `importDataSubtitle`, `deleteAllDataSubtitle`,
  `deleteAllDataDetailedBody`, `importCsvSheetSubtitle`,
  `importPdfSheetSubtitle`, `allDataDeleted`, `deleteAllFailed` (`{error}`).
- **Labels & startup:** `settingsTitle`, `languageEnglish`,
  `languageHindi`, `languageOdia`, `startupErrorTitle`, `startupErrorBody`.

Existing English keys reused by these screens include `profileTitle`,
`unsavedChanges` / `stay` / `leaveAnyway`, `chooseFromGallery`, `takePhoto`,
`removePhoto`, `clearEmoji`, `nickname`, `tagline`, `riskProfile`, `currency`,
`incomeDay`, `moneyProfile`, `insights`, `streaksBadges`, `preferences`,
`language`, `theme`, `appLock`, `privacyMode`, `notifications`, `exportData`,
`importData`, `backupNow`, `deleteAllData`, `wealthTitle`, and the shared
`cancel` / `save` / `deleteEverything` / `importCsv` / `importPdf` /
`deleteAll` actions.

Backfilled existing English keys (previously absent in hi/or): `appName`,
`importSubtitle`, `deleteAll`, `deleteAllSubtitle`, `deleteEverythingTitle`,
`deleteEverythingBody`, `cancel`, `editProfile`, `name`, `monthlyIncome`,
`monthStarts`, `profileIncome` (`{amount}`, `{day}`).

New or changed placeholders: `accentOption` (`{n}`, `{name}`),
`profileIncome` (`{amount}`, `{day}`), `currentStreak`, `longestStreak`,
`totalActiveDays` (`{days}`), `deleteAllFailed` (`{error}`),
`couldNotOpenBrowser` (`{url}`).

Notes for reviewers:

- Keep `PIN`, `UPI`, `SMS`, `GST`, `CSV`, `PDF`, `AMOLED` and currency codes
  consistent with the rest of the app; check whether `AMOLED` reads naturally
  or needs a short gloss.
- Settings and Profile strings appear in long list tiles; check Hindi/Odia
  wording stays concise enough for 360 dp width at 200% font (tiles wrap, but
  very long phrases make scanning harder).
- `startupErrorTitle` / `startupErrorBody` are a data-safety message ("your
  data is still safe; nothing was deleted; retry; reinstall only after
  exporting a backup from a working build"). Preserve that reassurance and
  the exact sequence of instructions.
- `deleteEverythingBody` vs `deleteAllDataDetailedBody` are two delete
  confirmations (Settings vs Profile); check both clearly say the action is
  permanent and cannot be undone, and that the Profile version still mentions
  creating a backup first.
- `aboutOfflineBlurb` is a privacy statement (no ads/tracking; records stay in
  app-private storage unless explicitly exported or synced). Keep the meaning
  intact.
- `appName` (`Dhan Diary`), language autonyms (`English`, `हिन्दी`, `ଓଡ଼ିଆ`)
  and currency codes (`INR (₹)`, `USD ($)`) intentionally stay the same across
  languages; the parity test exempts them from the "must differ from English"
  rule.
- The startup error screen, app-lock / block-screenshots tiles and accent
  swatches now have localized labels; deeper app-lock manager / PIN sheets and
  `AppDate` month/weekday names are **not** part of this phase and remain
  English.

A parity test (`test/localization_core_test.dart`) ensures all English keys
(currently 611 after phase 2) exist in Hindi and Odia with matching
placeholders, checks representative translations, exercises `format` /
`accentName`, and renders SettingsScreen (Hindi) and ProfilePage (Odia); it
does not and cannot judge translation quality.

### App-lock manager, PIN sheets and lock-screen strings (roadmap B5 phase 2 / v2.2.0, `feat/localisation-settings-profile`)

The second B5 slice localises the app-lock manager and PIN setup / change /
disable sheets, the full-screen lock screen (including the forgot-PIN reset
panel, lockout countdown and error strings) and adds localized TalkBack labels
to the icon-only PIN keypad buttons. That added **39 new English keys**,
taking `lib/core/i18n/app_strings.dart` to **611 keys** with full en/hi/or
parity. The existing Odia `appLock` label was also harmonised from `ଏପପ୍ ଲକ୍`
to `ଆପ୍ ଲକ୍` so it matches the rest of the Odia copy on the same sheet. All
Hindi and Odia entries are machine-assisted drafts pending native review.

New keys by surface:

- **App-lock manager sheet & toasts (11):** `appLockSetupOnToast`,
  `appLockPinUpdatedToast`, `appLockTurnedOffToast`,
  `appLockManagerSubtitle` (locks after 30s/background/fresh start),
  `appLockBiometricUnlock`, `appLockBiometricSubtitle` (fingerprint or face
  with PIN fallback), `appLockChangePin`, `appLockLockNow`, `appLockTurnOff`,
  `appLockManagerFooter` (salted hash in Android Keystore-backed storage;
  cannot be recovered), `appLockBiometricCancelled`.
- **PIN setup / change / disable sheets (16):** `appLockEnableBiometric`
  (also used as the biometric prompt reason), `appLockSetupBiometricSubtitle`,
  `appLockCurrentPinTitle`, `appLockCreatePinTitle`,
  `appLockChooseNewPinTitle`, `appLockConfirmPinTitle`,
  `appLockConfirmNewPinTitle`, `appLockDisablePrompt`, `appLockCurrentPrompt`,
  `appLockCreatePrompt`, `appLockChooseNewPrompt`, `appLockConfirmPrompt`,
  `appLockWrongPin`, `appLockPinMismatch`, `appLockSavePinFailed`,
  `appLockSetupFooter` (forgot-PIN erases data; set up encrypted backup).
- **Lock screen (11):** `lockBiometricIncomplete`, `lockTooManyAttempts`
  (`{s}`), `lockTryAgainIn` (`{s}`), `lockWelcomeBack`, `lockEnterPin`,
  `lockForgotPin`, `lockResetTitle`, `lockResetBody` (two paragraphs separated
  by a blank line), `lockResetErase`, `lockResetBack`, `lockResetFailed`
  (`{error}`).
- **PIN keypad accessibility (1):** `pinBackspace` (semantic label for the
  backspace icon; the fingerprint key reuses `appLockBiometricUnlock`).

Notes for reviewers:

- `appLockWrongPin` is shared by the setup/change/disable sheet and the lock
  screen (it replaces the duplicate English "Wrong PIN. Try again.").
- `lockTooManyAttempts` and `lockTryAgainIn` interpolate a live countdown
  number followed by "s"; check that the number + unit reads naturally in
  Hindi/Odia and that the countdown does not make the sentence wrap awkwardly
  at 360 dp / 200% text.
- `lockResetBody` is the most safety-sensitive copy in this slice: it says the
  PIN protects an Android-held encryption key, cannot be recovered, the only
  way back in is erasing every transaction/account/setting on the phone, and
  an encrypted backup needs its passphrase after re-setup. Preserve both
  paragraphs, the blank-line separation and the exact warning.
- `appLockManagerFooter` and `appLockSetupFooter` mention Android Keystore,
  salted hash, recovery limits and setting up an encrypted backup. Check
  technical terms stay clear and the security promise is not weakened.
- `appLockConfirmPinTitle` / `appLockConfirmNewPinTitle` are "re-enter the PIN"
  confirmation steps, not a yes/no confirmation; make sure the imperative
  phrasing reads naturally next to the PIN dots.
- Keep `PIN`, `Android`, `Keystore` and `4-digit` / `4-अंकों` / `4-ଅଙ୍କର`
  usage consistent with the rest of the app; check whether `Keystore` needs a
  transliteration or gloss.

A parity test (`test/localization_core_test.dart`) ensures all 611 English
keys exist in Hindi and Odia with matching placeholders, checks representative
security translations, renders LockScreen (Hindi) and the app-lock manager
sheet (Odia), verifies localized PIN keypad semantics, and checks the
placeholder-bearing countdown/reset strings; it does not and cannot judge
translation quality.

## Known risk areas for reviewers

1. **Financial terms** — EMI, SIP, UPI, OTP, FD, RD, TDS, ITR, KYC, PIN and
   "DICGC"/"RBI" are often kept in Latin script in Hindi/Odia. Check whether a
   local reader would prefer Devanagari/Odia script or a short gloss.
2. **Regulator / legal / numeric facts** — 12 tips carry `verify_by`
   (`2027-03-31`) and are excluded from the default rotation pool until both
   the fact and its translation are re-checked: `debt13`, `cc12`, `inv13`,
   `gold12`, `upi11`, `ins11`, `ins12`, `tax11`, `tax12`, `fact09`, `fact10`,
   `sal11`. Re-verify the English fact first, then the translations.
3. **Odisha-specific words** — `odisha_india` tips mention *haat*, Raja,
   Raja-Rath Yatra season etc. A native Odia speaker should confirm tone and
   spelling (ଓଡ଼ିଆ with the dot below ଡ଼).
4. **Formality register** — Hindi uses respectful "आप" form; Odia uses the
   standard respectful form. Check it stays consistent and non-judgmental.
5. **Length** — Hindi/Odia are capped at 140 characters so 360 dp at 200% font
   fits the fixed-height card; a native rewrite must stay under that cap.
6. **Action labels** — button labels are capped at 32 characters; keep short
   verbs in the imperative.

## Review checklist (per string)

- [ ] Meaning matches the English source, including its gentle, non-shaming
      tone.
- [ ] Natural grammar and spelling in the target script.
- [ ] Financial terms are clear to a first-time user.
- [ ] Length caps respected (tip ≤ 140 chars, action label ≤ 32 chars).
- [ ] For `verify_by` tips: the underlying fact is re-checked and the date
      advanced.

## How to record a review

1. Edit `assets/tips/tips_v1.json` with the reviewed text (never leave empty
   strings; keep all three languages).
2. Update this document: change the affected row(s) or add a line under
   "Reviewer log" with the reviewer, date, locale and ids reviewed.
3. Run `flutter test test/tips_catalog_test.dart` and `flutter analyze`.
4. If Odia/Hindi text was reviewed and the English is unchanged, no
   `verify_by` flag is needed; `verify_by` only tracks factual re-verification
   of numeric/legal content.

## Reviewer log

| Date | Locale | Scope | Reviewer | Notes |
| --- | --- | --- | --- | --- |
| 2026-12-19 | `hi`, `or` | All 252 tips, categories, action labels, 22 UI strings | AI (machine-assisted) | Initial draft; **not native-reviewed** |
| 2026-12-20 | `hi`, `or` | 27 quick-win UI strings (savings rate, round-up, share summary) + loan-delete strings | AI (machine-assisted) | Draft; **not native-reviewed**; key parity tested, quality not judged |
| 2026-12-20 | `hi`, `or` | 40 guided-onboarding `onb*` UI strings (B4) | AI (machine-assisted) | Draft; **not native-reviewed**; key parity tested by `test/onboarding_screen_test.dart`, quality not judged |
| 2026-12-20 | `hi`, `or` | 6 spending-forecast `forecast*` UI strings (B1) | AI (machine-assisted) | Draft; **not native-reviewed**; key parity tested by `test/spend_forecast_test.dart`, quality not judged |
| 2026-12-21 | `hi`, `or` | 6 month-recap `recap*` UI strings (B2) | AI (machine-assisted) | Draft; **not native-reviewed**; key parity tested by `test/month_recap_test.dart`, quality not judged |
| 2026-12-21 | `hi`, `or` | 15 bill-calendar `bill*` UI strings (B3) | AI (machine-assisted) | Draft; **not native-reviewed**; key parity tested by `test/bill_calendar_test.dart`, quality not judged |
| 2026-12-22 | `hi`, `or` | 48 UPI mandate-tracker `upi*` UI strings (B6) | AI (machine-assisted) | Draft; **not native-reviewed**; key parity tested by `test/upi_mandate_test.dart`, quality not judged |
| 2026-12-23 | `hi`, `or` | 128 new Settings/Profile/security/startup keys + 12 backfilled entries (B5 phase 1; 140 hi/or entries) | AI (machine-assisted) | Draft; **not native-reviewed**; key parity and localized renders tested by `test/localization_core_test.dart`, quality not judged |
| 2026-12-23 | `hi`, `or` | 39 new app-lock manager / PIN sheet / lock-screen / keypad keys (B5 phase 2) + Odia `appLock` spelling harmonised | AI (machine-assisted) | Draft; **not native-reviewed**; key parity, localized lock-screen/manager renders and PIN keypad semantics tested by `test/localization_core_test.dart`, quality not judged |
| 2026-12-23 | `hi`, `or` | 3 new `homeHeader*` mini-stat row keys + 20 reused existing keys (B5 phase 4) | AI (machine-assisted) | Draft; **not native-reviewed**; key parity and localized renders tested by `test/localization_core_test.dart`, quality not judged |
| 2026-12-24 | `hi`, `or` | 103 new feature-screen keys: 34 for Goals/Budgets/Net worth/Cards + 58 for Loans sheets + 11 Reports/Transactions export/transaction labels | AI (machine-assisted) | Draft; **not native-reviewed**; key parity and placeholders checked, feature widget tests pass, quality not judged |
| 2026-12-24 | `hi`, `or` | 31 localised date-formatting keys: 12 short months, 12 long months, 7 weekdays (B5 phase 6) | AI (machine-assisted) | Draft; **not native-reviewed**; `AppDate` reads active app language, key parity and localised date tests pass, quality not judged |
| 2026-12-24 | `hi`, `or` | 85 new Reminders keys: list/calendar/health/guide/editor copy, kind and repeat labels, due/lead/time labels, notification channel/actions (B5 phase 7) | AI (machine-assisted) | Draft; **not native-reviewed**; `ReminderMath` follows the active app language, key parity and localized reminder renders tested, quality not judged |

## B5 Phase 3 — Quick Entry
- Localised Quick Entry sheet in en/hi/or (title, segments, pinned bar, steps, empty states, success state, snackbars, semantic labels).
- Machine-assisted translation drafts pending native speaker review.

## B5 Phase 4 — Home Screen
- Localised Home screen in en/hi/or (greeting, forecast sheet, recap card, upNext tools strip, safe-to-spend breakdown, upcoming bills strip, all icon tooltips).
- Reused 20 existing keys; added 3 new `homeHeader*` keys for mini-stat row labels.
- Machine-assisted translation drafts pending native speaker review.

## B5 Phase 5 - Goals, Net Worth, Budgets and Cards (plus pending Loans/Reports/Transactions)

The remaining feature screens were localised in en/hi/or using existing keys
where possible and adding **103 new English keys**, each with Hindi and Odia
machine-assisted drafts pending native review. `lib/core/i18n/app_strings.dart`
now has 738 keys in all three languages.

- **Goals (12 new keys):** `navGoals`, `goalNew`, `goalCreateCustom`,
  `goalCreate`, `goalNice`, `goalWhatSaving`, `goalByWhen`, `goalSetFirst`,
  `goalSetFirstMsg`, `goalStartTemplate`, `next`, `addMoney`. Reused `cancel`,
  `onbBack`, `goalReview`, `goalAddMoney`, `goalWithdraw`, and the existing
  `goal*` status/detail keys. `goalCreate` is the wizard's final action
  ("Create goal"), distinct from `goalCreateCustom` ("Create a custom goal").
- **Budgets (11 new keys):** `budgetsSectionHeader`, `addEnvelope`,
  `noEnvelopesYet`, `setMonthlyBudget`, `aCapForEverythingYouSpend`,
  `addAnEnvelope`, `capOneCategory`, `rollOverUnusedBudget`,
  `rollOverUnusedBudgetSubtitle`, `overallMonthlyBudget`,
  `budgetEnvelopeHint`. Reused `navBudgets`.
- **Net worth (4 new keys):** `liabilities`, `nothingToShowYet`,
  `nothingToShowYetMsg`, `done`. Reused `netWorthTitle`, `netWorthCustomise`,
  `netWorthLiquid`, `netWorthTotal`, `netWorthCustom`.
- **Cards (7 new keys):** `navCards`, `couldNotLoadCard`, `cardNotFound`,
  `cardDeleted`, `thisCycle`, `pastStatements`, `payBill`.
- **Loans sheets/detail (58 new keys):** `markPaid`, `howCalculated`,
  `addToReminder`, `calculate`, `costSummary`, `principal`,
  `totalEmiPayments`, `totalInterest`, `totalCostOfCredit`, `aprInclCharges`,
  `irrAnnualised`, `nominalAprX12`, `equivalentReducingRate`,
  `scanSanctionLetter`, `scanSanctionLetterHint`, `lenderName`,
  `lenderNameHint`, `loanType`, `loanTypeHome`..`loanTypeOther`, `loanAmount`,
  `originalPrincipal`, `interestRate`, `interestRateSuffix`, `tenure`,
  `tenureSuffix`, `rateKindReducing`, `rateKindFlat`, `emiDueDay`,
  `payFromAccount`, `payFromAccountHelper`, `noAccount`, `monthlyEmi`,
  `totalInterestLabel`, `effectiveRateLabel`, `reducingBalance`,
  `chargesAndFees`, `processingFee`, `processingFeeHelper`, `gstOnCharges`,
  `gstOnChargesHelper`, `foreclosureCharge`, `foreclosureChargeHelper`,
  `minPrepayment`, `minPrepaymentHelper`, `saveLoan`, `addLoan`,
  `netDisbursed`, `upfrontCharges`, `amortizationSchedule`,
  `prepaymentHistory`, `outstanding`, `paidCount`.
- **Reports / Transactions export & list labels (11 new keys, backfilled in
  hi/or):** `transactionsTitle`, `loadMore`, `monthly`, `yearly`, `allYears`,
  `pdf`, `csv`, `range`, `exportMonth`, `exportYear`, `exportEverything`.
  `pdf` and `csv` stay `PDF` / `CSV` in all three languages and are listed in
  `sameAcrossLanguages` in `test/localization_core_test.dart`.

Notes for reviewers:

- Budget envelope copy should stay non-shaming ("cap", "track against a
  limit", "unused budget can roll over"); keep the word for "envelope"
  consistent across the header, empty state, editor sheet and hint.
- `goalSetFirstMsg` is a two-sentence explanation of how a goal becomes a
  monthly amount; check the sentence flow and the word for "set aside".
- `nothingToShowYetMsg` tells the user to add a fixed deposit, stock or
  property in Assets; keep "FD"/"stock"/"property" clear to first-time users.
- `rollOverUnusedBudget` and `rollOverUnusedBudgetSubtitle` sit on a switch
  (title + supporting line); check the title stays short enough to scan.
- Loans finance terms (`APR`, `IRR`, `EMI`, `GST`, `FD`, `NACH`-style
  acronyms and rate labels) are kept in Latin script where the English does;
  check they are understandable with the surrounding Hindi/Odia wording.
- `csv` / `pdf` are intentionally identical to English (format acronyms).

A parity test (`test/localization_core_test.dart`) ensures every English key
exists in Hindi and Odia with matching placeholders; feature widget tests
(`test/goals_test.dart`, `test/budgets_screen_test.dart`,
`test/net_worth_screen_test.dart`, `test/cards_screen_test.dart`,
`test/assets_hub_test.dart`) verify the English UI renders and interacts; they
do not and cannot judge Hindi/Odia translation quality.

## B5 Phase 6 - Localised `AppDate` month and weekday names

`lib/core/formatting/app_date.dart` now formats dates in the active app
language. `AppStrings.delegate.load` updates `AppStrings.currentLanguageCode`,
and `AppDate.monthsShort`, `monthsLong` and `weekdaysShort` read the 31 new
en/hi/or keys (`monthShortJan`..`monthShortDec`, `monthLongJan`..`monthLongDec`,
`weekdayMon`..`weekdaySun`), bringing `lib/core/i18n/app_strings.dart` to 769
keys at full parity. `fmtDate`, `fmtDateShort`, `fmtMonthYear`, `fmtWeekday`
and every screen/chart/bill-calendar label built from them now follow the
in-app language; English remains the default when no localised locale is
loaded.

Notes for reviewers:

- Short month names are abbreviations, not errors: Hindi `जन`/`फ़र`/... and
  Odia `ଜାନୁ`/`ଫେବୃ`/...; check they are recognizable on the chart axis and
  transaction date chips at 360 dp. Full names (`monthLong*`) are used in
  month/year headings, bill calendar titles and report summaries.
- Weekday names are Monday-first (`weekdayMon`..`weekdaySun`) because the bill
  calendar and reminders month grid start on Monday. Keep the short forms
  consistent with `reminders_screen.dart` and `bill_calendar_screen.dart`.
- `AppDate` is also used in non-widget code (reports export, provider-built
  labels); these follow the last locale loaded by the app. CSV/PDF export
  month names will therefore be in the active language.
- The English parser in `natural_query.dart` still accepts English month words
  only; localised month names are output labels, not input keywords yet.

Tests: `test/app_date_test.dart` checks English, Hindi and Odia formatting;
`test/localization_core_test.dart` checks that the delegate drives `AppDate`
and restores English when the locale returns to `en`; the parity test covers
all keys.

## B5 Phase 7 - Reminders (list, editor, labels, notifications)

Reminders now follow the active app language across `reminders_screen.dart`,
`reminder_editor_sheet.dart`, `reminder_ui.dart`, `reminder_math.dart` and
`reminder_notifications.dart`: app bar title and tooltips, list/calendar
toggle, More menu, empty states, urgency sections (Overdue / Today / Next 7
days / Later / Paused / Done), snooze label, mark-paid/done tooltip, Undo
snackbars, month-calendar day header and empty-day copy, notification-health
banners and the "Keep reminders reliable" guide, editor title/fields/
validation/kind dropdown, lead-time and repeat chips, active/muted hints,
save/test/delete buttons and toasts, kind and repeat labels, due/overdue/lead
labels, am/pm suffixes, and the notification channel name, description,
actions and test body.

85 new en/hi/or keys were added, taking `lib/core/i18n/app_strings.dart` to
854 keys at full parity. Existing keys reused (no new code needed beyond
adding their getters): `saveChanges`, `delete`, `undo`, `today`, `done`,
`markPaid`, `loanOverdue`, `loanType`, `monthly`, `netWorthCustom`,
`billKindEmi`, `upiMandatesPausedSection`, `loanDueToday`, `billCalendarOn`,
`billCalendarToday`, `billCalendarNothingOnDay`, `billCalendarPrevMonth`,
`billCalendarNextMonth`, `upiMandatesAmountLabel` and `remindersTitle`
(getter added; key already existed).

New keys:

- **List, calendar, banners and guide (41 keys):** `reminderShowList`,
  `reminderShowCalendar`, `reminderMore`, `reminderNew`, `reminderLoadFailed`,
  `reminderEmptyTitle`, `reminderEmptyMessage`, `reminderAdd`,
  `reminderNoneTitle`, `reminderNoneMessage`, `reminderNext7Days`,
  `reminderLater`, `reminderSnoozedUntil`, `reminderReopen`,
  `reminderMarkPaidDone`, `reminderMarkedDone`, `reminderMarkedPaidNext`,
  `reminderNotificationsOffTitle`, `reminderNotificationsOffBody`,
  `reminderNotificationsOffSettings`, `reminderExactAlarmTitle`,
  `reminderExactAlarmBody`, `reminderExactAlarmSettings`, `reminderEnable`,
  `reminderAllow`, `reminderGuideTitle`, `reminderGuideIntro`,
  `reminderTipAllowNotifications`, `reminderTipAllowNotificationsBody`,
  `reminderTipAllowAlarms`, `reminderTipAllowAlarmsBody`,
  `reminderTipBattery`, `reminderTipBatteryBody`, `reminderGuideBrands`,
  `reminderTipXiaomiTitle`, `reminderTipXiaomiBody`,
  `reminderTipSamsungTitle`, `reminderTipSamsungBody`,
  `reminderTipOppoTitle`, `reminderTipOppoBody`, `reminderGotIt`.
- **Editor and toasts (21 keys):** `reminderNameRequired`, `reminderUpdated`,
  `reminderAdded`, `reminderDeleted`, `reminderTestSent`, `reminderEdit`,
  `reminderNameLabel`, `reminderNameHint`, `reminderDueDate`,
  `reminderRemindAt`, `reminderRemindMe`, `reminderOnDay`,
  `reminderOneDayBefore`, `reminderDaysBefore`, `reminderRepeat`,
  `reminderUntilPaidHint`, `reminderActive`, `reminderActiveOn`,
  `reminderActiveOff`, `reminderTest`, `reminderAddButton`.
- **Kinds and repeats (11 keys):** `repeatOnce`, `repeatOneTime`,
  `repeatEveryMonth`, `repeatUntilPaid`, `reminderKindCreditCardBill`,
  `reminderKindCardStatement`, `reminderKindRent`, `reminderKindBill`,
  `reminderKindSubscription`, `reminderKindInsurance`, `reminderKindSip`.
- **Due labels, am/pm and notification copy (12 keys):**
  `reminderOverdueByOne`, `reminderOverdueByDays`, `reminderDueTomorrow`,
  `reminderDueInDays`, `reminderDueInOneDay`, `timeAm`, `timePm`,
  `reminderChannelName`, `reminderChannelDesc`, `reminderSnooze1h`,
  `reminderOpen`, `reminderTestLabel`.

Notes for reviewers:

- `reminderDueInDays`, `reminderOverdueByDays` and `reminderDaysBefore` carry
  a `{days}` countdown placeholder; `reminderDueInOneDay` (no placeholder) and
  `reminderOverdueByOne` cover the 1-day cases separately. `{time}` in
  `reminderSnoozedUntil` is filled with the device-formatted time. Check word
  order around the placeholders (for example Hindi "`{days}` दिन में देय"
  and Odia "`{days}` ଦିନରେ ଦେୟ").
- `timeAm` / `timePm` follow the time in `ReminderMath.formatTime` (for
  example "9:05 पूर्वाह्न"); confirm the formal am/pm words are acceptable in
  reminder rows, notification bodies and the editor's "Will notify you at
  {time}" line.
- `reminderSnoozedUntil` puts `{time}` in a frame; check that the rendered
  time (device time format, for example "9:05 am") reads naturally inside it.
- `reminderRemindAt` ("Remind at") and `reminderRemindMe` ("Remind me") are
  distinct: the first labels the time picker, the second heads the lead-time
  chips. Keep both short and clearly different.
- `repeatOneTime` / `repeatEveryMonth` / `repeatUntilPaid` are the short chip
  and row labels (`RepeatKindUi.shortLabel`); `repeatOnce` is the long-form
  label (`RepeatKindUi.label`, not currently shown in the UI). `repeatOnce`
  and `repeatOneTime` should stay distinguishable ("Once" vs "One-time").
- Keep the word for "paid" consistent across `repeatUntilPaid`, `markPaid`,
  `reminderMarkPaidDone` and `reminderUntilPaidHint`.
- `reminderTipXiaomiTitle`, `reminderTipSamsungTitle` and
  `reminderTipOppoTitle` are brand names and intentionally identical to
  English in all three languages (`sameAcrossLanguages` in
  `test/localization_core_test.dart`). The Android Settings paths inside the
  guide (`Settings → Apps → Dhan Diary → ...`) stay in English on purpose so
  they match the phone's Settings labels; check the surrounding Hindi/Odia
  sentence flows around those paths.
- Notification action labels (`markPaid`, `reminderSnooze1h`,
  `reminderOpen`) render as Android compact action buttons; keep them short
  (one or two words). `reminderChannelName` / `reminderChannelDesc` appear in
  Android's system notification settings, so check the name is clear without
  surrounding UI.
- Known limitation: notification channel/action/body strings are composed when
  notifications are scheduled (reminder sync / app launch). Switching language
  in-app affects already-scheduled notifications only after the next sync or
  launch.

Tests: `test/reminder_math_test.dart` covers localized `dueLabel`,
`leadLabel`, `formatTime` and `notificationDueLabel` in Hindi/Odia/English;
`test/reminders_screen_test.dart` checks kind/repeat labels plus localized
Hindi list/editor and Odia calendar/calendar-header renders;
`test/localization_core_test.dart` keeps full key/placeholder parity and marks
the three brand-only guide titles as `sameAcrossLanguages`.

## B5 Phase 9 - Bills, Tax and GST Scanner

Phase 9 localises the remaining "bills & tax tools" slice: Bill Split,
Tax Saver and the GST invoice scanner. This includes the bill-split list,
payer/member editor, shares breakdown, calculation status, tax-saver
summary, headroom indicators, section headers, disclaimer, GST scanner
intro, OCR status, parsed fields, supply types and OCR exception messages.

92 new en/hi/or keys were added, taking `lib/core/i18n/app_strings.dart` to
1013 keys at full parity. Hindi and Odia entries follow the established
glossary (machine-assisted drafts) and are tracked for native review.
Account type names used in the payer picker (`accTypeCash`, etc.) are now
localised and five identical-across-language GST field keys (`gstFieldGstin`,
etc.) were added to the parity whitelist.

Tests: `test/localization_bills_tax_test.dart` verifies formatted-key logic
for phase 9, confirms Hindi/Odia translations differ from English, checks
localized OCR/scan error messages in services, and asserts localized widget
renders for BillSplitScreen (hi), TaxSaverScreen (hi/or) and GstScanScreen (or).
`test/localization_core_test.dart` keeps full parity across all 1013 keys.
