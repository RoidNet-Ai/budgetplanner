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

# A capture that comes back empty is not a frame: the last shot of the English
# job landed as a 0-byte file on three runs in a row. One retry, then a loud
# failure, so a broken set never reaches the renderer looking like a set.
shot() {
  local name="$1" try=0
  while [ $try -lt 2 ]; do
    # A scroll fling can still be running when screencap fires, and adb can drop
    # for a moment between commands. Both show up as a 0-byte file, so each
    # attempt waits for the device and lets the screen settle first.
    sleep 2
    adb wait-for-device >/dev/null 2>&1 || true
    adb exec-out screencap -p > "$OUT/$name.png" 2>/dev/null || true
    if [ -s "$OUT/$name.png" ]; then
      echo "captured $name at $(adb shell wm size | sed 's/.*: //')"
      return 0
    fi
    try=$((try + 1))
    echo "empty capture for $name (try $try); retrying"
    sleep 3
  done
  echo "FAILED to capture $name"
  return 1
}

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
  while [ "$tries" -lt 4 ] && [ -z "$coords" ]; do
    coords=$(find_node "$pat")
    if [ -z "$coords" ] && [ "$tries" -ge 1 ]; then
      # A tile can sit below the fold on the shorter of the two tablets.
      adb shell input swipe 540 1400 540 700 300 >/dev/null 2>&1 || true
      sleep 2
      coords=$(find_node "$pat")
    fi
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

# Reads the override back and refuses to shoot until the app really reports a
# tablet width. A capture at 411dp looks exactly like a tablet capture until
# someone opens it, and then the whole set is wrong again.
set_size() { # width height density
  local w="$1" h="$2" dpi="$3" got_dpi got_w dp i=0
  adb shell wm size "${w}x${h}" >/dev/null 2>&1 || true
  adb shell wm density "$dpi" >/dev/null 2>&1 || true
  sleep 3
  while [ "$i" -lt 3 ]; do
    got_dpi=$(adb shell wm density | sed -n 's/.*Override density: *\([0-9]*\).*/\1/p' | head -1)
    [ -n "$got_dpi" ] || got_dpi=$(adb shell wm density | sed -n 's/.*Physical density: *\([0-9]*\).*/\1/p' | head -1)
    got_w=$(adb shell wm size | sed -n 's/.*Override size: *\([0-9]*\)x.*/\1/p' | head -1)
    [ -n "$got_w" ] || got_w=$(adb shell wm size | sed -n 's/.*Physical size: *\([0-9]*\)x.*/\1/p' | head -1)
    dp=$(( got_w * 160 / got_dpi ))
    echo "size ${got_w}px at ${got_dpi}dpi = ${dp}dp"
    if [ "$dp" -ge 600 ]; then return 0; fi
    echo "not a tablet width yet; retrying"
    adb shell wm density "$dpi" >/dev/null 2>&1 || true
    sleep 3
    i=$((i + 1))
  done
  echo "REFUSING to capture: ${dp}dp is a phone width"
  return 1
}

# The system bars are not part of the app, and a store frame that carries the
# emulator's own navigation buttons is not a screenshot of this app.
hide_system_bars() {
  adb shell settings put global policy_control immersive.full=* >/dev/null 2>&1 || true
  adb shell settings put secure immersive_mode_confirmations confirmed >/dev/null 2>&1 || true
  sleep 1
}

# A list that the device edge cuts mid-row reads as a broken frame even when the
# frame is whole: scroll to the end of the list first, so the last row is the
# last row of the screen.
scroll_end() {
  local i=0
  while [ $i -lt 5 ]; do
    adb shell input swipe 540 1500 540 700 250 >/dev/null 2>&1 || true
    sleep 1
    i=$((i + 1))
  done
  sleep 1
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

# A tap that misses leaves the walk on the wrong screen and the frame that ships
# is of the wrong screen. The Arabic pass lost paydays and debts this way after
# the bills list: the page behind it was not the Today the label lives on. One
# relaunch and a second try, and the failure is reported rather than captured.
tap_retry() {
  tap "$1" && return 0
  echo "MISS $1; relaunching and trying once more"
  launch
  tap "$1"
}

# What each screen check asserts on, and how safe that assertion is.
#
#   screen    marker                        kind       breaks if
#   today     "Safe to spend"               identity   the card is renamed
#   budget    "Budget"                      identity   the page is renamed
#   goals     "Savings goals"               identity   the page is renamed
#   report    "Month report"                identity   the page is renamed
#   invoices  "Your expenses"               identity   the page is renamed
#   bills     "Monthly bills"               identity   the page is renamed
#   paydays   "Next paydays"                identity   the page is renamed
#   debts     "Debts with interest"         identity   the page is renamed
#   lessons   "Money lessons"               identity   the course is renamed
#
# Every marker is the page's own title. None is data: the first version of the
# bills check was "Total paid", which only appears once a bill has been marked
# paid, so on a seed with nothing paid it refused every bills frame and the chunk
# produced no files at all - a check that fails by refusing to work.
#
# A title is still a rename away from breaking, and it breaks the same way: by
# producing nothing rather than by producing something wrong. The stronger check
# would be structural - the list container, the empty-state widget, the selected
# rail destination - and that is the next thing to do to this lane, not the next
# marker to add.

# Is a string on screen right now? The dump is the only honest way to answer:
# a tap that reported success does not mean the page changed.
# uiautomator dump fails outright while the page is still laying out ("could not
# get idle state"), and a failed dump leaves the previous screen's XML on disk,
# so a single check reports WRONG SCREEN for a frame that was right. Four tries,
# two seconds apart, before the frame is called wrong.
ui_has() {
  local needle="$1" xml=/tmp/ui_has.xml i=0
  while [ "$i" -lt 4 ]; do
    rm -f "$xml"
    adb shell uiautomator dump /sdcard/ui_has.xml >/dev/null 2>&1 || true
    adb pull /sdcard/ui_has.xml "$xml" >/dev/null 2>&1 || true
    if [ -s "$xml" ] && grep -q "$needle" "$xml"; then return 0; fi
    i=$((i + 1))
    sleep 2
  done
  return 1
}

# A tap that lands on the right label can still leave the wrong screen: on the
# Arabic 10-inch run the bills tile was tapped and the frame that came back was
# the Today page, captioned as bills. A screen is only captured if a line that
# belongs to it is on screen.
expect_screen() {
  local marker="$1" name="$2"
  if ui_has "$marker"; then
    return 0
  fi
  echo "WRONG SCREEN for $name (no '$marker'); frame skipped"
  return 1
}

# One screen, by name. Each is launched from the seed, never from the screen
# before it: a walk built on a chain of taps changes when the screens are
# reordered, and the Arabic pass lost paydays and debts to exactly that.
screen() { # name locale size
  local name="$1" loc="$2" size="$3"
  case "$name" in
    today)    launch && expect_screen "$M_TODAY" today &&
              shot "${size}_${loc}_01_today" ;;
    budget)   launch; tap_retry "$T_BUDGET" && expect_screen "$M_BUDGET" budget &&
              shot "${size}_${loc}_02_budget" ;;
    goals)    launch; tap_retry "$T_GOALS" && scroll_end &&
              expect_screen "$M_GOALS" goals && shot "${size}_${loc}_03_goals" ;;
    report)   launch; tap_retry "$T_REPORTS" && expect_screen "$M_REPORT" report &&
              shot "${size}_${loc}_04_report" ;;
    invoices) launch; tap_retry "$T_EXPENSES" && scroll_end &&
              expect_screen "$M_EXPENSES" invoices &&
              shot "${size}_${loc}_05_invoices" ;;
    # The 50/30/20 calculator is a learning tool with empty space under its
    # inputs at any width; the bills list is the app in use and fills the screen.
    bills)    launch; tap_retry "$T_BILLS" && scroll_end &&
              expect_screen "$T_BILLS_MARK" 06_bills &&
              shot "${size}_${loc}_06_bills" ;;
    paydays)  launch; tap_retry "$T_PAYDAYS" && expect_screen "$M_PAYDAYS" paydays &&
              shot "${size}_${loc}_07_paydays" ;;
    debts)    launch; tap_retry "$T_DEBTS" && scroll_end &&
              expect_screen "$M_DEBTS" debts && shot "${size}_${loc}_08_debts" ;;
    # The ninth screen exists so a set can be eight frames when one screen will
    # not come back: a different real screen in the slot, captioned for what it
    # is, rather than seven frames and a paragraph of explanation.
    lessons)  launch; tap_retry "$T_LESSONS" &&
              expect_screen "$T_LESSONS_MARK" lessons &&
              shot "${size}_${loc}_09_lessons" ;;
    *) echo "unknown screen: $name"; return 1 ;;
  esac
}

# A chunk is a few screens that finish inside five minutes. The emulator dies at
# around six minutes on this runner, so a chunk that fits under five can be
# retried whole instead of leaving a set with a hole in it.
walk() { # locale size_name
  local loc="$1" size="$2" name
  local screens="${SCREENS:-today,debts,budget,invoices,goals,report,bills,paydays}"
  local failed=0
  for name in ${screens//,/ }; do
    if ! screen "$name" "$loc" "$size"; then
      echo "CHUNK FAILED at $name"
      failed=1
    fi
    echo "chunk screen done: $name"
  done
  return $failed
}

# A function that an edit removed is not caught by bash -n and only shows up when
# a chunk refuses its first screen, which is how all sixteen jobs produced
# nothing. Check the ones the walk depends on before spending a boot.
for fn in shot find_node tap tap_retry expect_screen ui_has scroll_end launch \
          set_size hide_system_bars wait_for_app; do
  if ! declare -F "$fn" >/dev/null; then
    echo "missing function: $fn"
    exit 1
  fi
done

rc=0
for loc in ${LOCALE:-en ar}; do
  if [ "$loc" = "ar" ]; then
    T_TODAY='اليوم'; T_BUDGET='الميزانية'; T_EXPENSES='مصاريفك'; T_GOALS='أهداف الادخار'
    T_REPORTS='تقرير الشهر'; T_BILLS='الفواتير'; T_PAYDAYS='الرواتب القادمة'
    T_DEBTS='الديون'; T_BILLS_MARK='الفواتير الشهرية'
    T_LESSONS='دروس'; T_LESSONS_MARK='دروس المال'
    M_TODAY='آمن للإنفاق'; M_BUDGET='الميزانية'; M_GOALS='أهداف الادخار'
    M_REPORT='تقرير الشهر'; M_EXPENSES='مصاريفك'; M_PAYDAYS='الرواتب القادمة'
    M_DEBTS='ديون بفوائد'
  else
    T_TODAY='Today'; T_BUDGET='Budget'; T_EXPENSES='Your expenses'; T_GOALS='Savings goals'
    T_REPORTS='Month report'; T_BILLS='Bills'; T_PAYDAYS='Next paydays'
    T_DEBTS='Debts'; T_BILLS_MARK='Monthly bills'
    T_LESSONS='Lessons'; T_LESSONS_MARK='Money lessons'
    M_TODAY='Safe to spend'; M_BUDGET='Budget'; M_GOALS='Savings goals'
    M_REPORT='Month report'; M_EXPENSES='Your expenses'; M_PAYDAYS='Next paydays'
    M_DEBTS='Debts with interest'
  fi
  # Each language is its own build (the locale is a dart-define), so the data
  # has to be wiped between them or the first language keeps the seed.
  adb wait-for-device >/dev/null 2>&1 || true
  if [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" != "1" ]; then
    echo "emulator is gone before the $loc pass"; exit 1
  fi
  # One language per job: the second install is what killed the emulator on the
  # two previous runs, so a job installs its own language once and shoots both
  # widths from it.
  adb shell pm clear "$PKG" >/dev/null 2>&1 || true
  if ! adb install -r -t "build/app/outputs/flutter-apk/app-$loc.apk"; then
    echo "install failed for $loc"; exit 1
  fi
  hide_system_bars
  # 600dp is exactly the app's tablet breakpoint and the emulator reports it a
  # hair under, so the 7-inch slot is shot at 720dp: still a tablet width, and
  # not one that can round its way back to the phone layout.
  # One width per job too. Shooting both widths from one boot is what killed the
  # last frame of the second width on four runs: the emulator stopped answering
  # screencap about six minutes into the second pass. SIZE=seven or SIZE=ten
  # runs one width; without it, both, for a local run.
  case "${SIZE:-both}" in
    seven) set_size 1080 1920 240 || exit 1; walk "$loc" seven || rc=1 ;;
    ten)   set_size 1440 2560 288 || exit 1; walk "$loc" ten || rc=1 ;;
    *)     set_size 1080 1920 240 || exit 1; walk "$loc" seven || rc=1
           set_size 1440 2560 288 || exit 1; walk "$loc" ten || rc=1 ;;
  esac
done

adb shell wm size reset >/dev/null 2>&1 || true
adb shell wm density reset >/dev/null 2>&1 || true
exit $rc

echo "--- tablet screens ---"
ls -l "$OUT"
