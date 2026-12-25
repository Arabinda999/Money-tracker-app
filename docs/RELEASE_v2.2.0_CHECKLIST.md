# v2.2.0 — Phone checklist & release verification

_Release: v2.2.0 (build 16), released from `main` at commit with B7 + Home
redesign (`6306c8c`) plus the release metadata commit._

This file records what was verified by automation in this workspace and the
manual checks that still need a physical phone. **A physical phone was not
attached to the build machine**, so the phone passes below stay marked
"pending on phone". An Android 15 x86_64 emulator (`flutter_emulator`, Play
Store image, software GPU) was used for the install matrix.

## Automation run in this workspace

- [x] `flutter clean && flutter pub get`
- [x] `flutter test` — full suite green: **1058/1058 passed**
- [x] `flutter analyze --no-fatal-infos` — 0 errors, 0 warnings; 21
      pre-existing baseline infos only
- [x] Release build: sideload splits (arm64-v8a, armeabi-v7a, x86_64),
      sideload universal (arm + arm64), Play APK, Play AAB
- [x] `scripts/verify_apk.sh` on all six artifacts — `RESULT: OK` (package,
      versionName 2.2.0, versionCode rule 16 / 1016 / 2016 / 4016, cert SHA-256,
      SDKs 24/36, ABIs, not debuggable, AAB JAR signature)
- [x] `dist/SHA256SUMS.txt` regenerated for the v2.2.0 artifacts
- [x] `scripts/test_install_matrix.sh` on a booted Android 15 x86_64 emulator —
      `RESULT: OK` (see below)
- [ ] `adb install -r` on a physical phone over an installed older sideload
      build with real data — **pending on phone**
- [ ] Physical-phone feature/accessibility checks below — **pending on phone**

## Emulator verification (Android 15 x86_64, release APKs)

Executed against the exact `dist/` artifacts:

- **Install matrix** (`scripts/test_install_matrix.sh`):
  - Update in place: previous release `DhanDiary-sideload-v2.1.0-x86_64.apk`
    (versionName `2.1.0`, versionCode `4015`) installed and launched, then
    `DhanDiary-sideload-v2.2.0-x86_64.apk` installed over it with
    `adb install -r` → versionName `2.2.0`, versionCode `4016`
    (`4015 -> 4016`), launched and came to the foreground.
  - Fresh install of `DhanDiary-sideload-v2.2.0-x86_64.apk` → launched and
    foreground.
  - Coexistence: `DhanDiary-play-v2.2.0.apk` (`com.dhandiary.app`, v16)
    installed next to sideload (`com.dhandiary.app.sideload`, v4016); both
    launched and came to the foreground.
  - Note: the Play Store emulator image is not rootable, so the private
    database hash across update could not be read; Android's package +
    signature match preserved app data, and the app launched without a
    crash. A data-seeded update over a real v2.1.0 install still needs a
    phone (or a non-Play emulator image).
  - Note: the v2.1.0 universal APK contains only ARM ABIs, so the x86_64
    split of v2.1.0 is the correct previous artifact for an x86_64 emulator
    (updated in `docs/RELEASING.md`).

## Pending on phone (release mode)

- [ ] `adb install -r` of `DhanDiary-sideload-v2.2.0-arm64-v8a.apk` over the
      installed v2.1.0 sideload build succeeds with the same signing key and
      keeps all existing data (transactions, loans, cards, goals, attachments,
      reminders, budgets, UPI mandates).
- [ ] Opening the upgraded app skips onboarding, goes straight to Home, and
      migrates the database to schema v17 without data loss or crash.
- [ ] Settings → About shows version 2.2.0 (16), sideload package name and the
      same certificate fingerprint as earlier releases; Copy build info works.
- [ ] Fresh install opens the four-step onboarding wizard; finishing with
      defaults and with income/budget/demo options both land on a valid Home.
- [ ] Home shows the Safe-to-Spend hero, days-left chip, mini-stats, tools
      row, recap (with enough data), tip card, dashboard, upcoming strip and
      recent activity; no overflow at 360 dp and 200% system font.
- [ ] 30-day forecast is hidden until 5 days of spending exist, always shows
      "≈ / estimate" wording, and its breakdown sheet matches the hero.
- [ ] What changed this month recap hides itself below thresholds and matches
      the like-for-like days comparison.
- [ ] Bill calendar opens from the Home Upcoming strip and Reminders menu;
      linked loan/card reminders are not double-counted; day picks populate.
- [ ] Settings → Automation → UPI autopay: add/edit/pause/resume/delete;
      review-only suggestions from imported rows with autopay markers;
      privacy mode masks amounts.
- [ ] Goals round-up card: reminder switch is off by default; enabling asks
      for notification permission when needed; denying keeps it off with the
      snackbar; allowing schedules the Monday 09:00 notification; turning it
      off cancels it; privacy mode masks the notification amount.
- [ ] Real-device check that the weekly round-up notification actually fires
      at Monday 09:00 and after reboot/exact-alarm fallback; a week with zero
      spare change cancels the prompt.
- [ ] Switch app language to Hindi and Odia: Home, Goals, Reminders, Assets,
      Gold, Settings, Profile, app-lock and Quick Entry show translated
      strings, and `AppDate` month/weekday names follow the language.
- [ ] TalkBack pass on the new Home hero/tools, onboarding wizard, UPI
      mandates, bill calendar and round-up reminder switch.
- [ ] Enable "Remove animations": sheet/dialog transitions shorten, dashboard
      count-up still settles on the correct amount, and privacy mode never
      animates or reveals amounts.
- [ ] Encrypted backup → restore round-trip after using the new features
      (onboarding flag, UPI mandates, round-up reminder pref).
- [ ] Release-mode `adb logcat` during the above shows no unhandled exceptions.

## Artifacts

All six artifacts passed `scripts/verify_apk.sh` (`RESULT: OK`): correct
package IDs (`com.dhandiary.app` / `com.dhandiary.app.sideload`), versionName
`2.2.0`, versionCode rule (universal/Play `16`, armv7 `1016`, arm64 `2016`,
x86_64 `4016`), minSdk 24 / targetSdk 36, not debuggable, and the same release
certificate as v2.1.0 and earlier
(`676234b01d676ffc75c7416aec8391e70dca1c1193e7a7f5763da001e21f02f9`).

| Artifact | Bytes | SHA-256 |
| --- | --- | --- |
| `DhanDiary-sideload-v2.2.0-arm64-v8a.apk` | 46,802,511 | `1bbeaa0912d7e2439cae7a71ec43ac1221f16300074a42de27e5d6bc0d6f0976` |
| `DhanDiary-sideload-v2.2.0-armeabi-v7a.apk` | 40,967,577 | `dcb3a021eb36b13b73f4f61d5308c2ffb52d4bb1719cbf7a901b8c0c5a8171b4` |
| `DhanDiary-sideload-v2.2.0-universal.apk` | 92,377,712 | `82f79152fd48a72a6b0f6c9c2bd5313666049ecbb64b92b084650b95a57131ae` |
| `DhanDiary-sideload-v2.2.0-x86_64.apk` | 49,007,898 | `41c7ceb8fe41e70cdb94a3925c7734db9f79d53a4138a49604ecdb8d8d2fba5a` |
| `DhanDiary-play-v2.2.0.apk` | 121,458,854 | `14dc98c407654c9a21fb58a819df96774910707fadc27709805858ccdc3b118b` |
| `DhanDiary-play-v2.2.0.aab` | 100,216,924 | `2af8afb4ffeb7dab013157307ccb2539d8ada0035c1dbfc82117773b0da561a2` |

**Size delta vs v2.1.0 (like-for-like):** arm64-v8a +0.85% (+393,464 B),
armeabi-v7a +0.93% (+377,076 B), universal +0.84% (+770,292 B), Play APK +0.91%
(+1,097,972 B), Play AAB +1.00% (+995,729 B), x86_64 +0.67% (+327,928 B) — all
under the 3% per-release budget in `docs/ROADMAP.md`.
