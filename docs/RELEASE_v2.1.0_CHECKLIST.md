# v2.1.0 — Phone checklist & release verification

_Release: v2.1.0 (build 15), branch `feat/tips-loan-delete-roadmap`._

This file records what was verified by automation in this workspace and the
manual checks that still need a physical phone. **A physical phone was not
attached to the build machine**, so the phone passes below stay marked
"pending on phone". An Android 15 x86_64 emulator (`flutter_emulator`, Play
Store image, software GPU) was booted and used for release-build checks: see
"Emulator verification" below. The earlier v2.0.0 attempt could not use an
emulator because `adb` was `unauthorized`; this run retired that blocker.

## Automation run in this workspace

- [x] `flutter clean && flutter pub get`
- [x] `flutter test` — full suite green after a clean checkout
- [x] `flutter analyze` — no errors/warnings; only the pre-existing baseline
      infos (unrelated files: `doc_synthetic_accuracy_test.dart` prints,
      `doc_scan_sheet.dart`, `csv_import_sheet.dart`, `pdf_import_sheet.dart`,
      `sync_screen.dart`)
- [x] Release build: sideload splits (arm64-v8a, armeabi-v7a, x86_64),
      sideload universal (arm + arm64), Play AAB, Play APK
- [x] `scripts/verify_apk.sh` on every artifact (package, versionName,
      versionCode rule, cert SHA-256, SDKs, ABIs, not debuggable, AAB JAR
      signature)
- [x] `SHA256SUMS.txt` generated in `dist/`
- [x] `scripts/test_install_matrix.sh` on a booted Android 15 x86_64
      emulator (see below) — `RESULT: OK`
- [ ] `adb install -r` on a physical phone over an installed v2.0.0-era build
      — **pending on phone** (the emulator pass covered the same update path
      with the actual release APKs; see the v2.0.0 asset note below)
- [ ] Physical-phone checks below — **pending on phone**

## Emulator verification (Android 15 x86_64, release APKs)

Executed after publishing, against the exact `dist/` artifacts:

- **Install matrix (`scripts/test_install_matrix.sh`)**:
  - Update in place: previous sideload APK from the v2.0.0 release (which
    actually reports `1.5.2` / versionCode `13`, see note below) installed and
    launched, then `DhanDiary-sideload-v2.1.0-x86_64.apk` installed over it
    with `adb install -r` → versionName `2.1.0`, versionCode `4015`
    (`13 -> 4015`), app launched and came to the foreground.
  - Fresh install of the new sideload APK → launched and foreground.
  - Coexistence: `DhanDiary-play-v2.1.0.apk` (`com.dhandiary.app`, v15)
    installed next to sideload (`com.dhandiary.app.sideload`, v4015); both
    launched and came to the foreground.
  - Note: the Play Store emulator image is not rootable, so the private
    database hash across update could not be read; Android's package +
    signature match preserved app data, and the app launched without a
    migration crash. Installing the v2.1.0 sideload build over a real v2.0.0
    install with seeded data still needs a phone (or a non-Play emulator image).
- **Cold launch & logcat**: `am start -W` completed; `adb logcat` filtered for
  `FATAL EXCEPTION`, `AndroidRuntime` and `E/flutter` contained no entries for
  the app across onboarding, tip rotation, opening the loan editor, creating
  and deleting a loan, and Undo. (One system-level "System UI isn't
  responding" ANR dialog appeared on the slow software-GPU emulator during
  first-run wizard input; it was System UI, not Dhan Diary.)
- **Onboarding**: fresh install walked through the 3-step first-run wizard
  (name + currency → step 2 → "Start tracking") and showed the "How updates
  work" notice once; dismissing it reached Home.
- **Item 1 on device**: Home showed the tip card ("Daily spending" / "For you
  now" contextual tip). Tapping "Next tip" changed it to a "Credit cards" tip
  and removed the "For you now" chip, confirming no consecutive contextual
  picks. Bookmark, share, tune icons and "Next tip" are visible; card fits the
  720×1280 (xhdpi, 360 dp wide) screen.
- **Item 2 on device**: created "Test Loan" (₹50,000 @ 12% reducing, 6
  months) via FAB → Loan; the card showed "0/6 paid" (never "All EMIs paid"),
  Outstanding ₹50,000, Next EMI 5 Jan, Monthly EMI outflow ₹8,627. Trash icon
  opened "Delete Test Loan?" with "This will remove: Loan and its amortisation
  schedule", the default radio "Keep the EMI expenses I already recorded in
  Transactions" (Recommended) and "Delete them too — 0 linked transaction(s)
  will be removed". Confirming removed the loan, zeroed the totals immediately
  and showed "… deleted" with an 8-second **Undo**. Re-created as "Quick
  Loan", deleted, tapped Undo within the window → "Quick Loan restored", card
  and totals (₹50,000, ₹8,627) back.
- **Item 3 on device**: Home header ("Good afternoon, …") sits below the
  status bar clock; after scrolling, the greeting stays pinned under the
  status bar in the translucent top bar while the tip card and Dashboard
  content scroll beneath it. Loans empty state shows both sections with the
  single FAB and no duplicate "Add loan"/"Add credit card" buttons or header
  "Add" shortcuts; the FAB opens the chooser (Loan, Credit card, Money lent,
  Money borrowed).
- **Not exercised on emulator**: broken-loan repair with a real imported ICICI
  loan, attachment/blob cleanup, reminder alarm cancellation, language
  switching and TalkBack/200%-font passes — these remain covered by automated
  tests and the physical-phone checklist.

## Important finding: the v2.0.0 release assets are stale

While downloading the "previous" APK for the update test, the v2.0.0 GitHub
release assets installed as **versionName `1.5.2`, versionCode `13`**, not
`2.0.0` / `14`:

- `app-sideload-release.apk` (119,811,718 bytes, SHA-256 `10dc27c9…bacb`):
  `scripts/verify_apk.sh --version 2.0.0 --build 14` reports versionName
  `1.5.2` and versionCode `13` (same signing key). It is a 1.5.2-era build
  (an all-ABI universal), not the 2.0.0 code.
- `app-play-release.apk` (7,620,216 bytes): also reports `1.5.2` / `13` and
  has no arm64-v8a native code, so it is not a usable Play phone APK either.

The likely cause is that the v2.0.0 release assets were uploaded from a stale
local `build/` directory (renamed `app-*.apk` files) without a clean build or
`verify_apk.sh` pass; the Release workflow stops early when signing secrets are
absent. **Impact:** anyone who installed the v2.0.0 asset is actually running
1.5.2+13 and has never received the 2.0.0 changes. **Remedy:** v2.1.0 was
built after `flutter clean` and every artifact passed `verify_apk.sh`; its
versionCode (`15` / `1015` / `2015` / `4015`) is higher than `13`, it uses the
same certificate, and the install matrix above confirmed a clean in-place
upgrade. Per release policy the published v2.0.0 assets were not deleted or
overwritten; the issue is noted here and in the v2.1.0 release notes.

## Item 1 — Money tips card

- [ ] Home shows the tips card below the quick tools row with category icon,
      tip text, category chip, Next tip, bookmark, share, tune (settings), and
      an action button when the tip has one.
- [ ] On cold app open the tip is different from the last tip shown before the
      app was closed, with no consecutive repeat.
- [ ] Leaving the app open for 4 hours (or resuming after 4 hours) rotates the
      tip; pull-to-refresh on Home rotates the tip without repeating the
      current one.
- [ ] Tapping the card or "Next tip" rotates the tip; the cross-fade is quick
      and there is no animation when the phone's reduce-motion / "Remove
      animations" setting is on.
- [ ] Setting the app language to Hindi shows Hindi tips; to Odia shows Odia
      tips; the per-tip language override in tips settings (auto / English /
      Hindi / Odia) works independently.
- [ ] Bookmarking a tip persists across app restarts; Share produces a clean
      PNG card with no buttons or app chrome.
- [ ] Tips settings (tune icon or Settings → Money tips): off hides the card;
      disabling a category removes its tips; at least one category stays on.
- [ ] Contextual tip shows the "For you now" chip only when a real condition
      holds (e.g. card/EMI due within 3 days), never two contextual picks in a
      row of three, and copy is never shaming.
- [ ] 360 dp narrow screen and 200% font size: no overflow on the card; TalkBack
      reads category + full tip and labels every icon button.
- [ ] No cold-start regression from the bundled `assets/tips/tips_v1.json`
      catalog (local JSON parse after first frame).

## Item 2 — Loan delete, broken-loan repair, correct figures

- [ ] Delete from the trash icon on a loan card (48 dp touch target, tooltip
      "Delete loan").
- [ ] Delete by swiping a loan card.
- [ ] Delete from the overflow menu inside the loan detail sheet.
- [ ] Delete by long-pressing a loan card.
- [ ] Every entry point opens the same confirmation dialog listing exactly what
      is removed, with "Keep the EMI expenses I already recorded in
      Transactions" selected by default and "Delete them too" as the second
      choice.
- [ ] Confirming shows the 8-second "Undo" snackbar; the loan disappears from
      the list and totals update immediately.
- [ ] Tapping "Undo" restores the loan, its schedule, its reminders and (if
      "Delete them too" was chosen) its EMI expenses.
- [ ] Letting the snackbar expire purges the soft-deleted loan; a linked
      encrypted attachment file is gone from the attachment folder and its
      reminder alarm is cancelled.
- [ ] Deleting a loan with attachments and reminders succeeds (previously
      failed silently on the foreign key).
- [ ] The broken ICICI loan (imported, no schedule) shows "This loan is
      incomplete - Fix", can be fixed via the prefilled edit form (saving
      regenerates the schedule and clears the banner), and can be deleted from
      every entry point above.
- [ ] No loan card ever says "All EMIs paid" when it has an empty schedule or
      0 of N paid (it shows "Schedule incomplete" / "0 of N paid").
- [ ] Monthly EMI outflow in the Loans header includes active loans with a
      stored EMI but no schedule, and the header shows the incomplete-loan
      warning when applicable.
- [ ] Payoff today shows the same total as the engine and lists its breakdown
      (outstanding + accrued interest + foreclosure charges incl. GST).
- [ ] Forced failure (if reproducible) shows a specific error with "Copy
      diagnostics" instead of failing silently.

## Item 3 — Roadmap, quick wins, UI fixes

- [ ] Dashboard shows the Savings-rate card when the period has income:
      "You kept X% of your income" with "₹saved kept from ₹income income".
      Overspending shows "You spent X% more than your income" with both
      amounts, no shaming. Privacy mode masks both figures as `₹••••`.
- [ ] Goals shows "Round-up savings": switching ₹10 / ₹20 / ₹50 recomputes the
      amount, the chosen step survives a restart, and "Make it a goal" opens
      the wizard prefilled with the round-up goal name, a 12-month target and
      the monthly contribution. No expenses → friendly empty message, no crash.
- [ ] Reports → Monthly has a share icon; it shares a clean text summary
      (header, spend, income, saved/overspent, top category, top merchant,
      entry/day counts) in the app language. An empty month shows the "nothing
      to share yet" snackbar. Share is hidden on Yearly.
- [ ] Home: the header sits below the status bar / clock at all times (never
      scrolls under it), stays pinned while content scrolls beneath the
      translucent bar, and pull-to-refresh starts below the bar. 200% font does
      not clip the greeting.
- [ ] Loans: the empty state has no "Add loan" / "Add credit card" buttons and
      no header "Add" shortcuts — only the FAB, whose chooser offers Loan,
      Credit card, Money lent, Money borrowed.
- [ ] Quick-win strings display in English, Hindi and Odia without falling back
      to keys.

## Upgrade & release checks

- [ ] `adb install -r` of `DhanDiary-sideload-v2.1.0-arm64-v8a.apk` over the
      installed v2.0.0 sideload build succeeds with the same signing key and
      keeps all existing data (transactions, loans, cards, attachments).
- [ ] Opening the upgraded app migrates the database to schema v16 without
      data loss or crash.
- [ ] Settings → About shows version 2.1.0 (15) and the sideload package name
      `com.dhandiary.app.sideload`; certificate fingerprint matches previous
      releases.
- [ ] Fresh install, quick add transaction, add loan, backup/restore, and
      cold start timing feel unchanged from v2.0.0.
- [ ] Release-mode `adb logcat` during the above shows no unhandled exceptions.

## Artifacts

All six artifacts passed `scripts/verify_apk.sh` (`RESULT: OK`): correct
package IDs (`com.dhandiary.app` / `com.dhandiary.app.sideload`), versionName
`2.1.0`, versionCode rule (universal/Play `15`, arm64 `2015`, armv7 `1015`,
x86_64 `4015`), minSdk 24 / targetSdk 36, not debuggable, and the same release
certificate as v2.0.0 and earlier
(`676234b01d676ffc75c7416aec8391e70dca1c1193e7a7f5763da001e21f02f9`).

| Artifact | Bytes | SHA-256 |
| --- | --- | --- |
| `DhanDiary-sideload-v2.1.0-arm64-v8a.apk` | 46,409,047 | `7cb38c2f9a68b81e4e72619693d0e36e168a576df3c844c44b2d05ff907a5631` |
| `DhanDiary-sideload-v2.1.0-armeabi-v7a.apk` | 40,590,501 | `7419c3b93084fafce331326dc9b5152370df58d204f6d7e1bdddc1658bcd9497` |
| `DhanDiary-sideload-v2.1.0-x86_64.apk` | 48,679,970 | `aa973b212b045a2b039c9a30777e33c02d16131932796b0766906fe710ad9a97` |
| `DhanDiary-sideload-v2.1.0-universal.apk` | 91,607,420 | `08c5c336c9d24b84d69777dddbc32fd2e714fc4d95a22f11a661f41d5d2bda0c` |
| `DhanDiary-play-v2.1.0.apk` | 120,360,882 | `d9a39a6f062fd93fcc691b3e68b9fe94d6c57f5c6805974ccd003960f4805ef9` |
| `DhanDiary-play-v2.1.0.aab` | 99,221,195 | `b934f0612c0000f9e95324441aee8adb96f8d30610a9a6eedd96c241814d5876` |

**Size delta vs v1.5.2 (like-for-like artifacts):** arm64-v8a +0.5%
(+238 KB), armeabi-v7a +0.7% (+287 KB), universal +0.5% (+484 KB), Play APK
+0.6% (+746 KB), Play AAB +0.7% (+671 KB). The new tips catalog, savings/round-up
UI and tests are small; the growth is consistent with normal code addition and
well under the 3% per-release budget in `docs/ROADMAP.md`.

**Caveat on v2.0.0 comparison:** the v2.0.0 GitHub release carried only a
single sideload universal APK (119.8 MB, built with all ABIs including x86_64)
and a 7.6 MB Play APK that does not match this build recipe. Compare per-ABI
numbers against v1.5.2 instead; this release restores the documented artifact
matrix (per-ABI splits + arm/arm64 universal + Play APK/AAB).

