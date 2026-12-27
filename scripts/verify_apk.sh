#!/bin/bash
# Verify APK package name, version, and signing certificate

APK_DIR="build/app/outputs/apk/sideload/release"
APK_FILE="$APK_DIR/app-sideload-arm64-v8a-release.apk"
EXPECTED_CERT_SHA256="YOUR_PREVIOUS_RELEASE_CERT_SHA256_HERE"

if [ ! -f "$APK_FILE" ]; then
  echo "APK not found!"
  exit 1
fi

# 1. Verify Package Name
PACKAGE_NAME=$(aapt dump badging "$APK_FILE" | grep package | awk -F"'" '{print $2}')
if [ "$PACKAGE_NAME" != "com.arabinda.money_tracker" ]; then
  echo "Package name mismatch: $PACKAGE_NAME"
  exit 1
fi

# 2. Verify Version Code
# Logic: Compare with previous version code. 
# Assume we store last version code in a file.
# CURRENT_VERSION=$(aapt dump badging "$APK_FILE" | grep versionCode | awk -F"'" '{print $2}')
# if [ "$CURRENT_VERSION" -le "$PREVIOUS_VERSION" ]; then
#   echo "Version code not increased!"
#   exit 1
# fi

# 3. Verify Signing Certificate
CERT_SHA256=$(keytool -printcert -jarfile "$APK_FILE" | grep SHA256: | awk '{print $2}')
if [ "$CERT_SHA256" != "$EXPECTED_CERT_SHA256" ]; then
  echo "Certificate SHA256 mismatch!"
  exit 1
fi

# 4. Apksigner verify
apksigner verify --verbose "$APK_FILE"
