#!/usr/bin/env bash
# Walks the app by accessibility label and captures the screens the home card
# cannot reach. Runs after the launch/home frames are already on disk.
set -uo pipefail
out=build/emulator-shots
mkdir -p "$out"

shot() { adb exec-out screencap -p > "$out/$1.png" || true; echo "captured $1"; }

find_node() {
  local pattern="$1"
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
  adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1 || true
  python3 - "$pattern" <<'PY'
import re, sys, xml.etree.ElementTree as ET
try:
    root = ET.parse('/tmp/ui.xml').getroot()
except Exception:
    sys.exit(0)
pat = re.compile(sys.argv[1])
for node in root.iter('node'):
    text = (node.get('text') or '') + ' ' + (node.get('content-desc') or '')
    m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', node.get('bounds') or '')
    if not (text.strip() and pat.search(text) and m):
        continue
    print((int(m.group(1)) + int(m.group(3))) // 2, (int(m.group(2)) + int(m.group(4))) // 2)
    break
PY
}

tapw() {  # pattern fx% fy% [wait] -- label tap with retries, fraction fallback
  local pat="$1" fx="$2" fy="$3" wait="${4:-3}" i=0 coords W H
  while [ "$i" -lt 3 ]; do
    coords=$(find_node "$pat"); [ -n "$coords" ] && break
    sleep 3; i=$((i+1))
  done
  read W H <<EOF2
$(adb shell wm size | sed 's/.*: //' | tr 'x' ' ')
EOF2
  if [ -n "$coords" ]; then echo "tapw '$pat' at $coords"; adb shell input tap $coords || true
  else echo "tapw '$pat' missed; tapping $((W*fx/100)),$((H*fy/100))"; adb shell input tap $((W*fx/100)) $((H*fy/100)) || true; fi
  sleep "$wait"
}

# The bottom bar carries the four rooms of the app: Period, Calculator, Course,
# Settings. A lesson is a pushed page with no bar, so come back before the next
# tap, or every later tap lands on the lesson.
tapw 'Course' 62 96 8
shot 03-course
tapw 'Lesson|Start the course|Begin' 50 35 8
shot 04-lesson
adb shell input keyevent 4 || true; sleep 4
tapw 'Calculator' 37 96 8
shot 05-calculator
tapw 'Period' 12 96 8
shot 06-period
tapw 'Add a bill' 85 33 8
shot 07-add-bill
adb shell input keyevent 4 || true; sleep 3
tapw 'Settings' 88 96 8
shot 08-settings

ls -la "$out"
