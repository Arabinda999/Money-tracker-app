## Dhan Diary 1.5.2 — install reliability, smaller APK, build identity

### Why "App not installed" happened (root cause)

The APK downloaded on the phone was **corrupted / incomplete**. Android rejected it with:

```
INSTALL_PARSE_FAILED_NO_CERTIFICATES: Failed to collect certificates ... using APK Signature Scheme v2: SHA-256 digest of contents did not verify
```

The file had the same size as the published asset but a different SHA-256, so its signature integrity check failed and the installer showed only "App not installed". The published APK, every earlier release APK and the release signing key were valid — there was **no signing mismatch and no bad build**. A fresh download of the published asset installs normally (verified with `adb install -r` on the phone).

**If you saw this error:** delete the old APK from Downloads (including copies named `(1)`, `(2)`, `(3)`), download again, check the SHA-256 below, then install.

### What changed

- **Smaller APKs.** R8 minification + resource shrinking enabled, APK Signature Scheme v3 added alongside v2, and unused BouncyCastle resources trimmed. The arm64-v8a split drops from 54.1 MB to **44.0 MB** (armeabi-v7a 48.5 MB → 38.4 MB).
- **Clear file names + checksums.** Every asset now carries its version and ABI, and `SHA256SUMS.txt` is attached to the release.
- **Verification everywhere.** `scripts/verify_apk.sh` checks signature, signing certificate SHA-256, package name, version name, split-per-ABI versionCode, min/target SDK, ABIs and non-debuggable for each APK, and the JAR signature/certificate for the Play AAB. The GitHub release workflow runs the same checks, refuses a build number that is not higher than the previous tag, and runs an emulator update/fresh/coexistence test matrix.
- **Settings → About build identity:** app name, flavor, version, build number, package name and signing certificate SHA-256 prefix (read from the installed package), with **Copy build info**.
- **Sideload first-run notice:** explains how updates work (same developer key, complete download) with a **Back up before updating** button, plus a Sideload-only **Check for updates** link to the latest GitHub release.
- **Docs:** `docs/INSTALL.md`, `docs/SIGNING.md`, `docs/RELEASING.md`.

### Which file to download

| File | Use |
| --- | --- |
| `DhanDiary-sideload-v1.5.2-arm64-v8a.apk` | **Recommended** for nearly all phones (~44 MB) |
| `DhanDiary-sideload-v1.5.2-armeabi-v7a.apk` | Older 32-bit ARM phones (~38 MB) |
| `DhanDiary-sideload-v1.5.2-universal.apk` | Fallback if unsure of the phone's CPU (~87 MB) |
| `DhanDiary-play-v1.5.2.aab` / `.apk` | Play Store bundle / Play-flavor APK |

### Updating from 1.5.1

Install the new sideload APK over the old one — data is kept. It is signed with the same release key, and the arm64 split has versionCode 2013 (> 2012), universal 13 (> 12). **Back up first** (Settings → Encrypted backup) as with any update. If you used a pre-1.4.0 build (`in.arabinda.moneytracker`), that is a different package and installs alongside; export a backup from it and restore into the new app (see `docs/INSTALL.md`).

### Build identity

- Play: `com.dhandiary.app` — Sideload: `com.dhandiary.app.sideload`
- versionName **1.5.2**, build **13** (splits: armeabi-v7a 1013, arm64-v8a 2013, x86_64 4013)
- Signing certificate SHA-256: `676234B01D676FFC75C7416AEC8391E70DCA1C1193E7A7F5763DA001E21F02F9` (unchanged)
- minSdk 24 (Android 7.0), targetSdk 36; arm64-v8a + armeabi-v7a in universal

### Verification

- `flutter analyze`: 0 errors, 0 warnings (info lints only, same baseline)
- `flutter test`: 869 passing (includes new build-identity and sideload-notice tests)
- `scripts/verify_apk.sh`: every published artifact passes
- Emulator (x86_64, Android 15) install matrix: update in place over 1.5.1 (versionCode 12 → 4013), fresh install, Play + Sideload coexistence
- Phone (OnePlus, Android 17, arm64-v8a): `adb install -r` update over 1.5.1, fresh install, launch, Settings → About identity, first-run notice

### Artifacts

| File | Size | SHA-256 |
| --- | --- | --- |
| `DhanDiary-sideload-v1.5.2-arm64-v8a.apk` | 44.0 MB (46,170,967 bytes) | `03fd923dbb5eea8486d196c5fc8932ebcb7f7192e705d0eccf6d877a1ef1cd4e` |
| `DhanDiary-sideload-v1.5.2-armeabi-v7a.apk` | 38.4 MB (40,303,269 bytes) | `b8eb798c724bf9cd7e013f11359ab436b2fc90c826eb44265ae445bab57847dd` |
| `DhanDiary-sideload-v1.5.2-universal.apk` | 86.9 MB (91,123,576 bytes) | `70e2776578b1b1863a9f422a79214ec1e0717e37867ebb314d3769ea66ca5d0b` |
| `DhanDiary-play-v1.5.2.aab` | 94.0 MB (98,549,760 bytes) | `a82620f6acc7c0f0bed0a52fbe8fc52b235fb45c746fea78a93136c4ad6b8e1c` |
| `DhanDiary-play-v1.5.2.apk` | 114.1 MB (119,614,898 bytes) | `a57a8f727cbe5cadef4451c0000333a4267f3e91d5670be64a4bd795834c7130` |
| `SHA256SUMS.txt` | — | lists all of the above |

Verify on Windows: `Get-FileHash .\DhanDiary-sideload-v1.5.2-arm64-v8a.apk -Algorithm SHA256`
