# Dhan Diary 💸

Private, offline-first personal finance for Android (Flutter).

> Adding an expense must take under 5 seconds and 3 taps. Everything else is secondary.

Dhan Diary tracks spending, budgets, loans, cards, assets and goals, and keeps
your records on your phone. No account, no ads, no analytics, no developer
server.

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

- **3-tap quick entry**, transactions with undo, monthly and envelope budgets.
- **Loans & EMIs**: amortisation, prepayments, reminders, EMI cross-check.
- **Credit cards**: statements, bills, payment tracking.
- **Reminders** with Android notifications (Mark paid / Snooze / Open).
- **Reports**: spending heat-map, PDF/CSV export.
- **Gold tracker** and **Wealth Hub** (overview, holdings, net worth, goals).
- **Document import**: on-device ML Kit OCR for loan letters and receipts.
- **Payment-message import**: paste, share, or (sideload) inbox scan.
- **Encrypted sync & backup**: credential-free folder backend, AES-256-GCM,
  Argon2id for sync, PBKDF2 for backup files, 24-word recovery phrase,
  encrypted snapshots.
- **Privacy**: local SQLite database in app-private storage (not encrypted at
  rest), `allowBackup="false"`, optional biometric app lock.

## Quick start

```powershell
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter run --flavor sideload        # or: flutter run --flavor play
```

> A flavor must be specified. `flutter run` without `--flavor` is not supported
> by this project.

## Build & release

```powershell
$env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"

flutter analyze
flutter test

# Google Play
flutter build appbundle --release --flavor play
flutter build apk       --release --flavor play

# Direct download
flutter build apk       --release --flavor sideload
```

Release signing is mandatory: if `android/key.properties` (or the `RELEASE_*`
environment variables) are missing, release builds fail on purpose rather than
shipping with the debug key. See [`release/SIGNING.md`](release/SIGNING.md).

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
| Tests | `flutter test` — money math, month windows, SMS parsing, sync crypto |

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

- [`docs/PLAY_COMPLIANCE.md`](docs/PLAY_COMPLIANCE.md) — SMS policy, data safety, permissions.
- [`docs/LAUNCH_CHECKLIST.md`](docs/LAUNCH_CHECKLIST.md) — release checklist.
- [`release/SIGNING.md`](release/SIGNING.md) — keystore and Play App Signing.
- [`docs/SYNC_AND_SECURITY.md`](docs/SYNC_AND_SECURITY.md) — encryption model and protocol.
- [`docs/BUILD_AND_INSTALL.md`](docs/BUILD_AND_INSTALL.md) — detailed build notes.
- [`docs/DATABASE_SCHEMA.md`](docs/DATABASE_SCHEMA.md) — schema reference.

## License

Source is published for transparency. See the repository for license terms.
