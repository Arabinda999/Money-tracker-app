# Dhan Diary v2.3.0

Bug-fix, feature and polish release: a compact Transactions period strip, safer exports, goal contribution streaks, clearer sync pairing, a tax pack (PDF + CSV) for your CA, much wider Hindi and Odia coverage, and a reduce-motion UI polish pass. Still fully offline-first — no new permissions and no cloud dependency.

**Install:** use `DhanDiary-sideload-v2.3.0-arm64-v8a.apk` (most phones) or `DhanDiary-sideload-v2.3.0-universal.apk` if unsure. Both install over earlier sideload builds with the same signing key and keep your data. Play artifacts (`DhanDiary-play-v2.3.0.apk` / `.aab`) are attached for transparency. Verify against `SHA256SUMS.txt` before installing.

## What's new

### Fixes and exports (Step 2)

- **Transactions period strip**: the period bottom sheet is replaced by a compact 40 dp chip strip listing every supported period, so the active period is always visible in one tap.
- **Save exports where you want**: exports can be written to a file you choose through Android's Storage Access Framework, followed by a result card with share / open actions and localised copy in English, Hindi and Odia.
- **Encrypted backup round-trip smoke test**: a host test covers backup write → read → verify so release minification cannot silently break restores.
- **APK size**: R8 + resource shrinking stay on and the unused bundled ML Kit OCR model is excluded (unbundled Play-services OCR loads on demand), keeping the arm64 split near the 40 MB budget.

### New features and localisation (Step 3)

- **Goal contribution streaks**: factual streak counts on goal cards (no shaming), backed by pure math in `goal_math.dart`.
- **Sync pairing UX**: clearer pairing and recovery-key flow on the folder-sync screen.
- **Tax pack export**: one-tap 80C / 80D / 24(b) tax pack as PDF and CSV for a chartered accountant, generated fully on-device.
- **B5 localisation (en/hi/or)**: Sync, SMS capture, CSV/PDF import (including column mapping), voice entry, bill split, GST scanner and tax saver are now translated at full key parity. Hindi and Odia entries remain machine-assisted drafts pending native review.

### UI and motion polish (Step 4)

- **Settings regrouped** into Profile / Appearance / Privacy & Security / Data / Notifications / Tools / About.
- **Loans & Cards** split into two tabs under one destination.
- **Quick Add polish**: visible mic and scan actions, double-submit save guard, 48 dp keypad targets and a loading skeleton for the last-used account.
- **Shared `EmojiIcon`** replaces ad-hoc emoji styling in categories, Assets and Gold.
- **TalkBack chart summaries**: the reports donut announces the top five categories with percentages.
- **Reduce motion honoured**: all updated animations go through `AppMotion.maybe(context, …)` / `AppMotion` tokens (including `CountUpAnimation`), and tabs pause offscreen tickers with `TickerMode`.

## Verification

- Full `flutter test` suite: see checks below.
- `flutter analyze --no-fatal-infos`: 0 errors, 0 warnings (baseline info lints only).
- All artifacts pass `scripts/verify_apk.sh` (`RESULT: OK`): package IDs, versionName `2.3.0`, versionCodes `17` / `1017` / `2017` / `4017`, minSdk 24 / targetSdk 36, not debuggable, and the same release certificate as earlier releases (`676234b01d676ffc75c7416aec8391e70dca1c1193e7a7f5763da001e21f02f9`).
- **Not done in this environment:** emulator install matrix and physical-phone hands-on checklist.

## Artifacts

| File | Bytes | SHA-256 |
| --- | --- | --- |
| `DhanDiary-sideload-v2.3.0-arm64-v8a.apk` | _pending_ | _pending_ |
| `DhanDiary-sideload-v2.3.0-armeabi-v7a.apk` | _pending_ | _pending_ |
| `DhanDiary-sideload-v2.3.0-universal.apk` | _pending_ | _pending_ |
| `DhanDiary-sideload-v2.3.0-x86_64.apk` | _pending_ | _pending_ |
| `DhanDiary-play-v2.3.0.apk` | _pending_ | _pending_ |
| `DhanDiary-play-v2.3.0.aab` | _pending_ | _pending_ |

`SHA256SUMS.txt` is attached alongside the artifacts.

## Upgrading from v2.2.0

Install the new sideload APK over the old one — data is kept. Take an encrypted backup first (Settings → Encrypted backup) as with any update. The database schema is unchanged from v2.2.0; existing data is untouched.
