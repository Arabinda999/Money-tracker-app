# Releasing Dhan Diary

Every release follows these steps. Never skip verification, never reuse a
version/build number, and never re-upload different bytes under an existing
version.

## Versioning and versionCode

- `pubspec.yaml`: `version: X.Y.Z+N` (`versionName` = `X.Y.Z`, build number = `N`).
  `lib/core/constants/app_info.dart` must match (`appVersion`, `appBuildNumber`);
  `test/app_info_test.dart` enforces it.
- Git tag: `vX.Y.Z`.
- **versionCode** is `N` for universal APKs and Play builds, and
  `ABI offset × 1000 + N` for `--split-per-abi` sideload APKs:

  | Artifact | versionCode |
  | --- | --- |
  | universal sideload / Play APK / Play AAB | `N` |
  | `armeabi-v7a` split | `1000 + N` |
  | `arm64-v8a` split | `2000 + N` |
  | `x86_64` split (emulator only) | `4000 + N` |

- `N` must be strictly greater than every previously published build number
  (v1.4.0 = 10, v1.5.0 = 11, v1.5.1 = 12, v1.5.2 = 13, …). The CI workflow
  fails if `N` is not greater than the previous `v*` tag's build number.
- Package IDs are fixed forever: `com.dhandiary.app` (Play) and
  `com.dhandiary.app.sideload` (Sideload). Changing either breaks updates and
  Play registrations.

## Release steps

1. **Branch** from up-to-date `main` (`fix/...` or `release/...`).
2. **Bump the version**: `pubspec.yaml` and `lib/core/constants/app_info.dart`
   (`appVersion` + `appBuildNumber`).
3. **Update `CHANGELOG.md`**, `release-notes.md`, and `README.md` download
   names if they mention the previous version.
4. **Analyze and test before building:**
   ```bash
   flutter analyze --no-fatal-infos   # 0 errors/warnings; infos are the baseline
   flutter test                       # must be all green
   ```
5. **Clean build (release mode):**
   ```powershell
   $env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"
   flutter clean
   flutter pub get
   flutter test

   # Sideload: per-ABI splits + phone-ABI universal fallback
   flutter build apk --release --split-per-abi --flavor sideload
   flutter build apk --release --flavor sideload --target-platform android-arm,android-arm64
   # Play: AAB (and APK for side-by-side testing)
   flutter build appbundle --release --flavor play
   flutter build apk --release --flavor play
   ```
6. **Stage assets in `dist/`** with release names:
   ```
   DhanDiary-sideload-vX.Y.Z-arm64-v8a.apk
   DhanDiary-sideload-vX.Y.Z-armeabi-v7a.apk
   DhanDiary-sideload-vX.Y.Z-universal.apk
   DhanDiary-play-vX.Y.Z.aab
   DhanDiary-play-vX.Y.Z.apk
   SHA256SUMS.txt
   ```
7. **Verify every artifact** (signature, cert SHA-256, package, versionName,
   versionCode rule, SDKs, ABIs, not debuggable, AAB JAR signature):
   ```bash
   bash scripts/verify_apk.sh dist/*.apk dist/*.aab
   # Git Bash on Windows: "C:\Program Files\Git\bin\bash.exe" scripts/verify_apk.sh ...
   sha256sum dist/*.apk dist/*.aab > dist/SHA256SUMS.txt
   ```
   `scripts/verify_apk.sh` reads expected values from `pubspec.yaml` and
   `scripts/release-expectations.properties`. A non-zero exit blocks the
   release.
8. **Install matrix on a clean emulator** (update in place with data, fresh
   install, Play + Sideload coexistence). For the emulator use the x86_64 split
   and the universal Play APK:
   ```bash
   flutter build apk --release --split-per-abi --flavor sideload   # provides x86_64 split
   gh release download <previous-tag> -p '*sideload*universal*.apk' -D prev --clobber
   ADB="$LOCALAPPDATA/Android/sdk/platform-tools/adb.exe" \
   bash scripts/test_install_matrix.sh \
     --previous prev/DhanDiary-sideload-vPREV-universal.apk \
     --new build/app/outputs/flutter-apk/app-x86_64-sideload-release.apk \
     --play dist/DhanDiary-play-vX.Y.Z.apk
   ```
   The script installs the previous release, launches it so the encrypted
   database exists, installs the new APK with `adb install -r`, asserts the
   versionCode increased and (with root adb on the emulator) the private
   database hash is unchanged, then launches the app. Then fresh install,
   then coexistence.
9. **Phone checklist** (`docs/INSTALL.md`): install the arm64-v8a split on the
   phone with `adb install -r` and through the file manager; update over the
   previous sideload build and confirm data survives; check Settings → About
   shows the new version/package/fingerprint; quick add; reminders; backup;
   first-run notice and Check for updates.
10. **Commit, push, PR, merge** `fix/...` into `main`.
11. **Tag and publish:**
    ```bash
    git tag -a vX.Y.Z -m "Dhan Diary X.Y.Z" <merge-commit>
    git push origin vX.Y.Z
    ```
    With the four release secrets configured (`docs/SIGNING.md`), the
    **Release** workflow builds, verifies, runs the emulator install matrix and
    publishes the GitHub release automatically. Without secrets, publish
    locally:
    ```bash
    gh release create vX.Y.Z dist/* --title "Dhan Diary X.Y.Z" \
      --notes-file release-notes.md --verify-tag
    ```

## What the release workflow checks

`.github/workflows/release.yml` (on `v*` tag push or manual dispatch):

- tag equals `v<versionName>` and build number is greater than the previous tag's;
- secrets present (otherwise warns and stops);
- `flutter analyze --no-fatal-infos` and `flutter test`;
- builds sideload splits + universal + Play APK/AAB and signs with the release key;
- `scripts/verify_apk.sh` on every artifact (package, cert SHA-256, versionCode
  scheme, SDKs, ABIs);
- writes `SHA256SUMS.txt` and uploads artifacts to the GitHub release;
- runs `scripts/test_install_matrix.sh` on an Android emulator (update in place,
  fresh install, coexistence).

`scripts/verify_apk.sh` can be run locally at any time and never needs secrets.

## APK size

R8 minification + resource shrinking is enabled (`isMinifyEnabled = true`,
`isShrinkResources = true`; keep rules in `android/app/proguard-rules.pro`).
For v1.5.2 the per-ABI breakdown is:

| Component | arm64-v8a split (approx.) |
| --- | --- |
| `libapp.so` (Dart AOT) + `libflutter.so` (engine) | 24.0 MB |
| `libmlkit_google_ocr_pipeline.so` + `assets/mlkit-google-ocr-models` (on-device OCR) | 12.1 MB |
| `libsqlite3.so` (SQLCipher) + other native libs | 1.8 MB |
| Dex + resources + Flutter assets/fonts | ~6 MB |
| **Total arm64-v8a APK** | **~44 MB** (was 54.1 MB before R8) |

The remaining floor is dominated by the Flutter engine and ML Kit on-device OCR.
Universal adds the 32-bit ARM libs (~85 MB total). The arm64-v8a split is the
recommended download.

## Rollback / incident rules

- Never delete or replace an already-published asset; upload a new version
  with a higher build number instead.
- If a build is broken, mark the release as pre-release, publish `X.Y.Z+1` with
  the fix, and note it in `CHANGELOG.md` and the release notes.
- If an install fails, capture `adb install -r` output first and map it via the
  table in `docs/INSTALL.md` before changing anything.
