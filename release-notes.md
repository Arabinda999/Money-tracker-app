# Dhan Diary v2.2.0

Activation and habit release: guided first-run onboarding, a redesigned Home with a Safe-to-Spend hero, a 30-day spending forecast, "What changed this month" recap, a bill calendar, a UPI autopay / mandate tracker, an optional weekly round-up reminder, and much broader Hindi and Odia support.

**Install:** use `DhanDiary-sideload-v2.2.0-arm64-v8a.apk` (most phones) or `DhanDiary-sideload-v2.2.0-universal.apk` if unsure. Both install over earlier sideload builds with the same signing key and keep your data. Play artifacts (`DhanDiary-play-v2.2.0.apk` / `.aab`) are attached for transparency. Verify against `SHA256SUMS.txt` before installing.

## What's new

### Guided first-run onboarding (roadmap B4)

- Four-step first-run wizard: language, name, income day, optional first budget and optional demo data.
- Existing installs skip it and go straight to Home. Finishing writes only local data; nothing leaves the device.

### Redesigned Home, forecast and month recap (roadmap B1, B2 and Home redesign)

- **Three-zone Home**: compact pinned header that grows with text size, a Safe-to-Spend hero with a days-left chip and income / spent / savings / budget-left mini-stats, a quick-action tools row (add expense, add income, import or scan SMS, budgets), then month recap, money tips, dashboard, upcoming bills and recent activity.
- **30-day spending forecast** on the hero: clearly labelled as an estimate ("≈ / at this pace") and hidden until at least 5 days of spending data exist; never stated as fact.
- **"What changed this month" recap card**: compares category spending with the same days last month, only when a category moved by at least ₹500 and 20%; factual tone, no shaming, no telemetry.

### Bill calendar month view (roadmap B3)

- Read-only month grid of unpaid loan EMIs, unpaid card statement balances and active standalone reminders, opened from Home's Upcoming strip or the Reminders menu.
- Tap a day to see what is due on it. Reminders linked to a loan or card are skipped because the EMI / card statement row already covers that date; no double counting.

### UPI autopay / mandate tracker (roadmap B6)

- Local mandate list under Settings → Automation → "UPI autopay": add a merchant/biller manually with amount (optional), frequency and next debit date. Next debit is derived without drift, including month-end anchors.
- **Review-only suggestions** from imported expense rows carrying explicit autopay markers (`autopay`, `mandate`, `e-mandate`, `NACH`, `ECS`, `standing instruction`); nothing is auto-tracked. Pause, resume, edit and delete with confirmation.
- Additive `upi_mandates` table (schema v17); no network, no banking credentials or UPI IDs; carried by encrypted backup and folder sync, cleared by wipe-all and demo cleanup.

### Weekly round-up reminder (roadmap B7)

- Optional switch on the Goals round-up card, **off by default**: schedules a Monday 09:00 local notification to "set aside ₹X this week", where X is the current Monday–Sunday week's spare change at the saved ₹10 / ₹20 / ₹50 step.
- **No automatic debits and no network**: the reminder only notifies; nothing is moved into a goal or debited from an account. A week with no spare change cancels the pending prompt.
- Turning it on asks for notification permission when needed; if permission is denied the switch stays off and a short snackbar explains why. It uses a dedicated `roundup_reminders` channel and resyncs on app start, when the round-up card opens, when the week's data or step changes, and when privacy mode or language changes.
- Privacy mode masks the amount (`₹••••`) and posts with private visibility. 7 new `roundupReminder*` strings in English, Hindi and Odia.

### Hindi and Odia localisation (roadmap B5, phases 1–8)

- **921 strings at full en/hi/or key parity** across Settings, Profile, app-lock manager / PIN / lock screen, Quick Entry, Home, Goals, Net Worth, Budgets, Cards, Loans, Reports / Transactions, Reminders, Assets and Gold Tracker, plus localised `AppDate` month and weekday names and notification copy.
- Every new surface keeps TalkBack labels, 360 dp + 200% text checks and privacy masking.
- **Limitations:** Hindi and Odia entries are machine-assisted drafts pending native review (`docs/TIPS_TRANSLATION_REVIEW.md`). Older surfaces (Sync, SMS capture, document/CSV/PDF import, GST scanner, bill split, voice entry, tax saver and some secondary labels) remain English, so **B5 stays open**.

### Motion tokens and design polish

- Shared `AppColors`, `AppMotion` (reduce-motion-aware sheet/dialog durations) and `AppType` tokens, plus `CountUpAnimation` and `ShimmerSkeleton` widgets.
- Optional count-up animation on `AmountText`, enabled on the dashboard spent figure and skipped in privacy mode.

## Verification

- `flutter clean && flutter pub get && flutter test`: **1058 tests pass**.
- `flutter analyze --no-fatal-infos`: 0 errors, 0 warnings (21 pre-existing baseline info lints only).
- All six artifacts pass `scripts/verify_apk.sh` (`RESULT: OK`): package IDs, versionName `2.2.0`, versionCodes `16` / `1016` / `2016` / `4016`, minSdk 24 / targetSdk 36, not debuggable, and the same release certificate as earlier releases (`676234b01d676ffc75c7416aec8391e70dca1c1193e7a7f5763da001e21f02f9`).
- Size change vs v2.1.0 like-for-like: arm64-v8a +0.85%, armeabi-v7a +0.93%, universal +0.84%, Play APK +0.91%, Play AAB +1.00%, x86_64 +0.67% — under the 3% per-release budget.
- **Emulator (Android 15 x86_64, release APKs):** `scripts/test_install_matrix.sh` → `RESULT: OK`: update in place from v2.1.0 x86_64 (versionCode 4015) to v2.2.0 (4016), fresh install, and Play + Sideload coexistence all launched and came to the foreground. The Play Store image is not rootable, so the private database hash could not be read; Android's package + signature match preserved data.
- **Still pending on a physical phone:** `adb install -r` over an older sideload build with real data, real-device TalkBack / 200% font pass, real Monday 09:00 notification firing and exact-alarm behaviour, backup/restore and onboarding checks. See `docs/RELEASE_v2.2.0_CHECKLIST.md`.

## Artifacts

| File | Bytes | SHA-256 |
| --- | --- | --- |
| `DhanDiary-sideload-v2.2.0-arm64-v8a.apk` | 46,802,511 | `1bbeaa0912d7e2439cae7a71ec43ac1221f16300074a42de27e5d6bc0d6f0976` |
| `DhanDiary-sideload-v2.2.0-armeabi-v7a.apk` | 40,967,577 | `dcb3a021eb36b13b73f4f61d5308c2ffb52d4bb1719cbf7a901b8c0c5a8171b4` |
| `DhanDiary-sideload-v2.2.0-universal.apk` | 92,377,712 | `82f79152fd48a72a6b0f6c9c2bd5313666049ecbb64b92b084650b95a57131ae` |
| `DhanDiary-sideload-v2.2.0-x86_64.apk` | 49,007,898 | `41c7ceb8fe41e70cdb94a3925c7734db9f79d53a4138a49604ecdb8d8d2fba5a` |
| `DhanDiary-play-v2.2.0.apk` | 121,458,854 | `14dc98c407654c9a21fb58a819df96774910707fadc27709805858ccdc3b118b` |
| `DhanDiary-play-v2.2.0.aab` | 100,216,924 | `2af8afb4ffeb7dab013157307ccb2539d8ada0035c1dbfc82117773b0da561a2` |

`SHA256SUMS.txt` is attached alongside the artifacts.

## Upgrading from v2.1.0

Install the new sideload APK over the old one — data is kept. Take an encrypted backup first (Settings → Encrypted backup) as with any update. The database migrates additively (schema v17 adds `upi_mandates`); existing data is untouched. Existing users are not shown the onboarding wizard.
