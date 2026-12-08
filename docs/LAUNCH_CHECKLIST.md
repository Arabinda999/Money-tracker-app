# Launch checklist — Dhan Diary

Status key: **PASS** = verified on this machine, **FAIL** = known problem,
**BLOCKED** = needs a person/account, **NOT TESTED** = no evidence yet.

> This checklist is updated after the release build. The final audit lives in
> `docs/RELEASE_AUDIT.md`.

## 1. Identity & branding

- [ ] App name **Dhan Diary** in launcher, recents and Play listing.
- [ ] Package `com.dhandiary.app` (Play), `com.dhandiary.app.sideload` (direct).
- [ ] Adaptive icon renders with no glyph outside the 66dp safe zone.
- [ ] Monochrome/themed icon renders on Android 13+.
- [ ] Android 12+ splash uses the brand mark on `#0B1220`.
- [ ] White notification icon shows correctly in the status bar.
- [ ] 512×512 Play icon and 1024×500 feature graphic exported from `branding/`.
- [ ] No leftover “Arabinda Money” strings in user-visible UI.

## 2. Build flavors

- [ ] `play` APK/AAB contains **zero** SMS permissions.
- [ ] `sideload` APK contains `READ_SMS` + `RECEIVE_SMS` and registers
      `SmsReceiver`.
- [ ] Play manifest cannot be re-granted SMS by a dependency
      (`tools:node="remove"`).
- [ ] Both flavors install and launch independently.
- [ ] App label differs per flavor.
- [ ] Release builds are signed with the upload key, not the debug key.

## 3. Core flows

- [ ] First-run onboarding completes and creates the encrypted DB.
- [ ] Quick entry saves an expense in ≤3 taps.
- [ ] Edit, delete and undo work.
- [ ] Paste-to-parse imports a debit and a credit correctly.
- [ ] Share-to-app from another app opens the import sheet.
- [ ] CSV import works.
- [ ] Manual categorization and merchant learning still work.
- [ ] Sideload inbox scan + permission flow works (debug flows already tested).
- [ ] Notifications fire and reschedule after reboot.
- [ ] Backup export/restore round-trips.
- [ ] Optional folder sync setup, sync and restore round-trip.
- [ ] App lock/biometrics gate the app when enabled.

## 4. Privacy & policy

- [ ] Privacy policy is live at a public URL (HTTP 200).
- [ ] Policy placeholders replaced: legal name, address, support email.
- [ ] Policy matches shipped dependencies (no false “we collect nothing” claim
      where ML Kit/platform speech is involved).
- [ ] Data safety form matches `docs/PLAY_COMPLIANCE.md`.
- [ ] No analytics/ads/tracking SDK in `pubspec.yaml` / merged manifest.
- [ ] `allowBackup="false"` confirmed in merged manifest.
- [ ] In-app privacy policy link opens the live page.

## 5. Signing & secrets

- [ ] `.gitignore` covers `*.jks`, `*.keystore`, `*.pem`, `key.properties`,
      service-account JSON, `.env`.
- [ ] `git status` shows no signing material or secrets.
- [ ] Real upload keystore created; demo key removed.
- [ ] Upload certificate registered with Play App Signing.
- [ ] Keystore + passwords backed up offline.

## 6. Quality gates

- [ ] `flutter analyze` — no errors or warnings (info lints triaged).
- [ ] `flutter test` — full suite green (or documented pre-existing failures).
- [ ] Release build succeeds for `play` and `sideload`.
- [ ] Merged manifests inspected with `aapt2`/`apkanalyzer`.
- [ ] APK installs on a physical device and on API 24 and API 36 emulators.
- [ ] Cold start, scrolling and charts do not jank on a low-end device.
- [ ] App size within budget (< ~40 MB per ABI if split).

## 7. Store listing

- [ ] Short description ≤80 chars, full description written.
- [ ] Screenshots for phone (min 2, max 8) and 7"/10" tablet if supported.
- [ ] Feature graphic 1024×500.
- [ ] App category: Finance.
- [ ] Contact email and website filled.
- [ ] Content rating completed.
- [ ] Data safety completed.
- [ ] Financial features declaration completed.
- [ ] Countries selected.

## 8. Post-launch

- [ ] Tag the release in git and upload artifacts to GitHub Releases.
- [ ] Monitor crash/ANR in Play Console (no crash SDK is bundled; use Play
      vitals).
- [ ] Publish the sideload APK with a checksum.
- [ ] Keep the privacy policy date in sync with releases.
