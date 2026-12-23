#!/usr/bin/env bash
# Requires the opposite answer from the capture guard: a RELEASE build must still
# show the system bars. Exit 1 here means the STORE_IMMERSIVE gate leaked into a
# release build and nothing may ship.
set -u
png="${1:-build/release-proof/release.png}"
if python3 tool/bar_probe.py "$png"; then
  echo "RELEASE BUILD HID THE SYSTEM BARS: the probe found no navigation controls,"
  echo "so STORE_IMMERSIVE reached a release build. The gate in lib/main.dart is"
  echo "broken. Do not ship."
  exit 1
fi
echo "release build shows the bars, as it must: the immersive call is capture-only."
