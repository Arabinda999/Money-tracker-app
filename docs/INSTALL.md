# Installing and updating Dhan Diary

Dhan Diary ships as two separate Android apps that can live side by side:

| | Play build | Sideload build |
| --- | --- | --- |
| Package (application ID) | `com.dhandiary.app` | `com.dhandiary.app.sideload` |
| Launcher label | Dhan Diary | Dhan Diary Sideload |
| Where to get it | Google Play | GitHub Releases (direct APK) |
| SMS inbox capture | Not declared | Opt-in |
| Update path | Play Store | New APK from GitHub, installed over the old one |
| Signing key | Release key (`676234b0…f02f9`) | Same release key |

Both are signed with the same release key. They never replace each other: the
Play build cannot update the Sideload build or vice versa, because Android keys
updates by package name. The Sideload app is the GitHub / direct-download app.

## Which APK should I download?

| File (current naming) | Use it when |
| --- | --- |
| `DhanDiary-sideload-vX.Y.Z-arm64-v8a.apk` | **Recommended** for almost every phone from the last ~8 years (64-bit ARM). About 44 MB. |
| `DhanDiary-sideload-vX.Y.Z-armeabi-v7a.apk` | Older 32-bit ARM phones. |
| `DhanDiary-sideload-vX.Y.Z-universal.apk` | Fallback if you are unsure about your phone's CPU (includes 32-bit + 64-bit ARM). Larger (~85 MB). |
| `DhanDiary-play-vX.Y.Z.aab` / `.apk` | Play Store bundle / Play-flavor APK for testing. Normal users should install Dhan Diary from Google Play. |

Older releases (≤ v1.5.1) used the names `DhanDiary-Sideload-Release.apk` and
`DhanDiary-Play-Release.apk`, and releases ≤ v1.3.1 used
`app-arm64-v8a-release.apk`. **Delete old copies** such as
`app-arm64-v8a-release (2).apk` or `DhanDiary-Sideload-Release (2).apk` from
your Downloads folder so you never install the wrong file.

Note: v1.1.0–v1.3.1 were published under the old package
`in.arabinda.moneytracker` ("Arabinda Money"), and v1.0.0 under
`com.dhandiary.app`. Those install *next to* current builds rather than
updating them. See [Moving data from an old package](#moving-data-from-an-old-package)
below.

## Verify the download before installing

Every release includes `SHA256SUMS.txt`. A partial or corrupted download is the
most common reason Android shows **"App not installed"** — Android reports it
as `INSTALL_PARSE_FAILED_NO_CERTIFICATES` because the APK Signature Scheme v2
integrity digest does not match the bytes on disk.

Windows (PowerShell), in the folder where you saved the APK:

```powershell
Get-FileHash .\DhanDiary-sideload-v1.5.2-arm64-v8a.apk -Algorithm SHA256
```

Compare the printed hash (case-insensitive) with the line for that file in
`SHA256SUMS.txt` on the release page. On macOS/Linux:

```bash
sha256sum DhanDiary-sideload-v1.5.2-arm64-v8a.apk
```

If it does not match: delete the file and download it again (prefer Wi-Fi).

## Why did my install fail?

Find the real error with adb (`adb install -r <apk>`) or on the phone from the
installer's "More details" / notification. The table maps every Android error
to its meaning and fix.

| Android error | What it means | Fix |
| --- | --- | --- |
| `INSTALL_PARSE_FAILED_NO_CERTIFICATES` — *"APK Signature Scheme v2: SHA-256 digest of contents did not verify"* | **Corrupted / incomplete download** or modified file. This was the actual cause of the reported "App not installed" in December 2026: the phone's copy of the APK had the right size but failed the v2 integrity check. | Delete the file, re-download the APK, verify its SHA-256 against `SHA256SUMS.txt`. The published asset is fine — a fresh download installs. |
| `INSTALL_PARSE_FAILED_NO_CERTIFICATES` — no signature / unsigned | The APK is not a signed release artifact (e.g. a debug or unsigned build). | Download the official asset from the GitHub release; never sideload local unsigned builds. |
| `INSTALL_FAILED_UPDATE_INCOMPATIBLE` | The installed app with the same package name is signed with a **different key**. | Export an encrypted backup from the old app, uninstall it, install the new APK, restore the backup. See [Key changed](#key-changed-backup--uninstall--install--restore). |
| `INSTALL_FAILED_VERSION_DOWNGRADE` | The APK's `versionCode` is lower than the installed app's. | Install the newest release, not an older APK. Do not install v1.5.1 over v1.5.2. |
| `INSTALL_FAILED_CONFLICTING_PROVIDER` | Another installed app declares the same ContentProvider authority. Dhan Diary's manifest declares no custom providers/authorities, so this would come from a third-party app. | Uninstall the conflicting third-party app (find it with `adb shell dumpsys package providers`). |
| `INSTALL_FAILED_DUPLICATE_PERMISSION` | Another app declares the same custom permission. Dhan Diary declares no custom permissions; both flavors are independent packages. | Uninstall the conflicting app, or report it if it is a Dhan Diary build. |
| `INSTALL_FAILED_NO_MATCHING_ABIS` | Wrong CPU architecture (e.g. the x86_64 emulator split on a phone). | Install the `arm64-v8a` or `universal` APK. Check with `adb shell getprop ro.product.cpu.abi`. |
| `INSTALL_FAILED_OLDER_SDK` | Phone is older than Android 7.0 (API 24, Dhan Diary's `minSdk`). | Not supported; use a newer device. |
| `INSTALL_FAILED_INSUFFICIENT_STORAGE` | Not enough free space (Android briefly needs roughly twice the APK size). | Free at least 300 MB (arm64 APK is ~44 MB, universal ~85 MB) and retry. |
| `INSTALL_FAILED_USER_RESTRICTED` / `INSTALL_CANCELED_BY_USER` | OEM installer blocked the install. | Allow "Install unknown apps" for the browser/file manager; on Xiaomi/Oppo/Realme/OnePlus/Vivo also enable "Install via USB" and turn off "Security check" / "Verify apps over USB" prompts where present. |
| `INSTALL_FAILED_VERIFICATION_FAILURE` / Play Protect block | Play Protect scans unknown developers. | Tap **More details → Install anyway**. A new app from a small developer has no reputation yet; the message is not a virus verdict. |
| `INSTALL_FAILED_INVALID_APK` | Truncated or mis-named file (for example an HTML error page saved as `.apk`). | Re-download; check the file size matches the release page. |

### Reading the error without a computer

- In the Android installer, tap **More details** (or expand the notification)
  under "App not installed".
- Some phones hide the reason: Settings → Apps → Special access → Install unknown
  apps → allow your **browser** and **Files** app, then retry.
- Wireless debugging: Settings → System → Developer options → Wireless
  debugging → *Pair device with pairing code*, then on a computer:
  `adb pair <ip:port> <code>` and `adb connect <ip:port>`, followed by
  `adb install -r <apk>`.

## Step 0 diagnosis (December 2026 incident)

Evidence captured from the phone (OnePlus CPH2691, Android 17 / SDK 37,
arm64-v8a) and the GitHub release assets:

| Check | Result | Conclusion |
| --- | --- | --- |
| Installed Dhan Diary packages before testing | None (`pm list packages --user all` had no `com.dhandiary.*` or `in.arabinda.*`) | Fresh-install failure, not an update/key mismatch |
| Phone copy `DhanDiary-Sideload-Release.apk` (v1.5.1) | Same 130,123,012 bytes as published, but SHA-256 `bf3e60a6…` ≠ published `795ff3de…` | The file on the phone differed from the published asset |
| `apksigner verify` on phone copy | `DOES NOT VERIFY` — v2 `CHUNKED_SHA256 digest mismatch` | Corrupted in transit or storage |
| `adb install -r` of phone copy | `INSTALL_PARSE_FAILED_NO_CERTIFICATES: Failed to collect certificates … using APK Signature Scheme v2: SHA-256 digest of contents did not verify` | **Root cause**: incomplete/corrupted download, shown to the user as "App not installed" |
| `adb install -r` of published v1.5.1 APK (local asset, SHA-256 `795FF3DE…`) | `Success`; `versionName=1.5.1 versionCode=12` | Published asset is valid |
| Old `app-arm64-v8a-release (2).apk` / `(3).apk` on phone | Byte-identical to v1.2.0 / v1.3.1 assets; install `Success` via adb | Old 55 MB APKs were intact; not the cause |
| Signing cert of v1.0.0, v1.1.0, v1.2.0, v1.3.1, v1.5.1 | All `676234b0…f02f9` (same release key) | No signature mismatch anywhere in the published history |
| Package IDs | v1.0.0 `com.dhandiary.app`; v1.1.0–v1.3.1 `in.arabinda.moneytracker`; v1.4.0+ Play `com.dhandiary.app`, Sideload `com.dhandiary.app.sideload` | Old packages install side by side; see migration below |

**Single root cause:** the APK file on the phone was corrupted/incomplete, so
its v2 signature integrity check failed and Android refused to install it. No
signing key change or bad build was involved.

## Key changed? Backup → uninstall → install → restore

If `adb install -r` reports `INSTALL_FAILED_UPDATE_INCOMPATIBLE`, the old
installed app uses a different key (for example a debug key or a key that was
lost). Android cannot update it in place — ever. **Do not uninstall until the
backup is saved and verified outside the app.**

1. Open the old app → **Settings → Encrypted backup → Create backup** (or
   **Profile → Data** on v1.5.1+). Choose a strong passphrase, save the
   `.ambackup` file somewhere outside the app (e.g. Downloads, then copy it to
   a computer or cloud drive you control). For old builds without encrypted
   backup, export CSV from Reports and keep a copy of the CSV off the phone.
2. Confirm the backup file exists and is non-empty (a few KB or more).
3. Uninstall the old app: Settings → Apps → Dhan Diary → Uninstall, or
   `adb uninstall <package>`.
4. Install the new APK (from the file manager or `adb install <apk>`).
5. Open the new app → **Settings → Encrypted backup → Restore backup** → pick
   the `.ambackup` file and enter the passphrase. Check accounts, transactions
   and a receipt/avatar are back.

The same flow is required when moving from an old package name
(`in.arabinda.moneytracker` or the pre-1.4 `com.dhandiary.app` sideload) to
`com.dhandiary.app.sideload`, because Android treats them as different apps.

## Moving data from an old package

- `in.arabinda.moneytracker` (v1.1.0–v1.3.1) and `com.dhandiary.app.sideload`
  (v1.4.0+) are **different apps**. Installing the new sideload APK does not
  remove or update the old one; both can be installed at once.
- Recommended: update the old app to its latest build that can still open your
  data, export an encrypted backup (or CSV), install the current sideload APK,
  restore the backup, verify the data, then uninstall the old app.
- Do not uninstall the old app first.

## Phone-side blockers (checklist)

- **Install unknown apps**: allow it for the browser used to download and for
  the Files/file manager used to open the APK.
- **Play Protect**: a "scan" warning for a new developer is expected; choose
  **More details → Install anyway** only for the APK whose SHA-256 you checked.
- **OEM restrictions** (OnePlus/Oppo/Realme/Xiaomi/Vivo): enable "Install via
  USB" / disable "Security check" for adb installs; accept the external-source
  prompt when opening from the file manager.
- **Second Space / work profile / other users**: an app installed in another
  user does not appear in yours. Check with
  `adb shell pm list packages --user all | grep -i -E "dhan|arabinda|money"`.
- **Uninstalled-but-data-kept**: some OEMs keep data after uninstall. Check
  with `adb shell pm list packages -u | grep dhan`; if `com.dhandiary.app.sideload`
  still appears with `-u`, remove leftover data with a full uninstall
  (`adb uninstall com.dhandiary.app.sideload`) before a clean install.
- **Storage**: keep at least ~300 MB free during installation.
- **Corrupted copies**: delete `(1)`, `(2)`, `(3)` duplicate APKs and old
  `app-*-release.apk` files from Downloads.

## ADB commands used for diagnosis

```bash
adb devices
adb install -r path/to/DhanDiary-sideload-vX.Y.Z-arm64-v8a.apk
adb shell getprop ro.product.cpu.abi
adb shell pm list packages | grep -i -E "dhan|arabinda|money"
adb shell pm list packages --user all | grep -i -E "dhan|arabinda|money"
adb shell pm list packages -u | grep -i dhan
adb shell dumpsys package com.dhandiary.app.sideload | grep -E "versionCode|versionName"

# Inspect an APK (Android SDK build-tools)
aapt2 dump badging app.apk | head -20
apksigner verify --verbose --print-certs app.apk
```

Expected signer certificate SHA-256:
`676234b01d676ffc75c7416aec8391e70dca1c1193e7a7f5763da001e21f02f9`.

## Phone checklist for a new release

- [ ] Backup file from the previous version exists outside the app and opens
      with its passphrase (Settings → About shows the expected package and
      fingerprint).
- [ ] **Fresh install** of the new arm64-v8a (or universal) APK succeeds.
- [ ] **Update in place** over the previous release succeeds with
      `adb install -r` and from the file manager; data is intact.
- [ ] **Coexistence**: Play and Sideload both installed and launchable.
- [ ] App opens past onboarding; Dashboard shows data.
- [ ] Quick add (FAB) saves a transaction.
- [ ] Reminders schedule and survive a reboot.
- [ ] Settings → Encrypted backup: create a backup and restore it.
- [ ] Settings → About shows the expected flavor, version, build, package and
      signing-cert SHA-256 prefix; Copy build info works.
- [ ] Sideload first-run notice appears once and "Back up before updating"
      opens the backup sheet; "Check for updates" opens the latest GitHub release.
