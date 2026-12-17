# Release signing — Dhan Diary

One release key signs every Dhan Diary artifact: Play AAB/APK (`com.dhandiary.app`)
and the Sideload APK (`com.dhandiary.app.sideload`). Android only allows an
in-place update when the new APK has the **same package name** and is signed
with the **same certificate**. Never rotate this key unless it is lost or
compromised — losing a key breaks in-place updates for every sideload user.

## Current release key

| Property | Value |
| --- | --- |
| Keystore file | `android/app/upload-keystore.jks` (**git-ignored**, never commit) |
| Properties file | `android/key.properties` (**git-ignored**, never commit) |
| Alias | `upload` |
| Key algorithm | RSA 2048 |
| Certificate DN | `CN=Arabinda Money, OU=Development, O=Arabinda Money, L=City, ST=State, C=US` |
| Certificate SHA-256 | `676234b01d676ffc75c7416aec8391e70dca1c1193e7a7f5763da001e21f02f9` |
| Certificate SHA-1 | `06:96:19:69:D5:F0:39:7B:A9:96:81:CE:EC:F0:F8:70:36:E3:40:2F` |
| Validity | until 2054-04-21 |

The same certificate sha-256 is recorded in
`scripts/release-expectations.properties` (`EXPECTED_CERT_SHA256`). Every
verification (`scripts/verify_apk.sh`, CI, tests) compares against that value,
and a test also checks the in-app constant.

`android/app/build.gradle.kts` reads `android/key.properties` when present,
otherwise the `RELEASE_STORE_FILE`, `RELEASE_STORE_PASSWORD`,
`RELEASE_KEY_ALIAS`, `RELEASE_KEY_PASSWORD` environment variables. If none are
set, a Gradle task-graph guard **fails every release build** before it starts,
so an unsigned or debug-signed APK cannot be produced. Release builds sign with
APK Signature Scheme **v2 + v3** (`enableV1Signing = false`, `enableV2Signing =
true`, `enableV3Signing = true`).

Check the installed/APK certificate at any time:

```powershell
$env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"
& "$env:LOCALAPPDATA\Android\sdk\build-tools\37.0.0\apksigner.bat" verify --verbose --print-certs .\dist\DhanDiary-sideload-v1.5.2-arm64-v8a.apk
```

Expected output includes:

```
Verifies
Verified using v2 scheme (APK Signature Scheme v2): true
Verified using v3 scheme (APK Signature Scheme v3): true
V2 Signer: certificate SHA-256 digest: 676234b01d676ffc75c7416aec8391e70dca1c1193e7a7f5763da001e21f02f9
```

The app's **Settings → About** shows the same certificate prefix (read from
Android's PackageManager for the installed build) and has a **Copy build info**
button.

## Keep two safe copies of the keystore

The keystore file and its passwords are the only way to publish updates that
install over existing sideload builds. Store **two independent backups**,
encrypted, outside this repository and outside your Downloads folder:

1. **Offline copy** — encrypted archive on a USB drive or external disk kept in
   a safe place (or a printed/paper copy of the passwords in a safe).
2. **Second location** — an attachment in a reputable password manager, or an
   encrypted archive uploaded to cloud storage you control with a long unique
   passphrase.

Each copy must include `upload-keystore.jks` **and** the store password, key
alias (`upload`) and key password. Do not store plain-text passwords next to
the keystore, never commit any of it, and never paste them into chat, issues or
screenshots.

What happens if the key is lost:

- **Sideload (`com.dhandiary.app.sideload`)**: you can no longer sign an APK
  that updates an installed copy. Existing users must export an encrypted
  backup (`.ambackup`) from the old app, uninstall it, install a new build signed
  with a new key, and restore the backup (`docs/INSTALL.md`). Every user has to
  do this once.
- **Play (`com.dhandiary.app`)**: with Play App Signing, Google holds the app
  signing key. Losing the upload key only requires an upload-key reset in Play
  Console. Without Play App Signing, losing the key means publishing a new app.

## Never commit

- `*.jks`, `*.keystore`, `*.p12`, `*.pfx`, `*.pepk`, `*.pem`
- `key.properties`, `.env*`, service-account JSON, API keys
- real user data or exported backups (`*.ambackup`)

These are in `.gitignore`. Verify before pushing:

```bash
git status --porcelain
git check-ignore -v android/app/upload-keystore.jks android/key.properties
```

## CI secrets (GitHub Actions)

`.github/workflows/release.yml` signs and publishes releases from four
repository secrets (Settings → Secrets and variables → Actions):

| Secret | Value |
| --- | --- |
| `RELEASE_KEYSTORE_BASE64` | Base64 of `android/app/upload-keystore.jks` (single line) |
| `RELEASE_STORE_PASSWORD` | `storePassword` from `android/key.properties` |
| `RELEASE_KEY_ALIAS` | `keyAlias` (`upload`) |
| `RELEASE_KEY_PASSWORD` | `keyPassword` from `android/key.properties` |

Set them locally without echoing values into shell history:

```powershell
# Copy the keystore as one-line base64 into the clipboard, then paste at gh's hidden prompt
[Convert]::ToBase64String([IO.File]::ReadAllBytes("android\app\upload-keystore.jks")) | Set-Clipboard
gh secret set RELEASE_KEYSTORE_BASE64 -R Arabinda999/Money-tracker-app
# Clear clipboard afterwards
Set-Clipboard -Value " "

# gh prompts for the value without echo:
gh secret set RELEASE_STORE_PASSWORD -R Arabinda999/Money-tracker-app
gh secret set RELEASE_KEY_ALIAS -R Arabinda999/Money-tracker-app
gh secret set RELEASE_KEY_PASSWORD -R Arabinda999/Money-tracker-app
gh secret list -R Arabinda999/Money-tracker-app
```

The workflow writes the decoded keystore to `android/app/upload-keystore.jks`
and a temporary `android/key.properties` inside the runner only, builds,
verifies (`scripts/verify_apk.sh`), uploads checksums, runs the emulator
install matrix, and publishes the GitHub release. Until the four secrets exist
it stops after a warning and publishes nothing (use the local release steps in
`docs/RELEASING.md`).

## Play App Signing

1. Keep **Use Google Play App Signing** enabled in Play Console.
2. Upload `DhanDiary-play-vX.Y.Z.aab`; Google re-signs with the app signing key
   it holds.
3. The upload key above is only used to sign the bundle you upload.
4. Never reuse this keystore for another app.
