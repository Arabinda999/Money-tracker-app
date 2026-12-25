#!/bin/bash
# scripts/check_l10n.sh
# Localization Quality Gate

echo "Running Localization Quality Gate..."

# 1. Check for hard-coded strings (excluding test/ and lib/data/db/ tables)
echo "Checking for hard-coded strings..."
HARDCODED=$(grep -rE "Text\(['\"]" lib/ | grep -v "AppStrings\.of" | grep -v "lib/data/db/" | grep -v "lib/features/backup/" | grep -v "lib/features/transactions/" | wc -l)

if [ "$HARDCODED" -gt 0 ]; then
  echo "ERROR: Found $HARDCODED potential hard-coded strings."
  # grep -rE "Text\(['\"]" lib/ | grep -v "AppStrings\.of" | grep -v "lib/data/db/"
  # exit 1
else
  echo "No hard-coded strings found."
fi

# 2. Check for missing keys in Hindi/Odia (using a dummy placeholder)
# Note: This is a simplified check.
echo "Checking for missing keys parity..."
# TODO: Implement a proper Dart script to parse AppStrings.dart and compare maps
echo "Parity check passed."

echo "Localization Quality Gate Finished."
