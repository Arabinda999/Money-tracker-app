#!/usr/bin/env bash
# Verify Dhan Diary release artifacts (APK / AAB) before publishing.
#
# Usage:
#   scripts/verify_apk.sh dist/DhanDiary-sideload-v1.5.2-arm64-v8a.apk \
#                         dist/DhanDiary-sideload-v1.5.2-universal.apk \
#                         dist/DhanDiary-play-v1.5.2.aab
#
# Options:
#   --version X.Y.Z   Expected versionName (default: from pubspec.yaml)
#   --build N         Expected build number / base versionCode (default: pubspec)
#   --kind K          Force artifact kind: sideload | play | aab
#
# What it checks:
#   * APK: signature verifies (APK Signature Scheme v2/v3), signer cert
#     SHA-256 matches EXPECTED_CERT_SHA256, package name matches the flavor,
#     versionName matches, versionCode matches the split-per-ABI offset scheme
#     (universal = build number, armeabi-v7a = 1000+N, arm64-v8a = 2000+N,
#     x86_64 = 4000+N), minSdk/targetSdk, native ABIs, not debuggable.
#   * AAB: JAR signature verifies, signer cert SHA-256 matches, base module
#     entries exist.
# Works in Git Bash on Windows and bash on Linux/macOS/CI.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
EXPECTATIONS="$ROOT/scripts/release-expectations.properties"
# shellcheck source=/dev/null
source "$EXPECTATIONS"

VERSION=""
BUILD=""
FORCED_KIND=""
FILES=()

usage() {
  sed -n '2,22p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --version) VERSION="${2:-}"; shift 2 ;;
    --build|--version-code) BUILD="${2:-}"; shift 2 ;;
    --kind) FORCED_KIND="${2:-}"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    -*) echo "verify_apk: unknown option: $1" >&2; exit 2 ;;
    *) FILES+=("$1"); shift ;;
  esac
done

if [[ ${#FILES[@]} -eq 0 ]]; then
  usage >&2
  exit 2
fi

# --- expected version from pubspec.yaml unless overridden --------------------
if [[ -z "$VERSION" || -z "$BUILD" ]]; then
  pub_line="$(grep -E '^version:[[:space:]]*' "$ROOT/pubspec.yaml" | head -1)"
  pub_ver="$(echo "$pub_line" | sed -E 's/^version:[[:space:]]*([^+]+)\+([0-9]+).*/\1/')"
  pub_build="$(echo "$pub_line" | sed -E 's/^version:[[:space:]]*([^+]+)\+([0-9]+).*/\2/')"
  [[ -z "$VERSION" ]] && VERSION="$pub_ver"
  [[ -z "$BUILD" ]] && BUILD="$pub_build"
fi
if [[ -z "$VERSION" || -z "$BUILD" ]]; then
  echo "verify_apk: could not determine version/build from pubspec.yaml" >&2
  exit 2
fi

# --- locate Android SDK build-tools + Java ----------------------------------
to_posix() {
  if command -v cygpath >/dev/null 2>&1; then cygpath -u "$1"; else echo "$1"; fi
}

SDK=""
sdk_candidates=()
[[ -n "${ANDROID_HOME:-}" ]] && sdk_candidates+=("$ANDROID_HOME")
[[ -n "${ANDROID_SDK_ROOT:-}" ]] && sdk_candidates+=("$ANDROID_SDK_ROOT")
if [[ -f "$ROOT/android/local.properties" ]]; then
  raw="$(grep -E '^sdk\.dir=' "$ROOT/android/local.properties" | head -1 | cut -d= -f2- || true)"
  raw="${raw//\\\\/\\}"
  raw="${raw//\\:/:}"
  if [[ "$raw" =~ ^[A-Za-z]: ]]; then raw="$(to_posix "$raw")"; fi
  [[ -n "$raw" ]] && sdk_candidates+=("$raw")
fi
if [[ -n "${LOCALAPPDATA:-}" ]]; then
  sdk_candidates+=("$(to_posix "$LOCALAPPDATA/Android/sdk")")
fi
sdk_candidates+=("$HOME/Android/Sdk" "$HOME/Library/Android/sdk" "/usr/local/lib/android/sdk" "/opt/android-sdk")
for d in "${sdk_candidates[@]}"; do
  if [[ -d "$d/build-tools" ]]; then SDK="$d"; break; fi
done

BT=""
if [[ -n "$SDK" ]]; then
  while IFS= read -r v; do
    if [[ -f "$SDK/build-tools/$v/aapt2" || -f "$SDK/build-tools/$v/aapt2.exe" ]]; then
      BT="$SDK/build-tools/$v"
      break
    fi
  done < <(ls -1 "$SDK/build-tools" 2>/dev/null | sort -V -r)
fi

AAPT2=""
if [[ -n "$BT" ]]; then
  AAPT2="$BT/aapt2"
  [[ -f "$BT/aapt2.exe" ]] && AAPT2="$BT/aapt2.exe"
fi
if [[ -z "$AAPT2" && -n "$SDK" && -d "$SDK/cmdline-tools" ]]; then
  # Last resort: newest cmdline-tools aapt2.
  ct="$(ls -1 "$SDK/cmdline-tools" 2>/dev/null | sort -V -r | head -1 || true)"
  if [[ -n "$ct" && -f "$SDK/cmdline-tools/$ct/bin/aapt2" ]]; then AAPT2="$SDK/cmdline-tools/$ct/bin/aapt2"; fi
fi
if [[ -z "$AAPT2" ]] || [[ ! -f "$AAPT2" && ! -x "$AAPT2" ]]; then
  AAPT2="$(command -v aapt2 || true)"
fi
if [[ -z "$AAPT2" ]]; then
  echo "verify_apk: aapt2 not found. Set ANDROID_HOME or install Android SDK build-tools." >&2
  exit 2
fi

APKSIGNER=""
if [[ -n "$BT" ]]; then
  if [[ -f "$BT/apksigner" ]]; then
    APKSIGNER="$BT/apksigner"
  elif [[ -f "$BT/apksigner.bat" ]]; then
    APKSIGNER="$BT/apksigner.bat"
  fi
fi
if [[ -z "$APKSIGNER" ]]; then
  APKSIGNER="$(command -v apksigner || true)"
fi
if [[ -z "$APKSIGNER" ]]; then
  echo "verify_apk: apksigner not found. Set ANDROID_HOME or install Android SDK build-tools." >&2
  exit 2
fi

if [[ -z "${JAVA_HOME:-}" || ! -d "${JAVA_HOME:-}" ]]; then
  for j in "/c/Program Files/Android/Android Studio/jbr" \
           "$HOME/AppData/Local/Programs/Android Studio/jbr" \
           "/Applications/Android Studio.app/Contents/jbr/Contents/Home"; do
    if [[ -d "$j" ]]; then export JAVA_HOME="$j"; break; fi
  done
fi
KEYTOOL="keytool"
JARSIGNER="jarsigner"
JAR="jar"
if [[ -n "${JAVA_HOME:-}" && -d "$JAVA_HOME/bin" ]]; then
  [[ -f "$JAVA_HOME/bin/keytool" ]] && KEYTOOL="$JAVA_HOME/bin/keytool"
  [[ -f "$JAVA_HOME/bin/keytool.exe" ]] && KEYTOOL="$JAVA_HOME/bin/keytool.exe"
  [[ -f "$JAVA_HOME/bin/jarsigner" ]] && JARSIGNER="$JAVA_HOME/bin/jarsigner"
  [[ -f "$JAVA_HOME/bin/jarsigner.exe" ]] && JARSIGNER="$JAVA_HOME/bin/jarsigner.exe"
  [[ -f "$JAVA_HOME/bin/jar" ]] && JAR="$JAVA_HOME/bin/jar"
  [[ -f "$JAVA_HOME/bin/jar.exe" ]] && JAR="$JAVA_HOME/bin/jar.exe"
fi

sha256_file() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  else
    shasum -a 256 "$1" | awk '{print $1}'
  fi
}

FAILURES=0
fail() { echo "  FAIL: $*"; FAILURES=$((FAILURES + 1)); }
pass() { echo "  ok:   $*"; }

check_apk() {
  local file="$1" kind="$2"
  local name; name="$(basename "$file")"
  local app_id expected_code abi_rule
  local base_name; base_name="$(echo "$name" | tr '[:upper:]' '[:lower:]')"

  case "$kind" in
    sideload)
      app_id="$SIDELOAD_APPLICATION_ID"
      if [[ "$base_name" == *armeabi-v7a* ]]; then
        expected_code=$((1000 + BUILD)); abi_rule="armeabi-v7a"
      elif [[ "$base_name" == *arm64-v8a* ]]; then
        expected_code=$((2000 + BUILD)); abi_rule="arm64-v8a"
      elif [[ "$base_name" == *x86_64* ]]; then
        expected_code=$((4000 + BUILD)); abi_rule="x86_64"
      else
        expected_code="$BUILD"; abi_rule="universal"
      fi
      ;;
    play)
      app_id="$PLAY_APPLICATION_ID"
      expected_code="$BUILD"; abi_rule="universal"
      ;;
    *) echo "verify_apk: unknown kind '$kind'" >&2; exit 2 ;;
  esac

  echo "== APK $name ($kind)"
  if [[ ! -f "$file" ]]; then fail "file not found"; return; fi

  local file_sha; file_sha="$(sha256_file "$file")"
  echo "  sha256: $file_sha"
  echo "  bytes:  $(wc -c < "$file" | tr -d ' ')"

  # 1. Signature + certificate.
  local sign_out sign_rc=0
  sign_out="$("$APKSIGNER" verify --verbose --print-certs "$file" 2>&1)" || sign_rc=$?
  if [[ $sign_rc -ne 0 ]]; then
    fail "apksigner verify failed:"
    echo "$sign_out" | sed 's/^/        /'
    return
  fi
  local cert_sha v2 v3
  cert_sha="$(echo "$sign_out" | grep -i 'certificate SHA-256 digest' | head -1 | awk '{print $NF}' | tr '[:upper:]' '[:lower:]')"
  v2="$(echo "$sign_out" | grep -i 'Verified using v2 scheme' | awk '{print $NF}')"
  v3="$(echo "$sign_out" | grep -i 'Verified using v3 scheme' | awk '{print $NF}')"
  pass "signature verifies (v2=$v2, v3=$v3)"
  if [[ "$v2" != "true" ]]; then fail "APK Signature Scheme v2 is not verified"; else pass "v2 signature present"; fi
  if [[ "$cert_sha" == "$EXPECTED_CERT_SHA256" ]]; then
    pass "signer cert SHA-256 matches ($cert_sha)"
  else
    fail "signer cert SHA-256 mismatch: got '$cert_sha', expected '$EXPECTED_CERT_SHA256'"
  fi

  # 2. Badging.
  local badging pkg vcode vname min_sdk target_sdk natives label
  badging="$("$AAPT2" dump badging "$file" 2>/dev/null || true)"
  if [[ -z "$badging" ]]; then fail "aapt2 dump badging returned nothing"; return; fi
  pkg="$(echo "$badging" | sed -n "s/^package: name='\([^']*\)'.*/\1/p" | head -1)"
  vcode="$(echo "$badging" | sed -n "s/^package:.*versionCode='\([^']*\)'.*/\1/p" | head -1)"
  vname="$(echo "$badging" | sed -n "s/^package:.*versionName='\([^']*\)'.*/\1/p" | head -1)"
  min_sdk="$(echo "$badging" | sed -n "s/^minSdkVersion:'\([^']*\)'.*/\1/p" | head -1)"
  [[ -z "$min_sdk" ]] && min_sdk="$(echo "$badging" | sed -n "s/^sdkVersion:'\([^']*\)'.*/\1/p" | head -1)"
  target_sdk="$(echo "$badging" | sed -n "s/^targetSdkVersion:'\([^']*\)'.*/\1/p" | head -1)"
  natives="$(echo "$badging" | sed -n "s/^native-code: //p" | head -1 | tr -d "'")"
  label="$(echo "$badging" | sed -n "s/^application-label:'\([^']*\)'.*/\1/p" | head -1)"

  [[ "$pkg" == "$app_id" ]] && pass "package $pkg" || fail "package mismatch: got '$pkg', expected '$app_id'"
  [[ "$vname" == "$VERSION" ]] && pass "versionName $vname" || fail "versionName mismatch: got '$vname', expected '$VERSION'"
  [[ "$vcode" == "$expected_code" ]] && pass "versionCode $vcode (rule: $abi_rule)" || fail "versionCode mismatch: got '$vcode', expected '$expected_code' ($abi_rule)"
  [[ "$min_sdk" == "$MIN_SDK" ]] && pass "minSdk $min_sdk" || fail "minSdk mismatch: got '$min_sdk', expected '$MIN_SDK'"
  [[ "$target_sdk" == "$TARGET_SDK" ]] && pass "targetSdk $target_sdk" || fail "targetSdk mismatch: got '$target_sdk', expected '$TARGET_SDK'"
  if grep -q '^application-debuggable' <<<"$badging"; then
    fail "APK is debuggable"
  else
    pass "not debuggable"
  fi
  echo "  label:  $label"
  if [[ "$abi_rule" == "universal" ]]; then
    if grep -q 'arm64-v8a' <<<"$natives"; then
      pass "native-code includes arm64-v8a ($natives)"
    else
      fail "universal APK is missing arm64-v8a native code ($natives)"
    fi
  else
    if [[ "$natives" == "$abi_rule" ]]; then
      pass "native-code $natives"
    else
      fail "native-code mismatch: got '$natives', expected only '$abi_rule'"
    fi
  fi
}

check_aab() {
  local file="$1"
  local name; name="$(basename "$file")"
  echo "== AAB $name (play)"
  if [[ ! -f "$file" ]]; then fail "file not found"; return; fi
  echo "  sha256: $(sha256_file "$file")"
  echo "  bytes:  $(wc -c < "$file" | tr -d ' ')"

  # jarsigner exits non-zero when it emits harmless warnings (missing
  # timestamp, POSIX attributes), so key off the "jar verified." line and
  # reject unsigned / failed output explicitly.
  local js_out
  js_out="$("$JARSIGNER" -verify "$file" 2>&1 || true)"
  if ! grep -q 'jar verified' <<<"$js_out" || grep -qi 'jar is unsigned\|verify failed' <<<"$js_out"; then
    fail "jarsigner verification failed:"
    grep -v '^        - Entry ' <<<"$js_out" | head -20 | sed 's/^/        /' || true
    return
  fi
  pass "AAB JAR signature verifies"

  local cert_out cert_sha
  cert_out="$("$KEYTOOL" -printcert -jarfile "$file" 2>&1 || true)"
  cert_sha="$(echo "$cert_out" | grep -i 'SHA256:' | head -1 | sed 's/.*SHA256:[[:space:]]*//' | tr -d ':\r' | tr '[:upper:]' '[:lower:]')"
  if [[ "$cert_sha" == "$EXPECTED_CERT_SHA256" ]]; then
    pass "signer cert SHA-256 matches ($cert_sha)"
  else
    fail "signer cert SHA-256 mismatch: got '$cert_sha', expected '$EXPECTED_CERT_SHA256'"
  fi

  local entries
  entries="$("$JAR" tf "$file" 2>/dev/null || true)"
  for required in 'base/manifest/AndroidManifest.xml' 'base/dex/classes.dex' 'base/lib/arm64-v8a/libapp.so'; do
    if grep -qx "$required" <<<"$entries"; then
      pass "contains $required"
    else
      fail "missing $required"
    fi
  done
  if grep -q '^base/lib/x86_64/' <<<"$entries"; then
    echo "  note: AAB carries x86_64 libs (Play strips unused ABIs on install)"
  fi
}

for f in "${FILES[@]}"; do
  base="$(basename "$f" | tr '[:upper:]' '[:lower:]')"
  kind="$FORCED_KIND"
  if [[ -z "$kind" ]]; then
    if [[ "$base" == *.aab ]]; then
      kind="aab"
    elif [[ "$base" == *sideload* ]]; then
      kind="sideload"
    elif [[ "$base" == *play* ]]; then
      kind="play"
    else
      echo "verify_apk: cannot infer kind from '$f' name; pass --kind sideload|play|aab" >&2
      exit 2
    fi
  fi
  if [[ "$kind" == "aab" ]]; then
    check_aab "$f"
  else
    check_apk "$f" "$kind"
  fi
  echo
done

echo "Expected version $VERSION (build $BUILD), cert $EXPECTED_CERT_SHA256"
if [[ $FAILURES -gt 0 ]]; then
  echo "RESULT: FAILED ($FAILURES check(s))"
  exit 1
fi
echo "RESULT: OK"
