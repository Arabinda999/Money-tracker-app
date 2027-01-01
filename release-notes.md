# Dhan Diary v2.4.1

UI, accounting and localization fixes on top of v2.4.0. No new Android permissions, no accounts, no cloud calls and no database schema change (schema v18).

**Back up before updating (recommended):** in your current app open **Settings -> Backup**, save an encrypted backup somewhere safe, and confirm the file is there. Then install this build over your existing app. The signing key is the same, so Android updates it in place and your data stays.

**Install:** use `DhanDiary-sideload-v2.4.1-arm64-v8a.apk` (most phones) or `DhanDiary-sideload-v2.4.1-universal.apk` if unsure. Play artifacts (`DhanDiary-play-v2.4.1.apk` / `.aab`) are attached for transparency. Verify against `SHA256SUMS.txt` before installing.

## What's fixed

### One clear add action per screen
- Budgets now has its own **+** button, and the duplicate "Add" header button is gone.
- The shared shell add button no longer stacks a placeholder on top of screen buttons.
- **Loans + Cards** use one chooser for Loan, Credit card, Money lent, Money borrowed and Scan loan document. The Loans **+** never opens the expense sheet.
- Creating a loan or a card now shows an 8-second **Undo**. Undoing a card also removes the fresh card account created with it.

### Easier to read categories, accounts and longer forms
- Category and account chips use the same tonal colour + icon treatment in History, Home, Budgets, Reports, Loans and Quick Add.
- Long lists fade at the bottom when there is more below.
- The goal wizard keeps **Back / Next / Create goal** pinned at the bottom while its steps scroll.

### More honest asset numbers
- **Total assets** now counts positive holdings only; negative balances are shown as a warning with an action instead of being quietly netted off. Net worth still carries a separate liability adjustment.
- Investment **gain/loss and XIRR** are shown for investments only, with an em dash when they cannot be computed.
- Prompt to set an **opening balance** when an account has history but no starting point; gold asks for **today's rate** and shows how old the stored rate is instead of inventing one.

### Money and language
- Every amount goes through the single Indian-grouping formatter (lakhs/crores); the double `₹` amounts in insights and assets are fixed.
- Safe-to-spend now includes itemised committed outflows (EMIs, card dues, reminders), with a calm explanation and a below-zero warning.
- English, Hindi and Odia now share the same key set and placeholders; ICU plurals resolve properly in all three.
- A parity gate and a raw-money lint run in CI and Release.

### Loans and EMIs
- Only EMIs due on or before today are marked paid automatically.
- Paying a future EMI asks for confirmation with **Pay in advance**, and the schedule marks it **Paid in advance**.

### Manage your own categories and accounts
- New **Settings -> Tools -> Categories & accounts** screen: add or edit name, kind/type, colour and icon, and archive or restore with Undo. Archiving hides an entity from new entries while keeping its history.

## Verification

- All unit, widget and regression tests pass in CI, including new tests for create + Undo, raw-money formatting, en/hi/or parity and ICU plurals, and the Categories & accounts screen.
- `flutter analyze --no-fatal-infos` has zero errors and zero warnings.
- Release workflow verifies every APK/AAB signature, package name, versionCode and ABI, writes `SHA256SUMS.txt`, and runs an emulator install matrix: update-in-place over v2.4.0 with data surviving, fresh install, and Play/sideload coexistence.

## Not verified in this pass

- Physical ARM phone installs and a manual TalkBack pass were not run for this release; evidence comes from the emulator matrix and automated widget tests.
- Frame-time and cold-start numbers were not re-measured on low-end hardware for this build.
