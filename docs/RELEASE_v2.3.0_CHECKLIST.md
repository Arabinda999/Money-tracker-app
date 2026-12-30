# v2.3.0 — Phone checklist & release verification

_Release: v2.3.0 (build 17), released from `main` at merge commit `e94c00f`
(PR #24, `feat/v2.3.0-step4-polish`), tag `v2.3.0`, published at_
<https://github.com/Arabinda999/Money-tracker-app/releases/tag/v2.3.0>.

This file records what was verified by automation in this workspace and the
manual checks that still need a physical phone. **A physical phone was not
attached to the build machine**, so the phone passes below stay marked
"pending on phone". An Android 15 x86_64 emulator (`flutter_emulator`, Play
Store image, software GPU) was used for the install matrix.

## Automation run in this workspace

- [x] `flutter test` — full suite green: **1103/1103 passed**
- [x] `flutter analyze --no-fatal-infos` — 0 errors, 0 warnings; 18
      pre-existing baseline info lints only
- [x] Release build: sideload splits (arm64-v8a, armeabi-v7a, x86_64),
      sideload universal (arm + arm64), Play APK, Play AAB
- [x] `scripts/verify_apk.sh` on all six artifacts — `RESULT: OK` (package,
      versionName 2.3.0, versionCode rule 17 / 1017 / 2017 / 4017, cert SHA-256,
      SDKs 24/36, ABIs, not debuggable, AAB JAR signature)
- [x] `dist/SHA256SUMS.txt` regenerated for the v2.3.0 artifacts
- [x] GitHub Release `v2.3.0` published with all six artifacts plus
      `SHA256SUMS.txt` (marked Latest)
- [x] CI on `main` green: Analyze, Startup smoke test, Full test suite
      (run `52576798228`); tag-triggered "Release" and "Localization Quality
      Gate" workflows also green
- [x] `scripts/test_install_matrix.sh` on a booted Android 15 x86_64 emulator —
      `RESULT: OK` (see below)
- [x] `adb logcat -d` after the matrix — no `FATAL EXCEPTION` or
      `com.dhandiary` crash entries
- [ ] `adb install -r` on a physical phone over an installed older sideload
      build with real data — **pending on phone**
- [ ] Physical-phone feature/accessibility checks below — **pending on phone**

## Emulator verification (Android 15 x86_64, release APKs)

Executed against the exact `dist/` artifacts (log: `verify_install_matrix_v230.log`):

- **Install matrix** (`scripts/test_install_matrix.sh`):
  - Update in place: previous release `DhanDiary-sideload-v2.2.0-x86_64.apk`
    (versionName `2.2.0`, versionCode `4016`) installed and launched, then
    `DhanDiary-sideload-v2.3.0-x86_64.apk` installed over it with
    `adb install -r` → versionName `2.3.0`, versionCode `4017`
    (`4016 -> 4017`), launched and came to the foreground.
  - Fresh install of `DhanDiary-sideload-v2.3.0-x86_64.apk` → launched and
    foreground.
  - Coexistence: `DhanDiary-play-v2.3.0.apk` (`com.dhandiary.app`, v17)
    installed next to sideload (`com.dhandiary.app.sideload`, v4017); both
    launched and came to the foreground.
  - Cleanup: both test packages uninstalled after the run.
  - Note: the Play Store emulator image is not rootable (`adb root` unavailable,
    `root adb: 0`), so the private database hash across update could not be
    read; Android's package + signature match preserved app data, and the app
    launched without a crash. A data-seeded update over a real v2.2.0 install
    still needs a phone (or a non-Play emulator image).

## Pending on phone (release mode)

### Upgrade and data safety

- [ ] `adb install -r` of `DhanDiary-sideload-v2.3.0-arm64-v8a.apk` over the
      installed v2.2.0 sideload build succeeds with the same signing key and
      keeps all existing data (transactions, loans, cards, goals, attachments,
      reminders, budgets, UPI mandates, folders in folder sync).
- [ ] Opening the upgraded app skips onboarding and goes straight to Home; the
      database schema is unchanged from v2.2.0 so there is no data loss or
      crash.
- [ ] Settings → About shows version 2.3.0 (17), sideload package name and the
      same certificate fingerprint as earlier releases; Copy build info works.
- [ ] Encrypted backup → restore round-trip after using the new features
      (goal streaks, sync pairing, tax pack, export sheet) on the upgraded
      database.

### Step 2 — period strip, exports, size

- [ ] Transactions → period chip strip: every supported period is listed, the
      active period is always visible, the strip scrolls horizontally at 360 dp
      and 200% font without overflow, and the selected chip is correct after a
      restart.
- [ ] Export sheet (PDF / CSV from Transactions and Reports): saving through
      Android's file picker works, the result card appears with share / open /
      done actions, and the copy is translated in English, Hindi and Odia.
- [ ] Export cancel (back out of the file picker) leaves no partial file and
      shows no error snackbar.

### Step 3 — goal streaks, sync pairing, tax pack, localisation

- [ ] Goal card shows a day streak after adding a contribution today; a
      withdrawal that nets the day to ≤ 0 does not count; the streak is not
      shown as broken before the day ends when yesterday was the last
      contribution; best streak appears once it reaches 5 days and differs from
      the current one; no guilt/shaming copy.
- [ ] Folder sync screen: pairing with an existing encrypted backup and
      recovery-key entry both succeed; wrong key / cancelled flow shows the
      localised error; consent copy is clear.
- [ ] Tax pack export (80C / 80D / 24(b)) produces both PDF and CSV that match
      the Tax saver claimed amounts, open/share correctly, and render in
      English, Hindi and Odia.
- [ ] Switch app language to Hindi and Odia: Sync, SMS capture, CSV/PDF import
      and column mapping, voice entry, bill split, GST scanner and tax saver
      show translated strings with no missing-key fallbacks or overflow at
      360 dp / 200% font.

### Step 4 — UI and motion polish

- [ ] Settings shows the regrouped sections in order: Profile / Appearance /
      Privacy & Security / Data / Notifications / Tools / About; every tile
      still opens its screen/sheet.
- [ ] Loans & Cards destination has two tabs (Loans, Cards) under one entry;
      tab state, FAB chooser and counts are correct; switching tabs does not
      leak animations or tickers.
- [ ] Quick Add: mic and scan actions are visible, keypad targets are at least
      48 dp, double-tapping Save creates only one transaction, the last-used
      account shows a loading skeleton then the account; header and kind
      selector fit at 360 dp and 200% font without overflow.
- [ ] Category, Assets and Gold emoji render consistently via `EmojiIcon`.
- [ ] TalkBack on the Reports donut announces the top five categories with
      percentages.
- [ ] Enable "Remove animations": transitions are shortened, the dashboard
      count-up still settles on the correct amount, and privacy mode never
      animates or reveals amounts.
- [ ] General accessibility sweep on touched screens: TalkBack labels, 200%
      font and 360 dp width show no clipped or overflowing text.
- [ ] Release-mode `adb logcat` during the above shows no unhandled exceptions.

## Artifacts

All six artifacts passed `scripts/verify_apk.sh` (`RESULT: OK`): correct
package IDs (`com.dhandiary.app` / `com.dhandiary.app.sideload`), versionName
`2.3.0`, versionCode rule (universal/Play `17`, armv7 `1017`, arm64 `2017`,
x86_64 `4017`), minSdk 24 / targetSdk 36, not debuggable, and the same release
certificate as v2.2.0 and earlier
(`676234b01d676ffc75c7416aec8391e70dca1c1193e7a7f5763da001e21f02f9`).

| Artifact | Bytes | SHA-256 |
| --- | --- | --- |
| `DhanDiary-sideload-v2.3.0-arm64-v8a.apk` | 34,399,972 | `0500f7c71def3b07f41c9856bf3f00dc42b382f7a8825006123655cb378cde5c` |
| `DhanDiary-sideload-v2.3.0-armeabi-v7a.apk` | 32,890,416 | `519f5c4a3fd3a7e27fe61df0d6b288a610fd7110b1442ce0a03c32046f40682d` |
| `DhanDiary-sideload-v2.3.0-universal.apk` | 61,788,756 | `9faabf5ae8f22a4c0f05fc0ff9f011b51b0be595cf046b6702f212bc9ecdc098` |
| `DhanDiary-sideload-v2.3.0-x86_64.apk` | 36,048,306 | `86b338f05c3a58e161daa1f4ddd95485972de05bf07735d7a3ac7a24d748a19f` |
| `DhanDiary-play-v2.3.0.apk` | 91,066,506 | `707999eddd359b5b450c84058e2839b8ae0378d445f2d81c29eddae18f448ea9` |
| `DhanDiary-play-v2.3.0.aab` | 86,996,555 | `b3e245181352384c1ec460402496201a9742aea7efd23948354a87252e790050` |

**Size delta vs v2.2.0 (like-for-like):** arm64-v8a −26.50% (−12,402,539 B),
armeabi-v7a −19.72% (−8,077,161 B), universal −33.11% (−30,588,956 B), x86_64
−26.44% (−12,959,592 B), Play APK −25.02% (−30,392,348 B), Play AAB −13.19%
(−13,220,369 B). The reduction comes from keeping R8 + resource shrinking and
unbundling the on-demand ML Kit OCR model in Step 2; every artifact is well
under the 3% per-release growth budget in `docs/ROADMAP.md`.
