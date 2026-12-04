# Release startup smoke test (Windows / PowerShell).
#
# Builds the release APK, installs it on the first connected Android device or
# emulator, cold-starts it, and fails if the app does not reach the foreground
# or if the startup crash signature appears in logcat.
#
# Usage:
#   pwsh tool/smoke_test_release.ps1
#   pwsh tool/smoke_test_release.ps1 -Adb "C:\path\to\adb.exe"

param(
    [string]$Adb = "$env:LOCALAPPDATA\Android\sdk\platform-tools\adb.exe",
    [string]$AppId = "in.arabinda.moneytracker",
    [string]$Activity = "in.arabinda.moneytracker/in.arabinda.arabinda_money.MainActivity",
    [int]$WaitSeconds = 12
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path $Adb)) {
    throw "adb not found at '$Adb'. Pass -Adb <path>."
}

Write-Host "==> flutter build apk --release"
flutter build apk --release
if ($LASTEXITCODE -ne 0) { throw "Release build failed." }

$apk = "build\app\outputs\flutter-apk\app-release.apk"
if (-not (Test-Path $apk)) { throw "APK not found at $apk" }

Write-Host "==> adb install -r $apk"
& $Adb install -r $apk
if ($LASTEXITCODE -ne 0) { throw "Install failed (signature mismatch? uninstall is destructive — see release notes)." }

Write-Host "==> cold start"
& $Adb logcat -c
& $Adb shell am force-stop $AppId
& $Adb shell am start -n $Activity

Start-Sleep -Seconds $WaitSeconds

$focus = (& $Adb shell dumpsys window) | Select-String -Pattern "mCurrentFocus"
Write-Host "Focus: $focus"

$bad = (& $Adb logcat -d) | Select-String -Pattern `
    "BackgroundIsolateBinaryMessenger|Unhandled exception|FATAL EXCEPTION|file is not a database"

if ($bad) {
    Write-Host "FAIL: startup exception detected in logcat:" -ForegroundColor Red
    $bad | ForEach-Object { Write-Host $_ }
    exit 1
}

if ($focus -notmatch [regex]::Escape($AppId)) {
    Write-Host "FAIL: app is not the focused window after $WaitSeconds s (stuck on splash?)" -ForegroundColor Red
    exit 1
}

Write-Host "OK: release build launched and reached the foreground." -ForegroundColor Green
