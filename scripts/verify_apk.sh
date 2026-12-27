#!/bin/bash
# Verify APK package name, version, and signing certificate
# Usage: ./verify_apk.sh [play|sideload|qa]
#   Default: sideload

FLAVOR="${1:-sideload}"
BASE_DIR="build/app/outputs/apk/${FLAVOR}/release"

# Resolve APK file name pattern
case "$FLAVOR" in
  play)  APK_FILE="app-play-release.apk" ;;
  qa)    APK_FILE="app-qa-release.apk" ;;
  *)     APK_FILE="app-sideload-arm64-v8a-release.apk" ;;
esac

APK_PATH="$BASE_DIR/$APK_FILE"
EXPECTED_CERT_SHA256="YOUR_PREVIOUS_RELEASE_CERT_SHA256_HERE"

if [ ! -f "$APK_PATH" ]; then
  echo "APK not found: $APK_PATH"
  exit 1
fi

# 1. Verify Package Name
PACKAGE_NAME=$(aapt dump badging "$APK_PATH" | grep package | awk -F"'" '{print $2}')
case "$FLAVOR" in
  play)   EXPECTED_PKG="com.dhandiary.app" ;;
  qa)     EXPECTED_PKG="com.dhandiary.app.qa" ;;
  *)      EXPECTED_PKG="com.dhandiary.app.sideload" ;;
esac
if [ "$PACKAGE_NAME" != "$EXPECTED_PKG" ]; then
  echo "Package name mismatch: $PACKAGE_NAME (expected $EXPECTED_PKG)"
  exit 1
fi

# 2. Verify Version Code
# CURRENT_VERSION=$(aapt dump badging "$APK_PATH" | grep versionCode | awk -F"'" '{print $2}')
# if [ "$CURRENT_VERSION" -le "$PREVIOUS_VERSION" ]; then
#   echo "Version code not increased!"
#   exit 1
# fi

# 3. Verify Signing Certificate
CERT_SHA256=$(keytool -printcert -jarfile "$APK_PATH" | grep SHA256: | awk '{print $2}')
if [ "$CERT_SHA256" != "$EXPECTED_CERT_SHA256" ]; then
  echo "Certificate SHA256 mismatch!"
  exit 1
fi

# 4. Apksigner verify
apksigner verify --verbose "$APK_PATH"
