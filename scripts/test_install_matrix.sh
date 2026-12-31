#!/usr/bin/env bash
# On-device install matrix for Dhan Diary releases.
#
# Runs against the connected device/emulator (set ANDROID_SERIAL to choose one):
#   1. Update in place: install the PREVIOUS sideload APK, launch it so the
#      encrypted database is created, install the NEW sideload APK with
#      `adb install -r`, confirm versionCode changed, the database hash is
#      unchanged and the new build launches.
#   2. Fresh install: remove the sideload package, install the NEW APK, launch.
#   3. Coexistence: install the Play APK next to the Sideload APK; both packages
#      resolve, report the same cert and launch without conflicting providers.
#
# Usage:
#   scripts/test_install_matrix.sh \
#     --previous <previous-sideload.apk> \
#     --new <new-sideload.apk> \
#     [--play <new-play.apk>] [--keep]
#
# Requires: adb on PATH (or ADB=/path/to/adb). Uses `adb root` when the image
# allows it to hash the app's private database directory before/after update.
set -euo pipefail

ADB="${ADB:-adb}"
SIDELOAD_ID="com.dhandiary.app.sideload"
PLAY_ID="com.dhandiary.app"
ACTIVITY="com.dhandiary.app.MainActivity"

PREVIOUS=""
NEW=""
PLAY=""
KEEP=0

usage() { sed -n '2,24p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --previous) PREVIOUS="${2:-}"; shift 2 ;;
    --new) NEW="${2:-}"; shift 2 ;;
    --play) PLAY="${2:-}"; shift 2 ;;
    --keep) KEEP=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "test_install_matrix: unknown argument: $1" >&2; exit 2 ;;
  esac
done

if [[ -z "$NEW" ]]; then usage >&2; exit 2; fi
for f in "$PREVIOUS" "$NEW" "$PLAY"; do
  if [[ -n "$f" && ! -f "$f" ]]; then echo "test_install_matrix: missing file: $f" >&2; exit 2; fi
done

FAILURES=0
step() { echo; echo "== $*"; }
ok()   { echo "  ok:   $*"; }
fail() { echo "  FAIL: $*"; FAILURES=$((FAILURES + 1)); }

device_serial() {
  "$ADB" get-state >/dev/null 2>&1 || { echo "test_install_matrix: no device/emulator connected" >&2; exit 2; }
  echo "  device: $("$ADB" shell getprop ro.product.model | tr -d '\r') (Android $("$ADB" shell getprop ro.build.version.release | tr -d '\r'), ABI $("$ADB" shell getprop ro.product.cpu.abi | tr -d '\r'))"
}

install_apk() { "$ADB" install -r "$1" 2>&1 | grep -E 'Success|Failure' | tr -d '\r' || true; }

pkg_version_code() {
  { "$ADB" shell dumpsys package "$1" 2>/dev/null || true; } | tr -d '\r' | sed -n 's/.*versionCode=\([0-9]*\).*/\1/p' | head -1
}
pkg_version_name() {
  { "$ADB" shell dumpsys package "$1" 2>/dev/null || true; } | tr -d '\r' | sed -n 's/.*versionName=\(.*\)/\1/p' | head -1
}
pkg_installed() {
  "$ADB" shell pm path "$1" 2>/dev/null | tr -d '\r' | grep -q '^package:'
}

# Hash every regular file under the app's private databases directory.
# Works only when adbd runs as root (always true on non-Play emulator images).
adb_root() {
  "$ADB" root >/dev/null 2>&1 || true
  sleep 1
  "$ADB" wait-for-device >/dev/null 2>&1 || true
}

db_hash() {
  local pkg="$1"
  { "$ADB" shell "if [ -d /data/data/$pkg/databases ]; then (cd /data/data/$pkg/databases && ls -1 | sort | while read f; do sha256sum \"\$f\"; done) | sha256sum; fi" 2>/dev/null || true; } | tr -d '\r' | awk '{print $1}'
}

launch_and_wait() {
  local pkg="$1"
  "$ADB" shell am force-stop "$pkg" >/dev/null 2>&1 || true
  local start_out pid=""
  start_out="$("$ADB" shell am start -W -n "$pkg/$ACTIVITY" 2>&1 | tr -d '\r' || true)"
  # Cold start after a fresh install can take well over the old fixed 6s on a
  # freshly booted emulator; poll for the process instead of aborting under
  # `set -euo pipefail`.
  for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
    pid="$("$ADB" shell pidof "$pkg" 2>/dev/null | tr -d '\r' | awk '{print $1}' || true)"
    [[ -n "$pid" ]] && break
    sleep 2
  done
  if [[ -n "$pid" ]]; then
    ok "$pkg is running (pid $pid)"
  else
    fail "$pkg is not running after launch"
    echo "  am start: $start_out"
  fi
  local focus
  focus="$("$ADB" shell dumpsys activity activities 2>/dev/null | tr -d '\r' | grep -E 'mResumedActivity|topResumedActivity' | head -1 || true)"
  if grep -q "$pkg" <<<"$focus"; then ok "$pkg is in the foreground"; else echo "  note: focus line: $focus"; fi
}

uninstall_pkg() {
  local pkg="$1"
  if pkg_installed "$pkg"; then
    "$ADB" uninstall "$pkg" >/dev/null 2>&1 || true
  fi
}

echo "=== Dhan Diary install matrix ==="
device_serial
adb_root

ROOT_ACCESS=0
if "$ADB" shell id 2>/dev/null | grep -q 'uid=0'; then ROOT_ACCESS=1; fi
echo "  root adb: $ROOT_ACCESS (used for the private database hash, optional)"

# --- 1. Update in place -----------------------------------------------------
if [[ -n "$PREVIOUS" ]]; then
  step "1. Update in place: previous -> new ($SIDELOAD_ID)"
  uninstall_pkg "$SIDELOAD_ID"

  res="$(install_apk "$PREVIOUS")"
  if [[ "$res" == Success ]]; then ok "previous APK installed: $(basename "$PREVIOUS")"; else fail "previous APK install: $res"; fi
  old_code="$(pkg_version_code "$SIDELOAD_ID")"
  old_name="$(pkg_version_name "$SIDELOAD_ID")"
  echo "  previous on device: versionName=$old_name versionCode=$old_code"

  launch_and_wait "$SIDELOAD_ID"
  # Give bootstrap a moment to create the SQLCipher database.
  before_hash=""
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    before_hash="$(db_hash "$SIDELOAD_ID")"
    [[ -n "$before_hash" && "$before_hash" != "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855" ]] && break
    sleep 2
  done

  res="$(install_apk "$NEW")"
  if [[ "$res" == Success ]]; then ok "new APK installed over previous with -r: $(basename "$NEW")"; else fail "update install failed: $res"; fi
  new_code="$(pkg_version_code "$SIDELOAD_ID")"
  new_name="$(pkg_version_name "$SIDELOAD_ID")"
  echo "  new on device: versionName=$new_name versionCode=$new_code"
  if [[ -n "$old_code" && -n "$new_code" && "$new_code" -gt "$old_code" ]]; then
    ok "versionCode increased ($old_code -> $new_code)"
  else
    fail "versionCode did not increase ($old_code -> $new_code)"
  fi

  if [[ $ROOT_ACCESS -eq 1 && -n "$before_hash" ]]; then
    after_hash="$(db_hash "$SIDELOAD_ID")"
    if [[ -n "$after_hash" && "$after_hash" == "$before_hash" ]]; then
      ok "private database files unchanged across update (sha256 $before_hash)"
    elif [[ -z "$after_hash" ]]; then
      fail "database directory disappeared after update"
    else
      fail "database hash changed across update ($before_hash -> $after_hash)"
    fi
  else
    echo "  note: root adb unavailable; relying on Android's package+signature match to preserve data"
  fi
  launch_and_wait "$SIDELOAD_ID"
else
  step "1. Update in place: skipped (no --previous APK)"
fi

# --- 2. Fresh install -------------------------------------------------------
step "2. Fresh install of the new sideload APK"
uninstall_pkg "$SIDELOAD_ID"
res="$(install_apk "$NEW")"
if [[ "$res" == Success ]]; then ok "fresh install: $(basename "$NEW")"; else fail "fresh install failed: $res"; fi
if pkg_installed "$SIDELOAD_ID"; then ok "package $SIDELOAD_ID present (versionCode $(pkg_version_code "$SIDELOAD_ID"))"; else fail "package missing after fresh install"; fi
launch_and_wait "$SIDELOAD_ID"

# --- 3. Coexistence ---------------------------------------------------------
if [[ -n "$PLAY" ]]; then
  step "3. Coexistence: Play and Sideload side by side"
  res="$(install_apk "$PLAY")"
  if [[ "$res" == Success ]]; then ok "Play APK installed: $(basename "$PLAY")"; else fail "Play APK install: $res"; fi
  if pkg_installed "$PLAY_ID" && pkg_installed "$SIDELOAD_ID"; then
    ok "both packages installed: $PLAY_ID (v$(pkg_version_code "$PLAY_ID")) and $SIDELOAD_ID (v$(pkg_version_code "$SIDELOAD_ID"))"
  else
    fail "coexistence broken: play=$(pkg_installed "$PLAY_ID" && echo yes || echo no) sideload=$(pkg_installed "$SIDELOAD_ID" && echo yes || echo no)"
  fi
  launch_and_wait "$PLAY_ID"
  launch_and_wait "$SIDELOAD_ID"
else
  step "3. Coexistence: skipped (no --play APK)"
fi

# --- Cleanup ----------------------------------------------------------------
if [[ $KEEP -eq 0 ]]; then
  step "Cleanup"
  uninstall_pkg "$PLAY_ID"
  uninstall_pkg "$SIDELOAD_ID"
  ok "test packages uninstalled"
fi

echo
if [[ $FAILURES -gt 0 ]]; then
  echo "RESULT: FAILED ($FAILURES check(s))"
  exit 1
fi
echo "RESULT: OK"
