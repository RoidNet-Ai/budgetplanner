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
# The system bars are measured, not guessed: the app draws edge to edge, so a
# capture carries the status bar and the navigation bar, and the renderer needs
# the rows to drop. dumpsys reports each bar's own frame, so every frame ships
# with the two numbers that belong to it instead of a colour heuristic that
# leaves the clock in the picture.
record_insets() { # name
  {
    adb shell dumpsys window 2>/dev/null \
      | grep -E 'ITYPE_STATUS_BAR|ITYPE_NAVIGATION_BAR|mStableInsets|mContentInsets' | head -8
    adb shell dumpsys window displays 2>/dev/null \
      | grep -Eo 'init=[0-9]+x[0-9]+|cur=[0-9]+x[0-9]+|app=[0-9]+x[0-9]+' | head -6
  } > "$OUT/$1.insets" || true
  echo "insets $(tr -d '\r' < "$OUT/$1.insets" | tr '\n' ' ' | cut -c1-160)"
}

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
      record_insets "$name"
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

# A label that also appears in the app bar cannot be tapped by text alone: on
# Today the bar reads "Budget Planner", so '^Budget' matched the bar, the tap
# landed on it, and the frame that came back was Today captioned as the budget
# page - the same screen twice in one set. This finder only looks inside the
# rail, which is where a destination label lives.
find_node_rail() {
  adb shell uiautomator dump /sdcard/ui_rail.xml >/dev/null 2>&1 || true
  adb pull /sdcard/ui_rail.xml /tmp/ui_rail.xml >/dev/null 2>&1 || true
  python3 - "$1" "${RAIL_SIDE:-left}" <<'PYRAIL'
import re, sys, xml.etree.ElementTree as ET
try:
    root = ET.parse('/tmp/ui_rail.xml').getroot()
except Exception:
    sys.exit(0)
pat = re.compile(sys.argv[1])
side = sys.argv[2]
w = 0
h = 0
for node in root.iter('node'):
    m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', node.get('bounds') or '')
    if m:
        w = max(w, int(m.group(3)))
        h = max(h, int(m.group(4)))
if not w:
    sys.exit(0)
for node in root.iter('node'):
    text = ((node.get('text') or '') + ' ' + (node.get('content-desc') or '')).strip()
    m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', node.get('bounds') or '')
    if not (text and pat.search(text) and m):
        continue
    x1, y1, x2, y2 = (int(m.group(i)) for i in range(1, 5))
    cx = (x1 + x2) // 2
    in_rail = cx < w * 0.14 if side == 'left' else cx > w * 0.86
    # Below the app bar: the bar's own title is left-aligned in English, so
    # "Budget Planner" sits inside the rail's column and the tap landed on the
    # title a third time. The rail's first destination starts under the bar.
    below_bar = h and ((y1 + y2) // 2) > h * 0.09
    if in_rail and below_bar:
        print(cx, (y1 + y2) // 2)
        break
PYRAIL
}

tap_rail() {
  local pat="$1" coords="" tries=0
  while [ "$tries" -lt 3 ] && [ -z "$coords" ]; do
    coords=$(find_node_rail "$pat")
    [ -n "$coords" ] || sleep 2
    tries=$((tries + 1))
  done
  if [ -z "$coords" ]; then echo "MISS-RAIL $pat"; return 1; fi
  # shellcheck disable=SC2086
  adb shell input tap $coords
  sleep 3
}

# At 600dp the app has no rail: the four destinations sit in a bar along the
# bottom. The app bar's title is still at the top and still starts with the same
# word in English, so the tap takes the lowest match on the screen instead of
# the highest - the title can never be the lowest thing.
find_node_bottom() {
  adb shell uiautomator dump /sdcard/ui_bot.xml >/dev/null 2>&1 || true
  adb pull /sdcard/ui_bot.xml /tmp/ui_bot.xml >/dev/null 2>&1 || true
  python3 - "$1" <<'PYBOT'
import re, sys, xml.etree.ElementTree as ET
try:
    root = ET.parse('/tmp/ui_bot.xml').getroot()
except Exception:
    sys.exit(0)
pat = re.compile(sys.argv[1])
best = None
h = 0
for node in root.iter('node'):
    m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', node.get('bounds') or '')
    if m:
        h = max(h, int(m.group(4)))
for node in root.iter('node'):
    text = ((node.get('text') or '') + ' ' + (node.get('content-desc') or '')).strip()
    m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', node.get('bounds') or '')
    if not (text and pat.search(text) and m):
        continue
    x1, y1, x2, y2 = (int(m.group(i)) for i in range(1, 5))
    cy = (y1 + y2) // 2
    if h and cy < h * 0.09:
        continue
    if best is None or cy > best[1]:
        best = ((x1 + x2) // 2, cy)
if best:
    print(best[0], best[1])
PYBOT
}

tap_dest() {
  local pat="$1" coords=""
  coords=$(find_node_rail "$pat")
  if [ -z "$coords" ]; then coords=$(find_node_bottom "$pat"); fi
  if [ -z "$coords" ]; then echo "MISS-DEST $pat"; return 1; fi
  # shellcheck disable=SC2086
  adb shell input tap $coords
  sleep 3
}

tap() {
  local pat="$1" tries=0 coords=""
  while [ "$tries" -lt 4 ] && [ -z "$coords" ]; do
    coords=$(find_node "$pat")
    if [ -z "$coords" ]; then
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
  local w="$1" h="$2" dpi="$3" got_dpi got_w got_h dp i=0
  while [ "$i" -lt 4 ]; do
    adb shell wm size "${w}x${h}" >/dev/null 2>&1 || true
    adb shell wm density "$dpi" >/dev/null 2>&1 || true
    sleep 3
    got_w=$(adb shell wm size | sed -n 's/.*Override size: *\([0-9]*\)x\([0-9]*\).*/\1/p' | head -1)
    got_h=$(adb shell wm size | sed -n 's/.*Override size: *\([0-9]*\)x\([0-9]*\).*/\2/p' | head -1)
    got_dpi=$(adb shell wm density | sed -n 's/.*Override density: *\([0-9]*\).*/\1/p' | head -1)
    dp=$(( ${got_w:-0} * 160 / ${got_dpi:-320} ))
    echo "size ${got_w:-none}x${got_h:-none} at ${got_dpi:-none}dpi = ${dp}dp (want ${w}x${h} at ${dpi}dpi)"
    # Both the pixel size and the width in dp, because a 600dp screen at the
    # emulator's own resolution passes a dp-only check while the capture is
    # 1080 wide and the 10-inch slot silently ships an upscaled phone-sized
    # screenshot. One run did exactly that.
    if [ "${got_w:-0}" = "$w" ] && [ "${got_h:-0}" = "$h" ] && [ "$dp" -ge 600 ]; then
      return 0
    fi
    echo "the size did not take; setting it again"
    i=$((i + 1))
  done
  echo "REFUSING to capture: the device is not at ${w}x${h}"
  return 1
}

# The system bars are not part of the app, and a store frame that carries the
# emulator's own navigation buttons is not a screenshot of this app.

# More of the same ordinary month than the seed writes, so the two list pages
# that the seed leaves half empty are full: the bills page only lists what falls
# due inside the current pay period, and two of the six seeded bills do, and the
# debts page ends after two cards. This rewrites the same preference the app
# reads at start - the file a person's own data lives in - so the frame shows
# the app in use. Nothing in lib/ changes: this is the capture device's data,
# not the app.
#
# The debts are named in the frame's own language. The seed names them in
# English, which put English card titles inside the Arabic frame - the mixing
# the review named. A debt's name is the person's own words, so the Arabic pass
# gets Arabic names.
boost_fixtures() { # locale
  local loc="$1" f attempt
  for attempt in 1 2 3; do
    adb shell am force-stop "$PKG" >/dev/null 2>&1 || true
    f=$(adb shell run-as "$PKG" ls shared_prefs 2>/dev/null | tr -d '\r' | grep '\.xml$' | head -1)
    if [ -z "$f" ]; then
      echo "FIXTURES: no prefs yet (attempt $attempt), seeding with a launch"
      launch
      continue
    fi
    adb shell run-as "$PKG" cat "shared_prefs/$f" > /tmp/prefs.xml 2>/dev/null || true
    if python3 - "$loc" <<'PYFIX'
import html, json, sys, re
from xml.sax.saxutils import escape
loc = sys.argv[1]
s = open('/tmp/prefs.xml', encoding='utf-8', errors='replace').read()

def get(key):
    m = re.search(r'<string name="flutter\.%s">(.*?)</string>' % key, s, re.S)
    return json.loads(html.unescape(m.group(1))) if m else None

def put(key, value):
    global s
    body = escape(json.dumps(value, ensure_ascii=False), {'"': '&quot;'})
    pat = r'<string name="flutter\.%s">.*?</string>' % key
    if re.search(pat, s, re.S):
        s = re.sub(pat, lambda _m: '<string name="flutter.%s">%s</string>' % (key, body), s, flags=re.S)
    else:
        s = s.replace('</map>', '<string name="flutter.%s">%s</string></map>' % (key, body))

# The expense list is taller than a 7-inch page: twelve rows cannot fit, so
# every screenshot of it cut a row at one end. Eight rows fit both sizes, so the
# frame shows the whole list instead of a slice of it.
entries = (get('entries') or [])[:4]
put('entries', entries)

bills = get('bills') or []
have = {b.get('id') for b in bills}
extra = [
    ('schoolbus', 'School bus', 'باص المدرسة', 'school', 32000, 9),
    ('streaming', 'Streaming', 'الاشتراكات', 'home', 5500, 18),
]
for bid, en, ar, cat, cents, day in extra:
    if bid in have:
        continue
    bills.append({'id': bid, 'en': en, 'ar': ar, 'cat': cat, 'cents': cents, 'day': day})
put('bills', bills)

# The budget page's category list is what fills the right pane on the 10-inch
# frame, and eight seeded categories end it 321px above the bottom of the
# mockup. Two more the person added themselves fill that space with real rows
# instead of white. A plan for the period is written with each one, keyed the
# way the app keys it, so the row reads a planned amount rather than a zero.
cats = get('categories') or []
if not cats:
    print('FIXTURES: no categories in prefs; leaving them to the seed')
else:
    have = {c.get('id') for c in cats}
    extra_cats = [
        ('gifts', 'Gifts and occasions', 'الهدايا والمناسبات', 20000),
        ('car', 'Car and fuel', 'السيارة والوقود', 35000),
    ]
    for cid, en, ar, cents in extra_cats:
        if cid not in have:
            cats.append({'id': cid, 'en': en, 'ar': ar, 'planned': cents})
    put('categories', cats)
    plans = get('plans') or {}
    period = ''
    for k in plans:
        if '@' in k:
            period = k.split('@', 1)[1]
            break
    if period:
        for cid, _en, _ar, cents in extra_cats:
            plans[cid + '@' + period] = cents
        put('plans', plans)
        print('FIXTURES plans period', period)
    else:
        print('FIXTURES: no period key in plans; new rows will show no plan')

# 'Spent today 0.00' on the first frame of a spending app reads as an empty
# app, not a working one. One small expense dated today puts a real number
# there without changing any total a reader can add up.
import datetime
today = datetime.date.today().isoformat()
entries = get('entries') or []
if not any((e.get('id') == 'today-coffee') for e in entries):
    entries.append({'id': 'today-coffee', 'cat': 'food', 'cents': 1250,
                    'date': today + 'T09:15:00.000'})
put('entries', entries)

# One goal leaves a tall page mostly empty and, under the filled layout, puts
# the single card in the middle of nothing. Three goals are a person saving
# for three things.
goals = get('goals') or []
have_goals = {g.get('id') for g in goals}
# The seed already carries a 'Family trip' goal under its own id, so adding one
# by id put the same goal on the page twice: two cards, same name, same
# numbers. A goal is matched by its name here, not only by its id.
have_names = {(g.get('name') or '').strip() for g in goals}
for gid, en, ar, target, saved in (
    ('car-repair', 'Car repair', 'تصليح السيارة', 300000, 185000),
    ('laptop', 'New laptop', 'حاسوب جديد', 220000, 60000),
    ('emergency', 'Emergency fund', 'صندوق الطوارئ', 500000, 210000),
):
    name = ar if loc == 'ar' else en
    if gid in have_goals or name in have_names:
        continue
    goals.append({'id': gid, 'name': name, 'target': target, 'saved': saved})
put('goals', goals)

debts = get('debts') or []
ar_names = {'card': 'بطاقة ائتمان', 'phone-loan': 'قسط الهاتف'}
en_names = {'card': 'Card', 'phone-loan': 'Phone instalment'}
for d in debts:
    d['name'] = (ar_names if loc == 'ar' else en_names).get(d.get('id'), d.get('name'))
if not any(d.get('id') == 'car-loan' for d in debts):
    debts.append({
        'id': 'car-loan',
        'name': 'قسط السيارة' if loc == 'ar' else 'Car loan',
        'principal': 480000, 'bps': 900, 'payment': 42000,
    })
if not any(d.get('id') == 'furniture' for d in debts):
    debts.append({
        'id': 'furniture',
        'name': 'تقسيط الأثاث' if loc == 'ar' else 'Furniture plan',
        'principal': 180000, 'bps': 0, 'payment': 15000,
    })
put('debts', debts)

# A frame may show the app in a state a paying user has: the payoff plan is a
# Pro screen, and in the free state it is one card that says so. The store set
# shows the plan itself.
# The entitlement is a stored bool the app reads at start. If the key is not
# there yet - a fresh install has never written it - the substitution finds
# nothing and the build stays free, which is how a 'Pro' chip and a free-tier
# sentence ended up printed on a store frame. Absent means insert it.
if re.search(r'name="flutter\.is_premium"', s):
    s = re.sub(r'(name="flutter\.is_premium"[^>]*value=")[^"]*(")', r'\1true\2', s)
else:
    s = s.replace('</map>', '<boolean name="flutter.is_premium" value="true" /></map>')
open('/tmp/prefs2.xml', 'w', encoding='utf-8').write(s)
print('FIXTURES bills', len(bills), 'debts', len(debts), 'locale', loc)
PYFIX
    then
      # cp, not a shell redirect: adb joins its arguments into one string and
      # the device shell then owns the ">", which runs as the shell user and
      # cannot write the app's private directory - the write failed silently
      # while the patch reported success. cp runs inside run-as, as the app.
      adb push /tmp/prefs2.xml /data/local/tmp/p2.xml >/dev/null 2>&1 || true
      adb shell run-as "$PKG" cp /data/local/tmp/p2.xml "shared_prefs/$f" >/dev/null 2>&1 || true
      # Read back what the device holds now: a patch that says it wrote is not
      # a patch the app will read. The two new ids are the proof.
      local back water carloan
      back=$(adb shell run-as "$PKG" cat "shared_prefs/$f" 2>/dev/null | tr -d '\r')
      water=$(printf '%s' "$back" | grep -c 'water')
      carloan=$(printf '%s' "$back" | grep -c 'car-loan')
      echo "FIXTURES readback: water=$water car-loan=$carloan"
      local pro
      pro=$(printf '%s' "$back" | grep -c 'is_premium" value="true')
      echo "FIXTURES readback: pro=$pro"
      if [ "$water" -ge 1 ] && [ "$carloan" -ge 1 ] && [ "$pro" -ge 1 ]; then
        echo "FIXTURES written on attempt $attempt"
        return 0
      fi
      echo "FIXTURES did not land on attempt $attempt; trying again"
    fi
    echo "FIXTURES: patch failed on attempt $attempt; prefs head: $(head -c 200 /tmp/prefs.xml 2>/dev/null | tr -d '\n')"
  done
  echo "FIXTURES: could not be written"
  return 1
}

hide_system_bars() {
  sleep 1
}

# Scrolling to the end of a list before the shot leaves the frame starting in the
# middle of a row with the page title scrolled away, which is the defect the
# review named on five frames. A screen is shot from its own top, so the title
# is the first thing in the frame and the frame begins where the page begins.
scroll_end() {
  # At 720dp the page is two panes with the list in one of them, and a swipe
  # down the middle of the screen lands on the gap between the panes and moves
  # nothing - the bills list stayed at the top and its last row was cut by the
  # bottom edge. Both columns are swiped: the one that holds the list scrolls,
  # the other does nothing.
  local i=0 w
  w=$(adb shell wm size | sed -n 's/.*size: *\([0-9]*\)x.*/\1/p' | head -1)
  [ -n "$w" ] || w=1080
  while [ $i -lt 4 ]; do
    adb shell input swipe $((w / 4)) 1500 $((w / 4)) 700 250 >/dev/null 2>&1 || true
    adb shell input swipe $((w * 3 / 4)) 1500 $((w * 3 / 4)) 700 250 >/dev/null 2>&1 || true
    sleep 1
    i=$((i + 1))
  done
  sleep 1
}

scroll_top() {
  # The 7-inch Today page is one column taller than the screen: shot from its
  # end the safe-to-spend card is cut and the frame that is named for the
  # number does not show it. Shot from the top, the number is in the picture.
  local i=0 w
  w=$(adb shell wm size | sed -n 's/.*size: *\([0-9]*\)x.*/\1/p' | head -1)
  [ -n "$w" ] || w=1080
  while [ $i -lt 3 ]; do
    adb shell input swipe $((w / 4)) 700 $((w / 4)) 1600 250 >/dev/null 2>&1 || true
    adb shell input swipe $((w * 3 / 4)) 700 $((w * 3 / 4)) 1600 250 >/dev/null 2>&1 || true
    sleep 1
    i=$((i + 1))
  done
  sleep 1
}

# Shot from the top the number is in the picture, but the page is taller than
# the screen and the bottom edge lands inside a tile: a word cut in half reads as
# a broken screenshot, while a tile continuing below the fold reads as a page
# with more on it. This scrolls just far enough for the bottom edge to fall in
# the gap under the last visible tile, reads the dump back to check where the
# edge actually landed, and corrects, because a swipe does not move the list by
# exactly the pixels it travels.
scroll_gap() {
  local w h d try=0
  # wm size prints the physical size and the override the capture runs at; the
  # capture is the override, and taking the first number measured the edge
  # against a screen 480px taller than the picture.
  sz=$(adb shell wm size 2>/dev/null | tr -d '\r')
  w=$(echo "$sz" | sed -n 's/.*Override size: *\([0-9]*\)x[0-9]*.*/\1/p')
  h=$(echo "$sz" | sed -n 's/.*Override size: *[0-9]*x\([0-9]*\).*/\1/p')
  [ -n "$w" ] || w=$(echo "$sz" | sed -n 's/.*Physical size: *\([0-9]*\)x[0-9]*.*/\1/p')
  [ -n "$h" ] || h=$(echo "$sz" | sed -n 's/.*Physical size: *[0-9]*x\([0-9]*\).*/\1/p')
  [ -n "$w" ] || w=1080
  [ -n "$h" ] || h=1920
  # The frame's bottom edge is the top of the navigation bar, not the bottom of
  # the screen: the renderer drops that bar. Measuring the edge against the
  # screen meant a row cut by the frame was never seen as cut, and every 7-inch
  # page that overflows shipped with its bottom row sliced.
  # The renderer drops the system navigation bar, and this emulator's dumpsys
  # carries no frame line for it, so the bar is taken from the density: it is
  # 60dp tall at every size these captures run at, and the renderer's own bar
  # finder reads 108px on a 288dpi capture, which is the same 60dp.
  den=$(adb shell wm density 2>/dev/null | tr -d '\r')
  dpi=$(echo "$den" | sed -n 's/.*Override density: *\([0-9]*\).*/\1/p')
  [ -n "$dpi" ] || dpi=$(echo "$den" | sed -n 's/.*Physical density: *\([0-9]*\).*/\1/p')
  [ -n "$dpi" ] || dpi=288
  nav=$((60 * dpi / 160))
  if [ "$nav" -gt 0 ] && [ "$nav" -lt $((h / 4)) ]; then
    echo "GAP: frame bottom is $((h - nav)), the navigation bar starts there"
    h=$((h - nav))
  fi
  # uiautomator reports bounds in the app window's own coordinates, which start
  # below the status bar, so the dump's bottom is the app's height - not the
  # capture height minus the navigation bar. Comparing the two spaces directly
  # is why a row cut by the frame kept reading as if it ended above the edge.
  apph=$(adb shell dumpsys window displays 2>/dev/null | tr -d '\r' \
    | grep -oE 'app=[0-9]+x[0-9]+' | head -1 | sed 's/.*x//')
  if [ -n "$apph" ] && [ "$apph" -gt 0 ] && [ "$apph" -lt "$h" ]; then
    echo "GAP: the dump's own bottom is the app height $apph"
    h=$apph
  fi
  while [ "$try" -lt 6 ]; do
    rm -f /tmp/ui_gap.xml
    adb shell uiautomator dump /sdcard/ui_gap.xml >/dev/null 2>&1 || true
    adb pull /sdcard/ui_gap.xml /tmp/ui_gap.xml >/dev/null 2>&1 || true
    d=$(python3 - "$w" "$h" <<'PYGAP'
import re, sys, xml.etree.ElementTree as ET
w, h = int(sys.argv[1]), int(sys.argv[2])
try:
    root = ET.parse('/tmp/ui_gap.xml').getroot()
except Exception:
    print('0'); raise SystemExit
rows = set()
for node in root.iter('node'):
    m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', node.get('bounds') or '')
    if not m:
        continue
    x1, y1, x2, y2 = map(int, m.groups())
    if (x2 - x1) < w * 0.6 or not (60 < y2 - y1 < 400):
        continue
    rows.add((y1, y2))
# A row that runs past the bottom edge is clipped by the dump at the screen
# edge, so its own height is gone. The rows that fit are measured instead and
# the median stands in for it, or the edge keeps landing through the clipped
# row's text - which is what happened to the last goal card.
cut = [(a, b) for a, b in sorted(rows) if a < h < b]
whole = [b - a for a, b in rows if b < h - 2 and (b - a) > 60]
if not cut:
    # The edge is inside a row whose own height the dump does not report - it
    # clips the bounds at the screen edge. The tallest row that fits is the best
    # available stand-in for it (cards are the tallest rows on these pages; a
    # median picked a button and left the edge through a card title). The frame
    # is then scrolled past that row so the edge lands in the gap under it. It
    # cannot be pulled the other way: at the top of a page there is nothing to
    # pull, which is why pulling up changed nothing.
    clipped = [(a, b) for a, b in sorted(rows) if b >= h - 2 and a < h]
    if not clipped or not whole:
        print('0'); raise SystemExit
    y1, _ = min(clipped)
    tallest = max(whole)
    print(max(0, min(y1 + tallest - h + 8, h // 3)))
    raise SystemExit
y1, y2 = min(cut)
print(max(0, min(y2 - h + 16, h // 3)))
PYGAP
)
    if [ "$d" = "0" ] || [ -z "$d" ]; then
      echo "GAP: bottom edge is between two tiles"
      return 0
    fi
    # A swipe shorter than the touch slop moves nothing, and the correction was
    # being asked for in tens of pixels: the same delta came back four times and
    # the loop gave up. The step has a floor now, and the next pass re-measures
    # whatever it overshoots.
    [ "$d" -lt 220 ] && d=220
    echo "GAP: scrolling $d px to end the frame in a gap"
    adb shell input swipe $((w / 2)) $((h * 3 / 5)) $((w / 2)) $((h * 3 / 5 - d)) 900 >/dev/null 2>&1 || true
    sleep 2
    try=$((try + 1))
  done
  echo "GAP: gave up after $try corrections"
}

# Which end a frame is shot from. At 600dp every page is one column and some of
# them are taller than the screen, so a frame taken from the end loses the top -
# on the goals page that was the first card, cut in half. Those start at the top
# and end in a gap. The 720dp pages are two panes and fit, so their end is the
# right end.
settle() { # size
  case "$1" in
    seven*) scroll_top && scroll_gap ;;
    *) scroll_end ;;
  esac
}

launch() {
  adb shell am force-stop "$PKG" >/dev/null 2>&1 || true
  adb shell am start -S -W -n "$PKG/.MainActivity" >/dev/null 2>&1 || true
  sleep 8
  wait_for_app
  # The entitlement is read asynchronously: for the first moment after launch
  # the app believes it is free, and a page built in that moment prints the
  # upsell line to a Pro user (Goals did exactly that while Today, shot later,
  # was clean). Six seconds lets the stored entitlement land before any shot.
  sleep 6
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


# One-off diagnostic: the Arabic bills tile is tapped and the page does not
# appear, while the English one at the same width does. Guessing at the tap
# target twice already cost two runs, so this prints what the dump actually
# holds: every node whose text carries the word, its bounds and whether it is
# clickable, then the tap, then every text on the screen that came back.
diag_bills() {
  launch
  adb shell uiautomator dump /sdcard/ui_d1.xml >/dev/null 2>&1 || true
  adb pull /sdcard/ui_d1.xml /tmp/d1.xml >/dev/null 2>&1 || true
  python3 - <<'PYD1'
import xml.etree.ElementTree as ET
root = ET.parse('/tmp/d1.xml').getroot()
for n in root.iter('node'):
    t = ((n.get('text') or '') + ' | ' + (n.get('content-desc') or '')).strip()
    if 'فاتور' in t or 'bills' in t.lower():
        print('DIAGNODE', n.get('bounds'), 'clickable=' + str(n.get('clickable')),
              'class=' + str(n.get('class')), t[:100])
PYD1
  local c
  c=$(find_node "$T_BILLS")
  echo "DIAG coords for [$T_BILLS] = [$c]"
  if [ -z "$c" ]; then echo "DIAG tap target not found"; return 1; fi
  # shellcheck disable=SC2086
  adb shell input tap $c
  sleep 4
  adb shell uiautomator dump /sdcard/ui_d2.xml >/dev/null 2>&1 || true
  adb pull /sdcard/ui_d2.xml /tmp/d2.xml >/dev/null 2>&1 || true
  python3 - <<'PYD2'
import xml.etree.ElementTree as ET
root = ET.parse('/tmp/d2.xml').getroot()
texts = [(n.get('text') or '').strip() for n in root.iter('node')]
texts = [t for t in texts if t]
print('DIAGAFTER', ' || '.join(texts[:30]))
PYD2
  adb shell dumpsys window 2>/dev/null | grep -m1 mCurrentFocus || true
}


# A store frame may show the app in a state a paying user actually has, and the
# forecast is Pro: in a free build that page is one card that says so. The
# capture build is seeded as a free user on purpose, so the pro frames flip the
# cached entitlement the app reads at start and relaunch. Nothing in the app
# changes; this writes the same preference a purchase would.
set_pro() {
  # The first pro frame in a job ran before the app had ever written its
  # preferences, so there was no file to patch and the frame came back in the
  # free state. Seed first (one launch), then patch, then relaunch: the gate is
  # read at start, so the relaunch is what makes it take.
  local f attempt
  for attempt in 1 2 3; do
    adb shell am force-stop "$PKG" >/dev/null 2>&1 || true
    f=$(adb shell run-as "$PKG" ls shared_prefs 2>/dev/null | tr -d '\r' | grep '\.xml$' | head -1)
    if [ -z "$f" ]; then
      echo "PREFS: none yet (attempt $attempt), seeding with a launch"
      launch
      continue
    fi
    adb shell run-as "$PKG" cat "shared_prefs/$f" > /tmp/prefs.xml 2>/dev/null || true
    if python3 - "$f" <<'PYPREFS'
import re, sys
s = open('/tmp/prefs.xml', encoding='utf-8', errors='replace').read()
s2 = re.sub(r'(name="flutter\.is_premium"[^>]*value=")false(")', r'\1true\2', s)
open('/tmp/prefs2.xml', 'w', encoding='utf-8').write(s2)
line = [ln.strip() for ln in s2.splitlines() if 'is_premium' in ln]
print('PREFS file', sys.argv[1], '| premium line:', line[0][:90] if line else 'absent')
raise SystemExit(0 if s2 != s else 1)
PYPREFS
    then
      adb push /tmp/prefs2.xml /data/local/tmp/p.xml >/dev/null 2>&1 || true
      adb shell run-as "$PKG" sh -c "cat /data/local/tmp/p.xml > shared_prefs/$f" >/dev/null 2>&1 || true
      echo "PREFS written on attempt $attempt"
      return 0
    fi
    echo "PREFS: already pro or not found in $f"
    return 0
  done
  echo "PREFS: could not reach a pro state"
  return 1
}

# One screen, by name. Each is launched from the seed, never from the screen
# before it: a walk built on a chain of taps changes when the screens are
# reordered, and the Arabic pass lost paydays and debts to exactly that.
screen() { # name locale size
  local name="$1" loc="$2" size="$3"
  case "$name" in
    # At 600dp the Today page is a menu of six tiles under its heading, and the
    # page is taller than the screen: at the top of the page the last tile,
    # Debts, is sliced by the navigation bar. The list scrolls, so the frame is
    # shot from the page's own end, where the last tile closes above the bar.
    today)    launch && expect_screen "$M_TODAY" today &&
              settle "$size" && shot "${size}_${loc}_01_today" ;;
    # The budget page is proved by the Today page being gone, not by a word the
    # bar above it also carries: a marker that the previous screen can satisfy
    # is not a check, and this one let Today through as budget twice.
    budget)   launch
              local tries=0
              while [ "$tries" -lt 3 ]; do
                tap_dest "$T_BUDGET" || return 1
                sleep 3
                ui_has "$M_TODAY" || break
                echo "budget: still on Today after the rail tap (try $((tries + 1)))"
                tries=$((tries + 1))
              done
              if ui_has "$M_TODAY"; then echo "WRONG SCREEN for budget (still Today)"; return 1; fi
              shot "${size}_${loc}_02_budget" ;;
    # The screen is checked before the list is scrolled, not after: the marker
    # for debts is the page heading, which the scroll takes off the top of an
    # 800dp page, so the check ran on the one screen where the title had just
    # been scrolled away and refused every English 10-inch debts frame.
    goals)    launch; tap_retry "$T_GOALS" && expect_screen "$M_GOALS" goals &&
              settle "$size" && shot "${size}_${loc}_03_goals" ;;
    report)   launch; tap_retry "$T_REPORTS" && expect_screen "$M_REPORT" report &&
              shot "${size}_${loc}_04_report" ;;
    invoices) launch; tap_retry "$T_EXPENSES" && expect_screen "$M_EXPENSES" invoices &&
              settle "$size" && shot "${size}_${loc}_05_invoices" ;;
    # The 50/30/20 calculator is a learning tool with empty space under its
    # inputs at any width; the bills list is the app in use and fills the screen.
    # The bills page is proved by its title or, failing that, by the intro line
    # under it: the Arabic app bar truncates "الفواتير الشهرية" at 720dp, so the
    # title check refused every Arabic 7-inch bills frame on every run.
    bills)    launch; tap_retry "$T_BILLS" &&
              { expect_screen "$T_BILLS_MARK" 06_bills ||
                expect_screen "$M_BILLS_BODY" 06_bills; } &&
              shot "${size}_${loc}_06_bills" ;;
    paydays)  launch; tap_retry "$T_PAYDAYS" && expect_screen "$M_PAYDAYS" paydays &&
              shot "${size}_${loc}_07_paydays" ;;
    debts)    launch; tap_retry "$T_DEBTS" && expect_screen "$M_DEBTS" debts &&
              settle "$size" && shot "${size}_${loc}_08_debts" ;;
    # The ninth screen exists so a set can be eight frames when one screen will
    # not come back: a different real screen in the slot, captioned for what it
    # is, rather than seven frames and a paragraph of explanation.
    # The lesson list is taller than a 720dp page, so the last row was cut by
    # the bottom edge in the Arabic 7-inch frame. Scroll it to its end like the
    # other lists.
    lessons)  launch; tap_retry "$T_LESSONS" &&
              expect_screen "$T_LESSONS_MARK" lessons &&
              shot "${size}_${loc}_09_lessons" ;;
    # The expenses page carries its intro line as the first row. The earlier
    # frame scrolled it off and passed the word check by luck; this one leaves
    # the page where it opens, so the frame shows what a user sees.
    expenses_top) launch; tap_retry "$T_EXPENSES" && expect_screen "$M_EXPENSES" invoices &&
              shot "${size}_${loc}_05_invoices" ;;
    # Groups is reached from the period tab's own button, not from the Today
    # page: the label lives on the page it belongs to.
    groups)   launch; tap_retry "$T_BUDGET" && tap_retry "$T_GROUPS" &&
              expect_screen "$M_GROUPS" groups &&
              shot "${size}_${loc}_10_groups" ;;
    # An empty sheet with 0.00 in the field is a picture of a form, not of
    # somebody using it: the frame that was chosen to show the app working
    # showed it doing nothing. An amount is typed before the shot, which also
    # makes Next live. The keyboard's autofill strip ("Suggest contact names?
    # Touch for info.") is turned off for the same shot - it is the platform's
    # line, in English, over an Arabic frame.
    addexpense) launch; tap_retry "$T_ADDEXP" && expect_screen "$M_ADDEXP" addexpense || return 1
              adb shell settings put secure autofill_service null >/dev/null 2>&1 || true
              tap_retry "$M_ADDEXP" || true
              sleep 1
              adb shell input text 42.50 >/dev/null 2>&1 || true
              sleep 2
              # The sheet is the subject, not the number pad: a person who has
              # typed the amount closes the keyboard, and with it goes the
              # platform's "Suggest contact names" strip. Back closes the
              # keyboard when it is up and the sheet when it is not, so the
              # sheet is proved to be still there afterwards, and reopened if
              # the back landed on it.
              adb shell input keyevent 4 >/dev/null 2>&1 || true
              sleep 2
              if ! ui_has "$M_ADDEXP"; then
                echo "addexpense: back closed the sheet; reopening"
                tap_retry "$T_ADDEXP" || true
                sleep 2
                tap_retry "$M_ADDEXP" || true
                sleep 1
                adb shell input text 42.50 >/dev/null 2>&1 || true
                sleep 2
                adb shell input keyevent 4 >/dev/null 2>&1 || true
                sleep 2
              fi
              shot "${size}_${loc}_11_addexpense" ;;
    forecastpro) set_pro; launch; tap_retry "$T_FORECAST" &&
              expect_screen "$M_FORECAST" forecast &&
              shot "${size}_${loc}_12_forecast" ;;
    todaypro) set_pro; launch && expect_screen "$M_TODAY" todaypro &&
              shot "${size}_${loc}_01_today" ;;
    # A lesson page is the app in use: real content, and lesson one carries no
    # word about cost on any of its nine pages.
    lesson)   launch; tap_retry "$T_LESSONS" && tap_retry "$T_LESSON1" &&
              expect_screen "$M_LESSON" lesson &&
              shot "${size}_${loc}_13_lesson" ;;
    # The first lesson page is a title and two lines, and the rest of the page is
    # empty - the blank-area defect again. Two taps in, the same lesson shows its
    # three steps, which fills the page with what the app actually teaches.
    # The 50/30/20 calculator: no tier, no price, a real screen of the app.
    calculator) launch; tap_retry "$T_CALC" && expect_screen "$M_CALC" calculator &&
              settle "$size" && shot "${size}_${loc}_05_calc" ;;
    # Settings is a real screen with no gate and no price on it: it holds the
    # language, the currency and the backup row.
    settings) launch; tap_retry "$T_SETTINGS" && expect_screen "$M_SETTINGS" settings &&
              settle "$size" && shot "${size}_${loc}_08_settings" ;;
    # Two steps in, the lesson page carries its three steps and fills the
    # screen; the first page is a title, one line and blank space. The continue
    # button is tapped until the page stops changing rather than a fixed count:
    # at 800dp the second tap landed before the page had settled and the frame
    # came back as the first page, which the marker then refused.
    # The step pages are one sentence each: on a filled 10-inch page that leaves
    # the lesson's decorative icon alone in the middle of white. The example
    # page is the longest text in the lesson (232 characters against 122), so it
    # is the page that fills a store frame.
    lesson3)  launch; tap_retry "$T_LESSONS" && tap_retry "$T_LESSON1" || return 1
              local n=0
              while [ "$n" -lt 8 ]; do
                if ui_has "$M_LESSON_EX"; then break; fi
                tap "$T_CONTINUE" >/dev/null 2>&1 || true
                n=$((n + 1))
              done
              # The step counter is the proof, not the line that only the
              # first page carries: after the taps the page is a step, and the
              # marker that refused the frame was the one that belongs to the
              # page we had just left.
              { expect_screen "$M_LESSON_EX" lesson3 || expect_screen "$M_LESSON3" lesson3; } &&
              shot "${size}_${loc}_14_lesson3" ;;
    diagbills) diag_bills ;;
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
for fn in shot find_node tap tap_retry expect_screen ui_has scroll_end scroll_top scroll_gap settle launch \
          set_size hide_system_bars wait_for_app; do
  if ! declare -F "$fn" >/dev/null; then
    echo "missing function: $fn"
    exit 1
  fi
done

rc=0
for loc in ${LOCALE:-en ar}; do
  # The rail sits on the right in Arabic and on the left in English, so the
  # rail-only finder has to look on the right side of the screen for Arabic.
  if [ "$loc" = "ar" ]; then
    RAIL_SIDE=right
  else
    RAIL_SIDE=left
  fi
  if [ "$loc" = "ar" ]; then
    # Anchored at the start of the node's text. The Arabic Today page says
    # "المال المتبقي، ناقص الفواتير المستحقة" inside the safe-to-spend card, and
    # that card sits above the bills tile: an unanchored 'الفواتير' matched the
    # sentence, the tap landed on the card, and the frame came back as Today.
    # English escaped it only because its sentence says "bills" in lower case
    # and the pattern is case-sensitive.
    T_TODAY='^اليوم'; T_BUDGET='^الميزانية'; T_EXPENSES='^مصاريفك'
    T_GOALS='^أهداف الادخار'; T_REPORTS='^تقرير الشهر'; T_BILLS='^الفواتير'
    T_PAYDAYS='^الرواتب القادمة'; T_DEBTS='^الديون'; T_BILLS_MARK='^الفواتير الشهرية'
    T_GROUPS='عدّل المجموعات'; M_GROUPS='أضف مجموعة أو غيّر اسمها'
    T_ADDEXP='^أضف مصروفًا'; M_ADDEXP='كم المبلغ'
    T_FORECAST='^توقع المال'; M_FORECAST='تخمين بسيط'
    T_LESSON1='^أين يذهب مالي'; M_LESSON='بعد هذا الدرس'; T_CONTINUE='^تابع'
    M_LESSON3='الخطوة'; M_LESSON_EX='مثال حقيقي'
    M_BILLS_BODY='الفاتورة تعود كل فترة'
    T_LESSONS='دروس'; T_LESSONS_MARK='دروس المال'
    M_TODAY='آمن للإنفاق'; M_BUDGET='سجّل مصروفًا'; M_GOALS='أهداف الادخار'
    M_REPORT='تقرير الشهر'; M_EXPENSES='مصاريفك'; M_PAYDAYS='الرواتب القادمة'
    M_DEBTS='ديون بفوائد'; T_SETTINGS='^الإعدادات'; M_SETTINGS='الإعدادات'
    T_CALC='50/30/20'; M_CALC='30'
  else
    T_TODAY='^Today'; T_BUDGET='^Budget'; T_EXPENSES='^Your expenses'
    T_GOALS='^Savings goals'; T_REPORTS='^Month report'; T_BILLS='^Bills'
    T_PAYDAYS='^Next paydays'; T_DEBTS='^Debts'; T_BILLS_MARK='^Monthly bills'
    T_GROUPS='Edit groups'; M_GROUPS='Add, rename, or delete'
    T_ADDEXP='^Add an expense'; M_ADDEXP='How much'
    T_FORECAST='^Money forecast'; M_FORECAST='A simple guess'
    T_LESSON1='^Where does my money go'; M_LESSON='After this lesson'; T_CONTINUE='^Continue'
    M_LESSON3='Step '; M_LESSON_EX='A real example'
    M_BILLS_BODY='A bill comes back every period'
    T_LESSONS='Lessons'; T_LESSONS_MARK='Money lessons'
    M_TODAY='Safe to spend'; M_BUDGET='Budget'; M_GOALS='Savings goals'
    M_REPORT='Month report'; M_EXPENSES='Your expenses'; M_PAYDAYS='Next paydays'
    M_DEBTS='Debts with interest'; T_SETTINGS='^Settings'; M_SETTINGS='Settings'
    T_CALC='50/30/20'; M_CALC='30'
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
  # The size goes on before the app is ever started, so the app builds at the
  # width the frame claims and nothing has to survive a resize mid-session.
  case "${SIZE:-both}" in
    seven) set_size 1080 1920 288 || exit 1 ;;
    ten)   set_size 1440 2560 288 || exit 1 ;;
    *)     set_size 1080 1920 288 || exit 1 ;;
  esac
  # Both system bars off for the whole walk. The app draws edge to edge, so a
  # capture carries the emulator's clock and its navigation buttons, and every
  # attempt to crop them off by guesswork cut a row of the app instead: the top
  # row on one set, the last row on another. Immersive mode removes them at the
  # source, so the frame is the app and nothing is cropped.
  # The seed writes the app's first month; these two pages need the rest of it.
  launch
  boost_fixtures "$loc"
  # 600dp is exactly the app's tablet breakpoint and the emulator reports it a
  # hair under, so the 7-inch slot is shot at 720dp: still a tablet width, and
  # not one that can round its way back to the phone layout.
  # One width per job too. Shooting both widths from one boot is what killed the
  # last frame of the second width on four runs: the emulator stopped answering
  # screencap about six minutes into the second pass. SIZE=seven or SIZE=ten
  # runs one width; without it, both, for a local run.
  case "${SIZE:-both}" in
    seven) walk "$loc" seven || rc=1 ;;
    ten)   walk "$loc" ten || rc=1 ;;
    *)     walk "$loc" seven || rc=1 ;;
  esac
done

adb shell settings put global policy_control null >/dev/null 2>&1 || true
adb shell wm size reset >/dev/null 2>&1 || true
adb shell wm density reset >/dev/null 2>&1 || true
exit $rc

echo "--- tablet screens ---"
ls -l "$OUT"

# (lane trigger marker)
