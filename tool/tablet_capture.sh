#!/usr/bin/env bash
# Captures the eight store screens from the running app at two real tablet
# widths, in both languages, on one booted emulator.
#
# The point of this lane: a store image may only claim to be a tablet layout if
# it was shot on a device that reports a tablet width. The app switches to its
# rail-and-two-pane layout from 600dp and to two panes from 720dp
# (lib/core/layout.dart), so the two sizes below are set with `wm size` and
# `wm density` and the pixel size the store wants falls out exactly:
#
#   7-inch   1080x1920 px at 288 dpi = 600dp wide  -> rail, single column
#   10-inch  1440x2560 px at 288 dpi = 800dp wide  -> rail, two panes
#
# Every screen is reached by tapping a label the app itself renders, so a
# mis-tap is reported as MISS instead of quietly shooting the wrong page.
set -uo pipefail

PKG=com.roidnet.budgetplanner
OUT=${OUT:-build/tablet-shots}
mkdir -p "$OUT"

shot() { adb exec-out screencap -p > "$OUT/$1.png"; echo "captured $1 at $(adb shell wm size | sed 's/.*: //')"; }

# Centre of the first node whose text or content description matches $1.
find_node() {
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
  adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1 || true
  python3 - "$1" <<'PY'
import re, sys, xml.etree.ElementTree as ET
try:
    root = ET.parse('/tmp/ui.xml').getroot()
except Exception:
    sys.exit(0)
pat = re.compile(sys.argv[1])
best = None
for node in root.iter('node'):
    text = ((node.get('text') or '') + ' ' + (node.get('content-desc') or '')).strip()
    m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', node.get('bounds') or '')
    if not (text and pat.search(text) and m):
        continue
    x = (int(m.group(1)) + int(m.group(3))) // 2
    y = (int(m.group(2)) + int(m.group(4))) // 2
    # Prefer the topmost match: the rail sits above the page, and a page card
    # can repeat a word the rail already carries.
    if best is None or y < best[1]:
        best = (x, y)
if best:
    print(best[0], best[1])
PY
}

tap() {
  local pat="$1" tries=0 coords=""
  while [ "$tries" -lt 3 ] && [ -z "$coords" ]; do
    coords=$(find_node "$pat")
    [ -n "$coords" ] || sleep 2
    tries=$((tries + 1))
  done
  if [ -z "$coords" ]; then echo "MISS $pat"; return 1; fi
  # shellcheck disable=SC2086
  adb shell input tap $coords
  sleep 2
}

back() { adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1 || true; sleep 2; }

wait_for_app() {
  for _ in $(seq 1 30); do
    if adb shell dumpsys window 2>/dev/null | grep -q "mCurrentFocus.*$PKG"; then return 0; fi
    sleep 1
  done
  echo "focus never reached"
}

set_size() { # width height density
  adb shell wm size "${1}x${2}" >/dev/null 2>&1 || true
  adb shell wm density "$3" >/dev/null 2>&1 || true
  sleep 2
}

launch() {
  adb shell am force-stop "$PKG" >/dev/null 2>&1 || true
  adb shell am start -S -W -n "$PKG/.MainActivity" >/dev/null 2>&1 || true
  sleep 8
  wait_for_app
  sleep 3
}

adb shell settings put global window_animation_scale 0 >/dev/null 2>&1 || true
adb shell settings put global transition_animation_scale 0 >/dev/null 2>&1 || true
adb shell settings put global animator_duration_scale 0 >/dev/null 2>&1 || true

walk() { # locale size_name
  local loc="$1" size="$2"
  launch
  shot "${size}_${loc}_01_today"
  tap "$T_BUDGET" && shot "${size}_${loc}_02_budget" && back
  tap "$T_EXPENSES" && shot "${size}_${loc}_05_invoices" && back
  tap "$T_GOALS" && shot "${size}_${loc}_03_goals" && back
  tap "$T_REPORTS" && shot "${size}_${loc}_04_report" && back
  tap "$T_CALC" && shot "${size}_${loc}_06_calculator" && back
  tap "$T_PAYDAYS" && shot "${size}_${loc}_07_paydays" && back
  tap "$T_DEBTS" && shot "${size}_${loc}_08_debts" && back
}

for loc in en ar; do
  if [ "$loc" = "ar" ]; then
    T_BUDGET='الميزانية'; T_EXPENSES='مصاريفك'; T_GOALS='أهداف الادخار'
    T_REPORTS='تقرير الشهر'; T_CALC='حاسبة 50/30/20'; T_PAYDAYS='الرواتب القادمة'
    T_DEBTS='الديون'
  else
    T_BUDGET='Budget'; T_EXPENSES='Your expenses'; T_GOALS='Savings goals'
    T_REPORTS='Month report'; T_CALC='50/30/20 calculator'; T_PAYDAYS='Next paydays'
    T_DEBTS='Debts'
  fi
  # Each language is its own build (the locale is a dart-define), so the data
  # has to be wiped between them or the first language keeps the seed.
  adb shell pm clear "$PKG" >/dev/null 2>&1 || true
  adb install -r "build/app/outputs/flutter-apk/app-$loc.apk" >/dev/null 2>&1 || {
    echo "install failed for $loc"; exit 1; }
  set_size 1080 1920 288
  walk "$loc" seven
  set_size 1440 2560 288
  walk "$loc" ten
done

adb shell wm size reset >/dev/null 2>&1 || true
adb shell wm density reset >/dev/null 2>&1 || true

echo "--- tablet screens ---"
ls -l "$OUT"
