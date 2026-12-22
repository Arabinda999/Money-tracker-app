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
