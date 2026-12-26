#!/usr/bin/env bash
# Walks the app by accessibility label and captures the screens the home card
# cannot reach. Runs after the launch/home frames are already on disk.
set -uo pipefail
out=build/emulator-shots
mkdir -p "$out"

shot() { local f="$out/$1.png"; for i in 1 2; do adb exec-out screencap -p > "$f" 2>/dev/null; [ -s "$f" ] && break; sleep 2; done; [ -s "$f" ] || { echo "::error::screencap wrote nothing for $1 after two attempts; this lane's evidence would be missing that frame"; exit 1; }; echo "captured $1"; }

find_node() {
  local pattern="$1"
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
  adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1 || true
  python3 - "$pattern" <<'PY'
import re, sys, xml.etree.ElementTree as ET
try:
    root = ET.parse('/tmp/ui.xml').getroot()
except Exception:
    sys.exit(4)
pat = re.compile(sys.argv[1])
clipped = False
for node in root.iter('node'):
    text = (node.get('text') or '') + ' ' + (node.get('content-desc') or '')
    m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', node.get('bounds') or '')
    if not (text.strip() and pat.search(text) and m):
        continue
    x1, y1, x2, y2 = (int(m.group(1)), int(m.group(2)), int(m.group(3)), int(m.group(4)))
    # The dump's window ends at the navigation bar's top edge and an immersive
    # app paints underneath it, so a label down there comes back clipped to
    # nothing. That is not the same as absent: exit 3 says "it is there but the
    # viewport ate it", and the walk scrolls by the inset before refusing.
    if x2 - x1 < 2 or y2 - y1 < 2:
        clipped = True
        continue
    print((x1 + x2) // 2, (y1 + y2) // 2)
    sys.exit(0)
sys.exit(3 if clipped else 4)
PY
}

inset_px() {  # the navigation bar's height in px, from this device's own density
  local dpi
  dpi=$(adb shell wm density 2>/dev/null | sed -n 's/.*: *//p' | tr -dc '0-9')
  [ -z "$dpi" ] && dpi=288
  echo $(( 48 * dpi / 160 ))
}

tapw() {  # pattern fx% fy% [wait] -- label tap with retries, fraction fallback
  local pat="$1" fx="$2" fy="$3" wait="${4:-3}" i=0 coords W H rc=0
  while [ "$i" -lt 3 ]; do
    coords=$(find_node "$pat"); rc=$?
    if [ "$rc" -eq 0 ] || [ "$rc" -eq 3 ]; then break; fi
    sleep 3; i=$((i+1))
  done
  read W H <<EOF2
$(adb shell wm size | sed 's/.*: //' | tr 'x' ' ')
EOF2
  if [ "$rc" -eq 3 ]; then
    ins=$(inset_px)
    echo "tapw '$pat': the label is in the dump but the viewport clipped it to nothing - scrolling $ins px (48 dp at this density) and reading again"
    adb shell input swipe $((W/2)) $((H*3/5)) $((W/2)) $((H*3/5 - ins)) 400 || true
    sleep 2
    coords=$(find_node "$pat"); rc=$?
  fi
  if [ -n "$coords" ]; then echo "tapw '$pat' at $coords"; adb shell input tap $coords || true
  else
    echo "tapw '$pat': no node matched - the screen is not the one this step expects"
    adb exec-out uiautomator dump /dev/tty 2>/dev/null | head -c 2000 || true
    for i in 1 2; do adb exec-out screencap -p > "/tmp/missed_${pat// /_}.png" 2>/dev/null; [ -s "/tmp/missed_${pat// /_}.png" ] && break; sleep 2; done
    [ -s "/tmp/missed_${pat// /_}.png" ] || { echo "::error::screencap wrote nothing for _}.png after two attempts"; exit 1; }
    echo "dumped the screen to /tmp/missed_${pat// /_}.png; stopping rather than tapping a guessed point"
    exit 1
  fi
  sleep "$wait"
}

# The store set is captured in the listing's language. This app keeps its own
# language setting rather than following the device, so the capture build seeds
# that setting from CAPTURE_LOCALE; the taps below follow the same choice.
LOC="${CAPTURE_LOCALE:-en}"
if [ "$LOC" = "ar" ]; then
  L_COURSE='الدورة'; L_LESSON='الدرس|مثال ميزانية'; L_CALC='الحاسبة'
  L_PERIOD='الفترة'; L_ADDBILL='أضف فاتورة'; L_SETTINGS='الإعدادات'
  L_NAME='ما هي'; L_AMOUNT='المبلغ'; L_CANCEL='إلغاء'
  FX_COURSE=38; FX_CALC=63; FX_PERIOD=88; FX_ADDBILL=15; FX_SETTINGS=12
else
  L_COURSE='Course'; L_LESSON='Lesson|Start the course|Begin'; L_CALC='Calculator'
  L_PERIOD='Period'; L_ADDBILL='Add a bill'; L_SETTINGS='Settings'
  L_NAME='What is it'; L_AMOUNT='Amount'; L_CANCEL='Cancel'
  FX_COURSE=62; FX_CALC=37; FX_PERIOD=12; FX_ADDBILL=85; FX_SETTINGS=88
fi

# The bottom bar carries the four rooms of the app: Period, Calculator, Course,
# Settings. A lesson is a pushed page with no bar, so come back before the next
# tap, or every later tap lands on the lesson.
tapw "$L_COURSE" $FX_COURSE 96 8
shot 03-course
tapw "$L_LESSON" 50 35 8
shot 04-lesson
adb shell input keyevent 4 || true; sleep 4
tapw "$L_CALC" $FX_CALC 96 8
shot 05-calculator
tapw "$L_PERIOD" $FX_PERIOD 96 8
shot 06-period
tapw "$L_ADDBILL" $FX_ADDBILL 33 8
# A form filled in, not a blank one: the dialog is worth a frame only when it
# shows what a bill looks like being entered.
tapw "$L_NAME" 50 40 3
adb shell input text "Internet" || true
sleep 2
tapw "$L_AMOUNT" 50 55 3
adb shell input text "320" || true
sleep 2
shot 07-add-bill
tapw "$L_CANCEL" 40 72 3
adb shell input keyevent 4 || true; sleep 3
tapw "$L_SETTINGS" $FX_SETTINGS 96 8
shot 08-settings

ls -la "$out"
