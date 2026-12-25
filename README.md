# Dhan Diary 💸

Private, offline-first personal finance for Android (Flutter).

> Adding an expense must take under 5 seconds and 3 taps. Everything else is secondary.

Dhan Diary tracks spending, budgets, loans, cards, assets and goals, and keeps
your records on your phone. No account, no ads, no analytics, no developer
server.

## About

Dhan Diary is an independent, volunteer-built Android app by **Arabinda
Garnayak** (Angul, Odisha, India). It is designed around one rule: your money
records belong on your device, so the app has no sign-in, no developer backend
and no tracking. Optional local backups are encrypted before they leave the
app, and nothing is uploaded to the developer.

- Website / privacy policy: <https://arabinda999.github.io/Money-tracker-app/>
- Contact & support: <https://arabinda999.github.io/Money-tracker-app/contact.html>
- Releases (APK downloads): <https://github.com/Arabinda999/Money-tracker-app/releases/latest>
- Source: <https://github.com/Arabinda999/Money-tracker-app>

## Two builds, honestly separated

| Build | Package | SMS access | Distribution |
| --- | --- | --- | --- |
| **Play** | `com.dhandiary.app` | **None** | Google Play |
| **Sideload** | `com.dhandiary.app.sideload` | Optional, opt-in `READ_SMS` + `RECEIVE_SMS` | GitHub Releases / direct APK |

The Play build imports payment messages by **paste**, **Android share**,
**CSV**, or **manual entry**. The sideload build adds an optional on-device SMS
inbox scan. Both parse on the phone and ask for confirmation before saving.
See [`docs/PLAY_COMPLIANCE.md`](docs/PLAY_COMPLIANCE.md).

## Features

- **Guided first-run onboarding** (unreleased, merged to `main`): language,
  name, income day, optional first budget and optional sample data in four
  short steps. See [`docs/ONBOARDING_GUIDE.md`](docs/ONBOARDING_GUIDE.md).
- **30-day spending forecast** (unreleased, merged to `main`): a clearly
  labelled monthly estimate on the Home hero, hidden until 5 days of spending
  data exist. See [`docs/CALCULATIONS.md`](docs/CALCULATIONS.md).
- **"What changed this month" recap** (unreleased, merged to `main`): a Home
  card comparing category spending with the same days last month, only when a
  category moved by at least ₹500 and 20%; factual tone, no shaming. See
  [`docs/CALCULATIONS.md`](docs/CALCULATIONS.md).
- **Bill calendar month view** (unreleased, merged to `main`): unpaid
  EMIs, card bills and active reminders on one read-only month grid, opened
  from Home's Upcoming strip or the Reminders menu. See
  [`docs/CALCULATIONS.md`](docs/CALCULATIONS.md).
- **UPI autopay / mandate tracker** (unreleased, merged to `main`): track
  autopay mandates manually or review suggestions from imported statement rows
  with explicit autopay words, with next debit dates, monthly equivalent,
  pause/resume and privacy masking. See
  [`docs/CALCULATIONS.md`](docs/CALCULATIONS.md).
- **Weekly round-up reminder** (unreleased, on `feat/home-redesign`): opt-in
  Monday morning prompt on the Goals round-up card to set aside this week's
  spare change, with no automatic debits and no network. See
  [`docs/CALCULATIONS.md`](docs/CALCULATIONS.md).
- **Settings, Profile, app-lock and Quick Entry screens in English, Hindi and Odia**
  (unreleased, merged to `main`): B5 phases 1–3 localise the Settings screen,
  Profile page and its sheets, the app-lock / screenshot settings tiles,
  app-lock manager and PIN setup / change / disable sheets, the full-screen
  lock screen, the startup error screen and the Quick Entry (3-tap add) sheet,
  with 629 en/hi/or strings at full key parity and localized TalkBack labels.
  Remaining feature screens and `AppDate` month/weekday names stay English for
  later phases; Hindi and Odia drafts await native review. See
  [`docs/TIPS_TRANSLATION_REVIEW.md`](docs/TIPS_TRANSLATION_REVIEW.md).
- **3-tap quick entry**, transactions with undo, monthly and envelope budgets.
- **Money tips on Home**: 252 original tips in English, Hindi and Odia with
  persisted shuffle-bag rotation, context rules, favourites, share-as-image
  and quiet settings. See [`docs/TIPS_GUIDE.md`](docs/TIPS_GUIDE.md).
- **Savings-rate insight** on the dashboard, **round-up savings planner** on
  Goals (turn this month's spare change into a goal) and **shareable monthly
  summary text** from Reports. See [`docs/ROADMAP.md`](docs/ROADMAP.md).
- **Loans & EMIs**: amortisation, prepayments, reminders, EMI cross-check,
  reliable delete with 8-second Undo, broken-loan repair and payoff breakdown
  (outstanding + accrued interest + foreclosure charges). See
  [`docs/LOAN_DELETE_ROOT_CAUSE.md`](docs/LOAN_DELETE_ROOT_CAUSE.md).
- **Credit cards**: statements, bills, payment tracking.
- **Reminders** with Android notifications (Mark paid / Snooze / Open).
- **Reports**: spending heat-map, PDF/CSV export.
- **Gold tracker** and **Wealth Hub** (overview, holdings, net worth, goals).
- **Document import**: on-device OCR for loan letters and receipts, with a
  confidence-grouped review screen, PDF text layers (including subset fonts)
  and scanned-PDF rasterisation.
- **Payment-message import**: paste, share, or (sideload) inbox scan.
- **Data section**: Profile → Data and Settings → Data export CSV/PDF, import
  CSV or bank-statement PDFs, manage local backups, and delete all data.
- **Local encrypted backup & restore**: passphrase-locked `.ambackup` files
  (v2 carries database, encrypted receipts/documents, attachment key and
  avatar; SHA-256 checksum; AES-256-GCM; PBKDF2-HMAC-SHA256). Legacy v1 backups
  still restore. Restores keep a pre-restore safety snapshot.
- **CSV import**: UTF-8/UTF-16/Latin-1, comma/tab/semicolon/pipe delimiters,
  auto-detected columns including separate Debit/Credit, preview before save,
  ambiguous-amount reporting instead of guessing, and undo.
- **Encrypted folder sync**: credential-free folder backend, AES-256-GCM with
  Argon2id, 24-word recovery phrase, encrypted snapshots.
- **Privacy**: local SQLite database in app-private storage (not encrypted at
  rest), `allowBackup="false"`, optional biometric app lock. No Google Drive or
  OAuth integration.

## Quick start

```powershell
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter run --flavor sideload        # or: flutter run --flavor play
```

> A flavor must be specified. `flutter run` without `--flavor` is not supported
> by this project.

## Download

- **Direct APK (sideload build):** download
  `DhanDiary-sideload-v2.1.0-arm64-v8a.apk` from the
  [latest GitHub Release](https://github.com/Arabinda999/Money-tracker-app/releases/latest)
  (or `DhanDiary-sideload-v2.1.0-universal.apk` if you are unsure of your
  phone's CPU). Both are signed with the same release key as earlier releases
  and install over an older sideload build without losing data.
- **Google Play:** the Play build (`com.dhandiary.app`) declares no SMS
  permissions. Play artifacts (`DhanDiary-play-v2.1.0.aab` / `.apk`) are also
  attached to each GitHub Release for transparency.
- **Checksums:** every release includes `SHA256SUMS.txt`; verify the APK hash
  before installing. If Android says "App not installed", the download is
  usually incomplete — delete it and download again.
- **Install help:** [`docs/INSTALL.md`](docs/INSTALL.md) (error-code table,
  phone-side blockers, backup → uninstall → install → restore when a key
  changes, phone checklist).

## Build & release

```powershell
$env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"

flutter analyze
flutter test

# Google Play
flutter build appbundle --release --flavor play
flutter build apk       --release --flavor play

# Direct download
flutter build apk --release --split-per-abi --flavor sideload
flutter build apk --release --flavor sideload --target-platform android-arm,android-arm64

# Verify every artifact before publishing (signature, cert, package, versionCode)
bash scripts/verify_apk.sh dist/*.apk dist/*.aab
```

Release signing is mandatory: if `android/key.properties` (or the `RELEASE_*`
environment variables) are missing, release builds fail on purpose rather than
shipping with the debug key. See [`docs/SIGNING.md`](docs/SIGNING.md) and
[`docs/RELEASING.md`](docs/RELEASING.md).

## Privacy

- Live policy: <https://arabinda999.github.io/Money-tracker-app/privacy-policy.html>
- Source: [`site/privacy-policy.html`](site/privacy-policy.html) (static site in
  `site/`, published from the `gh-pages` branch).
- The policy is written from the source: plaintext-at-rest SQLite inside the
  app sandbox, AES-256-GCM backup files (PBKDF2) and sync payloads (Argon2id),
  ML Kit on-device OCR, platform speech recognition, no ads/analytics.
- Legal placeholders (name, address, support email) must be filled before
  publishing.

## Tech

| Layer | Choice |
| --- | --- |
| UI | Flutter Material 3, Riverpod 3 |
| Data | Drift (SQLite) in app-private storage, integer-paise money, IST-safe date keys |
| Architecture | feature-first clean architecture, repository pattern |
| Tests | `flutter test` — money math, month windows, SMS parsing, sync crypto, backup v1/v2 restore, CSV/PDF import and undo, delete-all |

## Project layout

```
lib/
  core/          formatting (money/dates), theme, shared widgets
  data/          drift schema + repositories + prefs
  domain/        pure models & services
  features/      onboarding, shell, home, quick_entry, transactions,
                 budgets, loans, reports, settings, import, sms_capture,
                 net_worth, bill_split, tax_saver, recurring_detection,
                 gst_scanner, home_widget, reminders, sync
site/            static privacy/landing site
branding/        generated icons, feature graphic, social card
release/         signing documentation
docs/            compliance, build, schema and launch docs
```

## Documentation

- [`docs/PLAY_COMPLIANCE.md`](docs/PLAY_COMPLIANCE.md) - SMS policy, data safety, permissions.
- [`docs/ONBOARDING_GUIDE.md`](docs/ONBOARDING_GUIDE.md) - guided first-run setup, data written, demo opt-in, accessibility and phone checklist.
- [`docs/DATA_BACKUP_AND_IMPORT.md`](docs/DATA_BACKUP_AND_IMPORT.md) — v1/v2 `.ambackup` format, restore safety, CSV/PDF import, phone checklist.
- [`docs/DOCUMENT_IMPORT.md`](docs/DOCUMENT_IMPORT.md) — on-device OCR and PDF statement extraction.
- [`docs/INSTALL.md`](docs/INSTALL.md) — install/update guide, "Why did my install fail?" table, phone checklist.
- [`docs/SIGNING.md`](docs/SIGNING.md) — release key, certificate SHA-256, CI secrets, keystore backups.
- [`docs/RELEASING.md`](docs/RELEASING.md) — step-by-step release runbook, versionCode scheme, CI workflow.
- [`docs/LAUNCH_CHECKLIST.md`](docs/LAUNCH_CHECKLIST.md) — release checklist.
- [`docs/SYNC_AND_SECURITY.md`](docs/SYNC_AND_SECURITY.md) — encryption model and protocol.
- [`docs/BUILD_AND_INSTALL.md`](docs/BUILD_AND_INSTALL.md) — detailed build notes.
- [`docs/DATABASE_SCHEMA.md`](docs/DATABASE_SCHEMA.md) — schema reference.
- [`CHANGELOG.md`](CHANGELOG.md) — release history.

## License

Source is published for transparency. See the repository for license terms.
