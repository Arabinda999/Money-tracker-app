#!/usr/bin/env bash
# CI wrapper for the emulator install matrix.
#
# reactivecircus/android-emulator-runner executes each line of its `script`
# input in a separate /bin/sh process, so the orchestration lives here (bash)
# and the workflow just calls this script.
#
# Expects: TAG, VERSION, PREV_TAG (optional), REPO and an authenticated gh.
# Expects the unpacked release artifacts at dist/ and emulator-artifacts/.
set -euo pipefail

: "${TAG:?TAG is required}"
: "${VERSION:?VERSION is required}"
: "${REPO:?REPO is required}"

OLD_APK=""
if [[ -n "${PREV_TAG:-}" ]]; then
  PREV_DIR="prev"
  mkdir -p "$PREV_DIR"
  # Use the newest earlier semver tag that actually has a sideload APK. Some
  # tags are published without artifacts (for example v2.3.1), so fall back
  # past them instead of failing the matrix.
  for cand in $(git tag --sort=-v:refname --merged HEAD | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' || true); do
    [[ "$cand" == "$TAG" ]] && continue
    rm -f "$PREV_DIR"/*.apk
    gh release download "$cand" -R "$REPO" -p '*sideload*universal*.apk' -D "$PREV_DIR" --clobber 2>/dev/null || true
    if ! compgen -G "$PREV_DIR/*.apk" >/dev/null; then
      gh release download "$cand" -R "$REPO" -p 'DhanDiary-Sideload-Release.apk' -D "$PREV_DIR" --clobber 2>/dev/null || true
    fi
    if compgen -G "$PREV_DIR/*.apk" >/dev/null; then
      OLD_APK="$(find "$PREV_DIR" -maxdepth 1 -name '*.apk' | sort | head -1)"
      echo "Update-in-place baseline: $cand ($(basename "$OLD_APK"))"
      break
    fi
  done
fi

if [[ -z "$OLD_APK" ]]; then
  echo "No published sideload APK found in earlier releases; update-in-place check will be skipped."
fi

# The CI emulator is x86_64, so the new sideload APK for these tests is the
# x86_64 split (the Play APK is universal).
NEW="emulator-artifacts/DhanDiary-sideload-v${VERSION}-x86_64.apk"
PLAY="dist/DhanDiary-play-v${VERSION}.apk"
ARGS=(--new "$NEW" --play "$PLAY")
if [[ -n "$OLD_APK" ]]; then ARGS+=(--previous "$OLD_APK"); fi

exec bash scripts/test_install_matrix.sh "${ARGS[@]}"
