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

- `flutter test`: **1103 tests pass**.
- `flutter analyze --no-fatal-infos`: 0 errors, 0 warnings (18 pre-existing baseline info lints only).
- All six artifacts pass `scripts/verify_apk.sh` (`RESULT: OK`): package IDs, versionName `2.3.0`, versionCodes `17` / `1017` / `2017` / `4017`, minSdk 24 / targetSdk 36, not debuggable, and the same release certificate as earlier releases (`676234b01d676ffc75c7416aec8391e70dca1c1193e7a7f5763da001e21f02f9`).
- Emulator install matrix (Android 15 x86_64, `scripts/test_install_matrix.sh`): **`RESULT: OK`** — update in place from v2.2.0 x86_64 (4016 → 4017), fresh install, and Play + sideload coexistence (v17 / v4017) all launch in the foreground; `adb logcat` shows no fatal exceptions.
- **Not done in this environment:** physical-phone hands-on checklist (see `docs/RELEASE_v2.3.0_CHECKLIST.md`).

## Artifacts

| File | Bytes | SHA-256 |
| --- | --- | --- |
| `DhanDiary-sideload-v2.3.0-arm64-v8a.apk` | 34,399,972 | `0500f7c71def3b07f41c9856bf3f00dc42b382f7a8825006123655cb378cde5c` |
| `DhanDiary-sideload-v2.3.0-armeabi-v7a.apk` | 32,890,416 | `519f5c4a3fd3a7e27fe61df0d6b288a610fd7110b1442ce0a03c32046f40682d` |
| `DhanDiary-sideload-v2.3.0-universal.apk` | 61,788,756 | `9faabf5ae8f22a4c0f05fc0ff9f011b51b0be595cf046b6702f212bc9ecdc098` |
| `DhanDiary-sideload-v2.3.0-x86_64.apk` | 36,048,306 | `86b338f05c3a58e161daa1f4ddd95485972de05bf07735d7a3ac7a24d748a19f` |
| `DhanDiary-play-v2.3.0.apk` | 91,066,506 | `707999eddd359b5b450c84058e2839b8ae0378d445f2d81c29eddae18f448ea9` |
| `DhanDiary-play-v2.3.0.aab` | 86,996,555 | `b3e245181352384c1ec460402496201a9742aea7efd23948354a87252e790050` |

`SHA256SUMS.txt` is attached alongside the artifacts.

## Upgrading from v2.2.0

Install the new sideload APK over the old one — data is kept. Take an encrypted backup first (Settings → Encrypted backup) as with any update. The database schema is unchanged from v2.2.0; existing data is untouched.
