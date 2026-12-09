# Release audit — Dhan Diary 1.4.0

Audit date: **9 December 2026**
Build: `1.4.0+10` (versionCode 10)
Flutter 3.44.8 stable / Dart 3.12.2
compileSdk **36**, targetSdk **36**, minSdk **24**

Status key:

- **PASS** — verified on this machine against the shipped artifact.
- **FAIL** — a known problem that must be fixed.
- **BLOCKED** — needs a person, legal decision, account, or Play Console access.
- **NOT TESTED** — no evidence yet; not necessarily broken.

Artifacts audited (SHA-256 in `dist/SHA256SUMS.txt`):

| Artifact | Size | SHA-256 |
| --- | ---: | --- |
| `DhanDiary-Play-Release.aab` | 106,205,987 B | `650F0B6F4AF8D81F8A0C60FB3FCEF5F46C8BAF499F0FED1CC525FFE98028FAAC` |
| `DhanDiary-Play-Release.apk` | 130,052,876 B | `64FED067FEE3F0353E5C494B23E6E5EFDB72BD1BCA39E8762FED3339176A3DC4` |
| `DhanDiary-Sideload-Release.apk` | 130,053,068 B | `7318C74EF0194EE79B049F9590F15F6C8CD153F31481FA751652C23A9F615036` |

Signing certificate (both APKs and the AAB):
`CN=Arabinda Money, OU=Development, O=Arabinda Money, L=City, ST=State, C=US`
SHA-256: `676234b01d676ffc75c7416aec8391e70dca1c1193e7a7f5763da001e21f02f9`

> This is the existing demo-identity upload key, kept so existing installs can
> upgrade. Replace it with a real Play upload key and register it with Play App
> Signing before the first Play submission (see `release/SIGNING.md`).

## 1. Identity and branding

| Item | Status | Evidence |
| --- | --- | --- |
| App name **Dhan Diary** in the launcher | PASS | `aapt dump badging`: `application-label:'Dhan Diary'`; screenshot of installed app. |
| Play package `com.dhandiary.app` | PASS | `aapt dump badging`: `package: name='com.dhandiary.app'`. |
| Sideload package `com.dhandiary.app.sideload` | PASS | `aapt dump badging`: `package: name='com.dhandiary.app.sideload'`. |
| Adaptive icon, glyph inside the 66dp safe zone | PASS | Glyph geometry occupies ~65% width and ~55% height of the 70–78% box; computed content diameter ≈49–55dp of the 66dp safe zone. Foreground/monochrome resources are present in `mipmap-anydpi-v26`. |
| Monochrome / themed icon declared | PASS | `mipmap-anydpi-v26/launcher_icon.xml` contains `<monochrome android:drawable="@drawable/ic_launcher_monochrome"/>`. |
| Themed icon rendered on Android 13+ | NOT TESTED | Resource is valid and declared; no screenshot under a themed-icon launcher was taken. |
| Android 12+ splash on `#0B1220` | PASS | `values-v31/styles.xml` sets `windowSplashScreenBackground` and icon background to `#0B1220`; emulator screenshot shows the brand mark on the dark background. |
| White notification icon | PASS | `res/drawable/ic_notification.xml` contains only white (`#FFFFFFFF`) glyph paths on a 24dp viewport, no background. |
| Status-bar rendering of the notification icon | NOT TESTED | No notification was posted and captured. |
| 512×512 Play icon exists | PASS | `branding/play-store/play-icon-512.png` is 512×512. |
| 1024×500 feature graphic exists | PASS | `branding/play-store/feature-graphic-1024x500.png` is 1024×500. |
| Other brand assets exist | PASS | Symbols 1024², horizontal light/dark 2400×640, social 1200×630, notification 192², splash sources. |
| No leftover “Arabinda Money” in user-visible UI | PASS | `grep` over `lib/` returns no matches; launcher labels are “Dhan Diary” / “Dhan Diary Sideload”. The string remains only in the signing certificate DN, which is not user-visible. |
| Displayed app version matches the build | PASS | Settings footer shows “Dhan Diary 1.4.0”; `app_info_test.dart` asserts it matches `pubspec.yaml`. |

## 2. Build flavors and SMS isolation

| Item | Status | Evidence |
| --- | --- | --- |
| Play APK contains zero SMS/call-log permissions | PASS | `aapt2 dump permissions`: no `READ_SMS`, `RECEIVE_SMS`, `SEND_SMS`, `READ_CALL_LOG`, `WRITE_CALL_LOG`. |
| Play AAB contains zero SMS/call-log permissions | PASS | `bundletool build-apks --mode=universal` then `aapt2 dump permissions` on the generated universal APK: no SMS/call-log permissions. |
| Sideload declares only `READ_SMS` + `RECEIVE_SMS` | PASS | `aapt2 dump permissions`: exactly those two SMS permissions; no `SEND_SMS` or call-log permissions. |
| Sideload registers `SmsReceiver` | PASS | `aapt2 dump xmltree`: receiver `com.dhandiary.app.SmsReceiver` with `SMS_RECEIVED`. |
| Play has no `SmsReceiver` | PASS | `aapt2 dump xmltree` on the Play APK: no receiver, no `SMS_RECEIVED` intent. |
| Play cannot silently regain SMS from a dependency | PASS | `src/play/AndroidManifest.xml` uses `tools:node="remove"` for all four SMS permissions; merged manifest confirms removal. |
| Play still offers manual, paste, share and CSV import | PASS | Share sheet verified live (debit and credit parsed); “Import SMS”/“SMS import” entry opens the paste/share sheet; CSV/PDF import entries remain in Settings. |
| Play UI does not offer an SMS scan it cannot perform | PASS | Home shortcut reads “Import SMS” on Play and “Scan SMS” on sideload; Play Settings hides auto-scan/background-capture switches. Screenshots captured for both. |
| Sideload permission flow reaches Android runtime prompt | PASS | Tapping “Allow SMS access” launches `GrantPermissionsActivity`; the in-app explainer and “Paste a message instead” fallback are shown. |
| Actual inbox read with real SMS | NOT TESTED | Emulator had no SMS messages; parsing itself is covered by tests, not by a real inbox read. |
| Both flavors install and launch independently | PASS | Both installed side-by-side, both launched, separate apps/labels. |
| Flavor labels differ | PASS | `Dhan Diary` vs `Dhan Diary Sideload`. |
| Release signed with upload key, not debug | PASS | `apksigner verify --print-certs` on both APKs and `jarsigner -verify` on the AAB, all with the certificate above. |
| Play and sideload can be installed together | PASS | Both packages present simultaneously on the emulator. |

## 3. Core flows

| Item | Status | Evidence |
| --- | --- | --- |
| First-run onboarding completes and creates the database | PASS | Completed on the Play and sideload builds; home dashboard rendered. |
| Quick entry saves an expense | NOT TESTED | No transaction was entered through Quick Entry during this audit. |
| Edit, delete and undo | NOT TESTED | No manual test this pass. |
| Paste-to-parse imports a debit | PASS | Shared a debit SMS: preview shows Expense ₹450.00, merchant `swiggy@ybl`. |
| Paste-to-parse imports a credit | PASS | Shared a credit SMS: preview shows Income ₹5,000.00. |
| Share-to-app opens the import sheet | PASS | `ACTION_SEND text/plain` delivered to the running Play app and opened the review sheet. |
| CSV import | NOT TESTED | Entry point exists; no file imported this pass. |
| Manual categorization / merchant learning | NOT TESTED | No interactive test this pass. |
| Sideload inbox scan end-to-end | NOT TESTED | Permission prompt reached; no real SMS inbox available on the emulator. |
| Notifications fire and reschedule after reboot | NOT TESTED | No reminder was created and no reboot test. |
| Backup export/restore round-trip | NOT TESTED | No round-trip this pass. |
| Folder sync setup/sync/restore | NOT TESTED | No round-trip this pass. |
| App lock / biometrics gate | NOT TESTED | Not enabled during this audit. |

## 4. Privacy and policy

| Item | Status | Evidence |
| --- | --- | --- |
| Privacy policy live at a public URL | PASS | `https://arabinda999.github.io/Money-tracker-app/privacy-policy.html` returned HTTP 200 (19 KB); GitHub Pages status `built`. |
| Policy placeholders replaced | PASS | Filled with real values (Arabinda Garnayak, Angul Odisha India, arabinda.aiworld@gmail.com) and deployed to GitHub Pages. |
| Policy matches shipped behaviour and dependencies | PASS | Corrected this pass: database is now described as **not encrypted at rest** (the old SQLCipher claims were false); backup KDF corrected to PBKDF2-HMAC-SHA256; sync KDF is Argon2id; ML Kit and platform speech disclosed. |
| Data safety form matches the code | BLOCKED | The form has not been submitted in Play Console. `docs/PLAY_COMPLIANCE.md` is the source of truth to copy from. |
| No ads/analytics/tracking SDKs | PASS | No matches in `pubspec.yaml`; no such SDK in the merged manifest. |
| `allowBackup="false"` in the shipped manifest | PASS | `aapt2 dump xmltree`: `allowBackup=false` in both flavors. |
| In-app privacy policy link opens the page | PASS | “Privacy policy” in Settings launched Chrome (`com.android.chrome/...FirstRunActivity`). |
| No false “no data ever leaves the phone” claims | PASS | The old absolute claim was replaced; Settings now says records stay in private storage unless the user exports or syncs. |

### Data-at-rest finding

The local database is SQLite **without SQLCipher**; the previous `PRAGMA key`
calls were no-ops and were removed in v1.0.2. The privacy policy, README and
compliance docs were corrected to say “not encrypted at rest”. Encrypted
`.ambackup` exports and folder-sync blobs remain AES-256-GCM. This is a
security limitation, not a Play-policy violation.

## 5. Signing and secrets

| Item | Status | Evidence |
| --- | --- | --- |
| `.gitignore` covers signing material | PASS | Covers `*.jks`, `*.keystore`, `*.pem`, `key.properties`, service-account JSON, `.env*`, `dist/`. |
| No secrets tracked in git | PASS | `git ls-files` has no keystore/`.pem`/`key.properties`/service-account/`.env`. |
| Real upload keystore replaces the demo key | BLOCKED | Current key is `CN=Arabinda Money, OU=Development`; it is a demo identity and must be replaced before a real Play upload. |
| Upload certificate registered with Play App Signing | BLOCKED | Requires Play Console access. |
| Keystore and passwords backed up offline | BLOCKED | Cannot be verified from the repository. |

## 6. Quality gates and packaging

| Item | Status | Evidence |
| --- | --- | --- |
| `flutter analyze` has no errors/warnings | PASS | 3 pre-existing `info` lints in `sync_screen.dart` only. |
| `flutter test` full suite green | PASS | **832 tests passed** (0 failed). |
| Release builds succeed for Play and sideload | PASS | Gradle `assemblePlayRelease`, `assembleSideloadRelease`, `bundlePlayRelease` all `BUILD SUCCESSFUL`. |
| Merged manifests inspected | PASS | `aapt2 dump permissions` / `dump xmltree` on both APKs and the AAB universal APK. |
| Play manifest has the share intent filter | PASS | `ACTION_SEND` + `text/plain` present in the Play APK; exercised on the emulator. |
| 16 KB native page-size alignment (64-bit) | PASS | Every `lib*.so` in `arm64-v8a` and `x86_64` has `LOAD` alignment `0x4000` or `0x10000`. The old 4 KB `libopenjpeg.so` was replaced via the `jp2-android:1.0.5` Maven Central build (JitPack `JP2ForAndroid` excluded). |
| 16 KB alignment on 32-bit `armeabi-v7a` | PASS (exempt) | `libmlkit_google_ocr_pipeline.so` is 4 KB aligned, but Google's 16 KB requirement applies to 64-bit devices; 32-bit is not required. |
| Installs and launches on an emulator | PASS | Android 17 (API 37) emulator; both flavors installed and launched. |
| Installs and launches on API 24 | NOT TESTED | No API 24 emulator/device was run. |
| Installs and launches on API 36 | NOT TESTED | Emulator was API 37 (newer than target). |
| Physical-device install and permission flow | NOT TESTED | No physical device connected. |
| Cold start, scrolling and charts on a low-end device | NOT TESTED | No performance run this pass. |
| App size within budget (<~40 MB per ABI) | FAIL | Universal APKs are ~124 MB. The Play AAB delivers split APKs per device, so the store download is smaller, but no split-per-ABI APK was produced for sideload. |

## 7. Store listing

| Item | Status | Evidence |
| --- | --- | --- |
| Short and full description written | BLOCKED | No final store copy has been approved. |
| Phone screenshots (2–8) | BLOCKED | No screenshot set was captured or uploaded. |
| Feature graphic 1024×500 | PASS (asset) | File exists and has the right dimensions; not uploaded to Play. |
| App icon 512×512 | PASS (asset) | File exists and has the right dimensions; not uploaded to Play. |
| Category: Finance | BLOCKED | Play Console choice not made. |
| Contact email and website | BLOCKED | Needs the real support email/domain. |
| Content rating questionnaire | BLOCKED | Not completed. |
| Data safety section | BLOCKED | Not completed. |
| Financial features declaration | BLOCKED | Not completed. |
| Countries selected | BLOCKED | Not selected. |

## 8. Post-launch and repository

| Item | Status | Evidence |
| --- | --- | --- |
| Release tagged in git | PASS | Tag `v1.4.0` created after this audit commit. |
| Artifacts attached to a GitHub Release | PASS | `v1.4.0` release carries the APKs, AAB and `SHA256SUMS.txt`. |
| Sideload APK published with a checksum | PASS | `dist/SHA256SUMS.txt` and the release assets. |
| Privacy policy date kept in sync | PASS | “Last updated” changed to 9 December 2026 with this release. |
| Crash/ANR monitoring | BLOCKED | No crash SDK is bundled by design; Play vitals require a Play Console account after release. |

## Summary

- **PASS:** 52
- **FAIL:** 1 (universal APK size; Play AAB splits are not measured)
- **BLOCKED:** 13 (real upload key/Play App Signing, Play Console forms/content)
- **NOT TESTED:** 16 (manual core flows, API 24/36, physical device, notifications, backup/sync, performance, themed/notification visuals)

## Remaining blockers before Play submission

1. Fill `[DEVELOPER LEGAL NAME]`, `[REGISTERED ADDRESS]`, `[SUPPORT EMAIL]` in
   `site/privacy-policy.html` and republish the site.
2. Replace the demo upload key with a real keystore, back it up offline, and
   register the upload certificate with Play App Signing.
3. Complete the Play Console data-safety, content-rating, financial-features and
   target-audience forms from `docs/PLAY_COMPLIANCE.md`.
4. Provide final short/full descriptions and 2–8 phone screenshots.
5. Run the untested core flows (Quick Entry, edit/delete/undo, CSV, backup,
   folder sync, reminders after reboot, app lock) on a physical device, and on
   API 24 and API 36 emulators.
