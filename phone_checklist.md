# 📱 Phone checklist – confirm the fix

1. **Install the new release APK**  
   - Download `app-release.apk` from the GitHub release page.  
   - On device: `Settings → Apps → Money‑Tracker → Uninstall` (if you have a debug build or a different‑signed build).  
   - Install the new APK (`adb install -r app-release.apk` or manual install).  

2. **Verify version**  
   - Open **Settings → About app** → **Version 1.0.2** (code 3).  

3. **Cold‑start test**  
   - Close the app (swipe away from recent‑apps).  
   - Open it again.  
   - You should see the **onboarding screen** (“Namaste”, “Welcome to your private money diary”).  
   - The app should **not** stay on the brand splash forever.  

4. **Recovery test**  
   - If you ever see a “Could not open your data” screen, tap **Retry**.  
   - Your existing data is still there; the app will continue normally.  

5. **Logcat sanity check** (optional)  
   - Run `adb logcat -d` after a fresh launch.  
   - No lines containing `BackgroundIsolateBinaryMessenger`, `Unhandled exception`, `FATAL EXCEPTION`, or `file is not a database`.  

6. **Backup sanity**  
   - If you have a prior backup (`.ambackup`), you can restore it later – the fix does **not** affect backup compatibility.  

7. **Signing‑key note**  
   - The release is signed with the **same key** as v1.0.1, so upgrading from the official v1.0.1 release works without uninstall.  
   - If you are moving from a **debug** build or a build signed with a different key, you must uninstall first (data loss).  

✅ All checks passed → the app now starts reliably and you can safely upgrade over v1.0.1.