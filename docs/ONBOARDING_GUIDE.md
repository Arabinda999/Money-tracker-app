# Guided first-run onboarding (roadmap B4)

_Status: built on `feat/guided-onboarding` for v2.2.0. Not yet in a published
release. `flutter analyze` and `flutter test` pass; release-mode phone checks
below are still pending._

When Dhan Diary opens for the first time (no profile row and no
`onboarded` flag), the user now sees a four-step setup wizard instead of
landing on an empty/demo Home. Finishing it writes only **local** data; nothing
leaves the device and no network call is made.

The wizard is implemented in `lib/features/onboarding/onboarding_screen.dart`
and is shown by `_Gate` in `lib/app.dart` until onboarding completes.

## The four steps

| Step | Title (en) | What the user can set | Required? |
| --- | --- | --- | --- |
| 1 of 4 | Namaste 👋 / Welcome to your private money diary. Everything stays on this device. | Language (`English`, `हिन्दी`, `ଓଡ଼ିଆ`), name, currency (default INR) | Name only |
| 2 of 4 | Your money rhythm 📅 | Monthly income, month start day (chips 1/5/10/15/25 + slider 1–31, default 1) | No |
| 3 of 4 | One small plan 💰 | First overall monthly budget, **optional sample data** switch (default **off**) | No |
| 4 of 4 | Make it yours 🎨 | Accent colour, theme (System/Light/Dark), AMOLED black, privacy mode | No |

- **Language applies immediately.** Picking a language chip calls
  `languageControllerProvider.notifier.setLanguage(code)`, which saves
  `language_code`, updates the app locale (so the rest of the wizard
  re-renders in that language) and keeps `ThemeSettings.languageCode` in sync.
  The same controller is used by the Settings language picker, so switching
  language there now updates the app locale too.
- **Back** moves to the previous step (localised tooltip, disabled while
  saving). The progress dots are exposed to TalkBack as a single live region
  label (`Step N of 4`).
- **Style changes are previewed live** on step 4 and can all be changed later
  in Settings.
- **Validation**
  - Empty name on step 1 shows a localised snackbar and stays on step 1. The
    name is trimmed; `_finish` re-checks defensively.
  - A non-empty income or budget that does not parse to a positive amount
    (for example `abc` or `-500`) shows an inline error under the field and
    stays on the step. Editing the field clears the error.
  - Leaving a field empty skips it (income stored as `0`, no budget row
    created).
- **Finish** shows a spinner on the primary button while saving; a failure
  shows a localised snackbar and logs via `debugPrint`. Finishing is
  idempotent on retry: if a profile row already exists it is updated, not
  duplicated.

## What finishing writes (all local)

1. One `profiles` row: `name`, `monthlyIncomeMinor` (int paise, 0 when
   skipped), `incomeDay` (1–31), `currency` (default `INR`). If a profile row
   already exists (retry after partial failure) it is updated in place.
2. Default accounts and categories via `SeedService.seedDefaults()`
   (idempotent, only fills what is missing).
3. If a budget was entered: one active overall budget (`categoryId = null`,
   `isDemo = false`) through `BudgetRepository.upsert`.
4. If the sample-data switch is **on**: the existing demo dataset via
   `DemoDataService.load()`, with every row marked `isDemo = true` and a
   `demo = 1` marker in `prefs`.
5. `onboarded = true` in SharedPreferences, then `bootstrapProvider` is
   invalidated so the app switches to the main shell.

No new Drift tables or columns were added in this item, so there is no schema
migration and no risk to existing data.

### Demo data is explicit opt-in, never the default

The "Add sample data" switch starts **off**. Turning it on seeds the same
marked demo rows the app already used for previews; they can be removed at any
time from Settings without touching real entries.

**Budget conflict rule:** the real overall budget is written *before*
`DemoDataService.load()` runs. `DemoDataService._seedDemoBudgets` now checks
for active non-demo budgets and:

- skips the demo overall budget if an active real overall budget exists;
- skips a demo category envelope if that category already has an active real
  envelope.

This prevents two active budgets for the same target (overall or envelope)
when a user sets a first budget and opts into sample data in the same flow.
Removing demo data later still removes only `isDemo` budgets.

## Privacy

- Works fully offline; no analytics, no sign-in, no upload.
- All values stay in the app-private SQLite database / SharedPreferences.
- The welcome copy states plainly that everything stays on this device.

## Localisation

- Every visible string in the wizard comes from
  `lib/core/i18n/app_strings.dart` (keys `onb*`, 40 keys) in English, Hindi
  and Odia.
- Hindi and Odia `onb*` strings are **machine-assisted drafts pending native
  review**, tracked in `docs/TIPS_TRANSLATION_REVIEW.md`.
- Guarded by tests for missing keys, leftover `{placeholders}` and
  English/hi/or parity (`test/onboarding_screen_test.dart`).

## Accessibility and layout

- **TalkBack:** progress indicator has a live-region label `Step N of 4` and
  the dots are excluded from semantics; accent swatches are labelled
  `Accent colour N` with `button` + `selected` state; back button has a
  localised tooltip; all switches, chips, slider and buttons use standard
  Material semantics.
- **Haptics:** selection click on language chip, sample-data switch and accent
  swatch.
- **Reduce motion:** page transitions and progress-dot animation use
  `AppMotion.maybe` and jump instantly when animations are disabled.
- **360 dp / 200% font:** `theme` segmented control is horizontally scrollable
  and the currency dropdown expands to fit; each step body is a `ListView` with
  its own `PageStorageKey`, so a long step scrolls independently and the
  primary action stays pinned at the bottom. Automated widget test at
  360×640 dp with text scale 2.0 passes with no overflow.
- **Light/dark/AMOLED:** uses theme colour roles; no hard-coded text colours
  except white check icon on accent swatches.

## Automated tests

- `test/onboarding_screen_test.dart`
  - full happy path: profile (name/income/day/currency), seeded defaults,
    exactly one real overall budget, demo rows present and marked, onboarded
    flag;
  - optional fields skipped, demo off by default (no budget rows, no
    transactions, no demo marker);
  - name required stays on step 1;
  - invalid budget and invalid income show inline errors and clear on edit;
  - language chips apply immediately and persist `hi` / `or` / `en`;
  - finishing is idempotent when a profile already exists;
  - 360×640 dp at 200% text with reduce-motion, checking step label and accent
    TalkBack labels;
  - en/hi/or key parity with no fallback keys or leftover placeholders.
- `test/demo_data_service_test.dart`
  - demo budgets never duplicate a real overall budget or a real envelope;
    removing demo data keeps the real budgets intact.
- `test/localization_test.dart`
  - `setLanguage` keeps the app locale and `ThemeSettings.languageCode` in
    sync.

## Phone checklist (release mode, to run before shipping v2.2.0)

- [ ] Fresh install (clear app data or uninstall first) opens the wizard,
      not Home.
- [ ] Existing install upgraded from v2.1.0 goes straight to Home; no
      wizard, no data loss, profile/budgets untouched.
- [ ] Switch language on step 1 to हिन्दी and ଓଡ଼ିଆ: the rest of the wizard
      updates instantly; restart the app mid-wizard and confirm the chosen
      language is remembered.
- [ ] Finish with all fields empty except name: Home opens with defaults,
      no budget, no demo rows.
- [ ] Finish with income/day/budget/demo on: Home shows the real overall
      budget (not a duplicate demo one), demo rows marked, Settings → demo
      removal leaves the real budget in place.
- [ ] TalkBack: step progress is announced as "Step N of 4", accent swatches
      read "Accent colour N" with selected state, back button is announced.
- [ ] Overview at 360 dp with system font at 200%: all four steps scroll
      without clipped text or overflowing controls; primary button remains
      reachable.
- [ ] Enable "Remove animations" in system accessibility settings: step
      changes are instant with no page-slide animation.
- [ ] Cold start after onboarding is not measurably slower; the wizard is
      never shown again.
- [ ] Both flavors (`play` and `sideload`) behave the same; wizard makes no
      network requests (verify with network off).
