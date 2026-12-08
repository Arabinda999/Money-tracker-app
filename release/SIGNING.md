# Release signing — Dhan Diary

This document describes how release builds are signed, how to rotate keys
safely, and what must never be committed.

## Key layout

| File | Purpose | Committed? |
| --- | --- | --- |
| `android/app/upload-keystore.jks` | Upload key (used by `flutter build`). | **No** — gitignored. |
| `android/key.properties` | Keystore passwords and alias. | **No** — gitignored. |
| `release/upload_certificate.pem` | Public certificate for the upload key (safe to share). | Gitignored by `*.pem`; keep it privately if needed. |
| Google Play App Signing | Google-held app signing key. | Managed by Google. |

`android/app/build.gradle.kts` reads `key.properties` if present. Otherwise it
falls back to `RELEASE_STORE_FILE`, `RELEASE_STORE_PASSWORD`,
`RELEASE_KEY_ALIAS`, `RELEASE_KEY_PASSWORD` environment variables / Gradle
properties. If none are present, a task-graph guard **fails every release
build** so a debug key can never be shipped.

## Current upload key

```
Alias:    upload
Store:    android/app/upload-keystore.jks
```

> ⚠️ The keystore currently in this working tree was created with the
> development password `android` and a placeholder identity. **Replace it with
> a real upload key before the first Play upload**, then delete the old file.
> The certificate fingerprint must be registered with Play App Signing.

To create a real upload key:

```powershell
& "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" `
  -genkeypair -v `
  -keystore android/app/upload-keystore.jks `
  -alias upload `
  -keyalg RSA -keysize 4096 -validity 10000 `
  -dname "CN=<Your Name>, O=<Your Organisation>, C=IN"
```

Then update `android/key.properties`:

```properties
storePassword=<strong password>
keyPassword=<strong password>
keyAlias=upload
storeFile=../app/upload-keystore.jks
```

Export the public certificate for your records:

```powershell
& "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" `
  -exportcert -rfc -alias upload `
  -keystore android/app/upload-keystore.jks `
  -file release/upload_certificate.pem
```

## Play App Signing

1. In Play Console, choose **Use Google Play App Signing** when creating the
   app.
2. Upload the **AAB** (`dist/DhanDiary-Play-Release.aab`). Play re-signs it with
   the app signing key it holds.
3. Keep a secure offline backup of the upload keystore **and** its passwords.
   Losing the upload key means requesting an upload-key reset from Google.
4. Never reuse this keystore for a different app.

## The sideload flavor

`com.dhandiary.app.sideload` is signed with the same upload key here, but it is
distributed outside Play. It can be signed with a separate key if desired; it
does not need to match the Play app signing identity.

## Build commands

```powershell
$env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"

flutter build appbundle  --release --flavor play
flutter build apk        --release --flavor play
flutter build apk        --release --flavor sideload
```

Outputs (from the repo root):

```
build/app/outputs/bundle/playRelease/app-play-release.aab
build/app/outputs/flutter-apk/app-play-release.apk
build/app/outputs/flutter-apk/app-sideload-release.apk
```

## What must never be committed

- `*.jks`, `*.keystore`, `*.p12`, `*.pfx`, `*.pepk`
- `key.properties`, `*.pem`
- service-account JSON, `.env` files, API keys
- real user documents or exported backups (`*.ambackup`)

These patterns are enforced in `.gitignore`. Verify before pushing:

```powershell
git status --porcelain
git check-ignore -v android/app/upload-keystore.jks android/key.properties
```
