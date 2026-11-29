# Build & Install Guide

Machine: Windows 10/11, Flutter 3.44.8, Android SDK 36.1.0, JDK via Android Studio JBR.

## One-time setup (already done ✅)
```powershell
flutter doctor --android-licenses   # all accepted
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # regenerates drift code
```
If Drift build hangs after a clean clone, re-run the build_runner line above.

## Run on the emulator
```powershell
cd arabinda_money
flutter emulators --launch flutter_emulator   # or: Small_Phone
flutter run
```

## Run on your Android phone (USB)
1. On the phone: **Settings → About phone → tap "Build number" 7 times** to enable
   Developer options. Then **Settings → Developer options → enable USB debugging**.
2. Plug in via USB, choose **File transfer/MTP** if asked, and accept the
   "Allow USB debugging" dialog on the phone.
3. ```powershell
   flutter devices        # confirm your phone shows up
   flutter run            # debug run, hot-reload enabled
   ```

## Build a release APK and install it
```powershell
flutter build apk --release
# Output: build\app\outputs\flutter-apk\app-release.apk

# Install to a connected phone:
adb install -r build\app\outputs\flutter-apk\app-release.apk

# Or copy the APK to the phone (WhatsApp/Drive/USB) and tap to install
# (allow "install from unknown sources" when prompted).
```

Optionally build a smaller per-ABI APK:
```powershell
flutter build apk --release --split-per-abi
# app-armeabi-v7a.apk (older phones), app-arm64-v8a.apk (most modern phones)
```

## Troubleshooting
| Symptom | Fix |
|---|---|
| `adb` not recognized | use full path: `C:\Users\<you>\AppData\Local\Android\sdk\platform-tools\adb.exe`, or add platform-tools to PATH |
| Phone shows "unauthorized" | accept the RSA prompt on the phone; revoke + re-enable USB debugging if stuck |
| `flutter run` can't find device | enable USB debugging, switch cable/port, run `adb kill-server; adb start-server` |
| Gradle/JDK errors | `flutter config --jdk-dir="C:\Program Files\Android\Android Studio\jbr"` |
| License errors | `flutter doctor --android-licenses` |
| App icon shows default Flutter | planned in the Polish phase (flutter_launcher_icons) |
