#!/usr/bin/env bash
set -euo pipefail

log="$(mktemp)"
trap 'rm -f "$log"' EXIT

if flutter test --no-pub integration_test -d emulator-5554 "$@" 2>&1 | tee "$log"; then
  exit 0
fi
if ! grep -Eq 'Failed to start Dart Development Service|VmServiceDisappearedException' "$log"; then
  exit 1
fi

echo 'Retrying after the emulator lost its Dart VM connection.'
adb -s emulator-5554 wait-for-device
flutter test --no-pub integration_test -d emulator-5554 "$@"
