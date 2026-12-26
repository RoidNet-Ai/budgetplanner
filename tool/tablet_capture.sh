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

# The four numbers, from a trap installed before anything else in the script.
# A summary declared after the walk never prints when the walk stops the run: on
# 25 December the seven-inch set died at the calculator and said nothing at all,
# and a missing summary reads as a clean run. Signals are trapped too, so a run
# killed by a timeout still says what it had.
# "Shipped anyway" is the count of frames a criterion rejected and the walk kept:
# it must be zero, and it is printed so that zero means something rather than
# meaning nobody looked.
SUMMARY_DONE=0
summary() {
  local n refused shipped
  [ "$SUMMARY_DONE" = 1 ] && return 0
  SUMMARY_DONE=1
  n=$(ls "$OUT"/*.png 2>/dev/null | wc -l | tr -d ' ')
  refused=$(printf '%s' "${REFUSED:-}" | wc -w | tr -d ' ')
  shipped=$(printf '%s' "${SHIPPED_ANYWAY:-}" | wc -w | tr -d ' ')
  echo "frames captured $n, refused $refused, failed-a-criterion-and-shipped-anyway $shipped"
  if [ -n "${ERRORS:-}" ]; then
    echo "CHECKS THAT COULD NOT RUN, refused as errors and not as decisions:$ERRORS"
  fi
  if [ -n "${OFFSET_CUT:-}" ]; then
    echo "BOTTOM CUT frames, kept for the composer to trim or refuse:$OFFSET_CUT"
  fi
  if [ -n "${UNVERIFIED:-}" ]; then
    echo "UNVERIFIED frames, in the set and unchecked:$UNVERIFIED"
  fi
}
trap summary EXIT
trap 'summary; exit 130' INT
trap 'summary; exit 143' TERM
trap 'summary; exit 129' HUP

# How far to nudge the two screens whose bottom edge lands on a row of content.
#
# These are starting values, not computed ones. Where a frame's bottom edge
# falls depends on what sits below it, and what sits below it is not in the
# picture - which is how the 7-inch goals frame came back with the fourth
# card's progress bar cut in half. So the loop is shoot, compose, look, and
# these numbers are corrected by looking. Override them from the environment to
# try another value without editing this file.
NUDGE_BUDGET=${NUDGE_BUDGET:-140}      # budget list, both languages: one card pitch
# Zero now, and the nudge is what sliced a line of text: it scrolled the page
# so a card ended at the bottom edge, which pushed the intro line's top rows
# under the app bar - a sliced line in the seven-inch goals frame. The page
# fills on its own with the seeded goals, so there is nothing to nudge.
NUDGE_GOALS_EN=${NUDGE_GOALS_EN:-0}    # goals page, English
NUDGE_GOALS_AR=${NUDGE_GOALS_AR:-0}    # goals page, Arabic
# Paydays used to scroll to the end of the page, which put the first row under the app
# bar and cut a line: the guard refused the frame. One card pitch, like the budget list.
# 140 was tried in run 51570645936: the page moved, and the guard still refused -
# "app bar bottom at row 144, 11 text nodes, 0 cross it, 200 dark pixels in the first 3
# rows under the bar". A nudge that lands a line under the bar is the same defect as
# scrolling to the end, one row later. So the page is shot where it opens; the guard
# refuses it if the bottom is cut, which is the honest way to find the right number.
NUDGE_PAYDAYS=${NUDGE_PAYDAYS:-0}      # paydays page, both languages
NUDGE_DEBTS=${NUDGE_DEBTS:-40}          # debts page: one nudge, asserted before the shot

# A capture that comes back empty is not a frame: the last shot of the English
# job landed as a 0-byte file on three runs in a row. One retry, then a loud
# failure, so a broken set never reaches the renderer looking like a set.
# The system bars are measured, not guessed: the app draws edge to edge, so a
# capture carries the status bar and the navigation bar, and the renderer needs
# the rows to drop. dumpsys reports each bar's own frame, so every frame ships
# with the two numbers that belong to it instead of a colour heuristic that
# leaves the clock in the picture.
record_insets() { # name
  adb shell dumpsys window windows 2>/dev/null | tr -d '\r' > /tmp/win_$1.txt || true
  # Which windows are the system's own bars, and where they sit in the frame.
  #
  # On the Nexus 10 the old query matched nothing, so every sidecar said
  # bars=unknown and the composer fell back to its colour guess - and the clock
  # and the taskbar stayed in the picture. The device is not the problem: a
  # tablet has a Taskbar window rather than a navigation bar, and the status
  # bar's window is named StatusBar, not the ITYPE_ constant the old grep looked
  # for. Every frame is in dumpsys window; the query was wrong.
  python3 - /tmp/win_$1.txt "$OUT/$1.insets" <<'PYBARS' || true
import re, sys
src, dst = sys.argv[1], sys.argv[2]
try:
    txt = open(src, errors='replace').read()
except Exception:
    txt = ''
rows = []
for block in re.split(r'\n\s*Window #', txt):
    head = block.split('\n', 1)[0]
    m = re.search(r'Window\{[^}]*?\s([A-Za-z][\w.]*)\}', head)
    name = m.group(1) if m else ''
    if not re.search(r'StatusBar|NavigationBar|NavBar|Taskbar', name):
        continue
    f = re.search(r'(?:m)?Frame=\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]', block)
    if not f:
        continue
    rows.append('%s frame=[%s,%s][%s,%s]' % ((name,) + f.groups()))
open(dst, 'w').write('\n'.join(rows) + ('\n' if rows else ''))
PYBARS
  # An empty sidecar is not "the bars are zero rows". It is "this emulator did
  # not answer the question", and the two need different fixes: a zero-height
  # bar is a device with no bar, an empty file is a query that matched nothing.
  # The previous version piped the dump into the file and hid the difference
  # behind `|| true`, so sixty-four 0-byte sidecars shipped looking like
  # success and the composer fell back to its pixel guess on every frame.
  if [ ! -s "$OUT/$1.insets" ]; then
    # With immersive on there are no bars, so an empty dump is the answer rather
    # than a failure: the composer is told zero, which is a measurement, instead
    # of being left to guess. Without immersive it is still the query matching
    # nothing, and that stops the run.
    # The raw dump is kept with the frame when the parse found nothing, so the
    # next person can read what the device actually printed instead of being
    # told "no bars found" a third time.
    cp /tmp/win_$1.txt "$OUT/$1.windows.txt" 2>/dev/null || true
    if [ "${IMMERSIVE:-0}" = "1" ]; then
      # Not zero. Run 51561024154 wrote "immersive=1 bars=0x0" on seven frames that
      # plainly carried the status bar and the tablet taskbar, and the composer
      # believed it: a zero is a claim of absence, and this dump did not make that
      # claim - it matched nothing. Unknown sends the composer to the pixels, which
      # is the honest reading of a question this emulator did not answer.
      echo "immersive=unverified bars=unknown" > "$OUT/$1.insets"
      echo "insets $1: no bar frames in the dump, so nothing was measured - written as"
      echo "unknown rather than zero, and the composer measures the pixels for this frame"
      return 0
    fi
    echo "INSETS NOT MEASURED for $1: dumpsys reported no ITYPE_STATUS_BAR or"
    echo "ITYPE_NAVIGATION_BAR frame, so the sidecar is empty. This is the query"
    echo "matching nothing on this emulator, not a bar of zero rows. The composer"
    echo "would fall back to its pixel guess for every frame, so the run stops here."
    exit 1
  fi
  echo "insets $(tr -d '\r' < "$OUT/$1.insets" | tr '\n' ' ' | cut -c1-160)"
}

# What this capture is, in its own file. The composer compares the slug with the
# slot it is filling and the width class with the folder it was found in, so a
# frame that is the wrong screen, or the right screen at the wrong width, fails
# by name instead of shipping. A capture with no provenance line is one the
# composer cannot vouch for, and it refuses that too.
record_meta() { # name
  local name="$1" siz lang num slug pw ph dpi dp cls title
  IFS=_ read -r siz lang num slug <<<"$name"
  [ -n "${slug:-}" ] || slug="$num"
  read -r pw ph < <(python3 - "$OUT/$name.png" <<'PYPNG'
import struct, sys
with open(sys.argv[1], 'rb') as fh:
    head = fh.read(33)
w, h = struct.unpack('>II', head[16:24])
print(w, h)
PYPNG
)
  dpi=$(adb shell wm density | sed -n 's/Physical density: *\([0-9]*\).*/\1/p' | head -1)
  title="${MARK_OK:-unverified}"
  if [ -z "${pw:-}" ] || [ -z "${ph:-}" ] || [ -z "${dpi:-}" ] || [ "${dpi:-0}" = "0" ]; then
    echo "META NOT WRITTEN for $name: no frame size or no density, so the capture"
    echo "cannot say what it is. A frame with no provenance is not in the set."
    return 1
  fi
  dp=$(( pw * 160 / dpi ))
  case "$siz" in seven|ten) cls="$siz" ;; *) cls="unknown" ;; esac
  {
    echo "meta slug=$slug title=$title size=${pw}x${ph} density=$dpi dp=$dp width_class=$cls offset=${OFFSET_USED:-0} verified_at=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  } >> "$OUT/$name.insets"
  echo "meta $name: slug=$slug title=$title ${pw}x${ph} ${dpi}dpi = ${dp}dp $cls"
}

# A frame with a line of text cut through by the app bar's bottom edge is not a
# frame. Measured on 2026-12-24: the status bar's hidden space is 102 rows at 7
# inches and 137 at 10, the app bar under it is 56dp and ends at row 203 or 238,
# and a page at its natural top has 36 to 40 rows of clear space below that. So
# any scroll bigger than those few rows puts a line under the bar, and it lands
# mid-glyph unless it happens to fall in a gap. Six of 32 frames shipped cut
# that way on a green run. The picture decides, not the dump: Flutter clips a
# half-hidden line's bounds to the viewport, so the dump calls it clean.
ui_dump_retry() {  # path
  local out="$1" i=0
  while [ "$i" -lt 3 ]; do
    adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
    adb pull /sdcard/ui.xml "$out" >/dev/null 2>&1 || true
    # A dump with no words in it is Flutter's semantics tree not being ready,
    # not a screen with no text: 19 of 34 frames came back wordless on
    # 2026-12-24 while the same page dumped fine in the next job, and each one
    # was reported unverified. Three tries, two seconds apart.
    if grep -qE 'text="[^"]+"|content-desc="[^"]+"' "$out" 2>/dev/null; then
      return 0
    fi
    i=$((i + 1)); sleep 2
  done
  return 1
}

# Is a line cut by whatever sits at the bottom of this screen? The dump names the
# page's own scrollable viewport, so the edge is exact per frame - a tab screen's
# ends at the app nav bar (1668 at 7 inches), a pushed page's at the taskbar (1812).
# Two frames of run 51570645936 were cut this way (02_budget at the nav bar,
# 05_invoices at the taskbar) and both shipped before anyone looked.
nav_slice() {  # name
  python3 tool/nav_slice_check.py --dump "/tmp/ui-$1.xml" --frame "$OUT/$1.png" --name "$1"
}

# The app window must be the whole display, and the only chrome below it may be
# the navigation bar. On 2026-12-25 every capture carried the launcher's taskbar
# at the bottom - the app drawer, Gmail, Chrome, Photos - and the app window
# ended about 140 rows above the display, so the calc page lost its last line
# before the composer ever saw it and the device drawn in every frame was 140
# rows shorter than the screen it claims to be.
#
# The first version of this check refused only when the window stopped more than
# 160 rows short, which let the 140-row taskbar through - a threshold picked to
# fit the defect instead of measuring it. The window manager already knows the
# answer, so the test is an identity: the app window's bottom edge must equal the
# top of the navigation bar, or the display's bottom edge when there is none. A
# Taskbar window is not chrome and is refused whatever its height, because that
# is the thing that was in the picture.
window_check() {  # name
  python3 - "$1" "/tmp/win_$1.txt" "$OUT/$1.nobars" <<'PYWIN'
import re, subprocess, sys
name, dump = sys.argv[1], sys.argv[2]
try:
    txt = open(dump, errors='replace').read()
except Exception:
    txt = ''
disp = subprocess.run(['adb', 'shell', 'wm', 'size'], capture_output=True, text=True).stdout
m = re.search(r'size:\s*(\d+)x(\d+)', disp)
if not m:
    print('WINDOW UNMEASURED %s: wm size said %r' % (name, disp.strip()))
    raise SystemExit(0)
dw, dh = int(m.group(1)), int(m.group(2))
app = None
nav_top = None
taskbar = None
for block in re.split(r'\n\s*Window #', txt):
    head = block.split('\n', 1)[0]
    f = re.search(r'(?:m)?Frame=\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]', block)
    if not f:
        continue
    x1, y1, x2, y2 = (int(v) for v in f.groups())
    if 'budgetplanner' in head or 'budgetplanner' in block.split('mFrame=')[0]:
        app = (x1, y1, x2, y2)
    elif re.search(r'Taskbar', head):
        taskbar = (x1, y1, x2, y2)
    elif re.search(r'NavigationBar|NavBar', head):
        nav_top = y1 if nav_top is None else min(nav_top, y1)
if app is None:
    print('WINDOW UNMEASURED %s: no window for the app in the dump' % name)
    raise SystemExit(0)
bottom = app[3]
expect = dh if nav_top is None else nav_top
print('window %s: display %d rows, app window [%d,%d][%d,%d], %s at %d'
      % (name, dh, app[0], app[1], app[2], app[3],
         'navigation bar' if nav_top is not None else 'display bottom', expect))
if bottom == dh:
    # The app fills the display: immersive took. A bar window can still be listed -
    # API 30 keeps the navigation bar's window record at its old frame while the app
    # covers it - so the presence of a bar is not evidence that it is over the app.
    print('window %s: display %d rows, app window fills it - immersive took' % (name, dh))
    open(sys.argv[3], 'w').write('immersive: the app window is the display\n')
    raise SystemExit(0)
if taskbar is not None:
    print('REFUSED %s: a Taskbar window is on screen at [%d,%d][%d,%d] - the launcher is'
          % (name, taskbar[0], taskbar[1], taskbar[2], taskbar[3]))
    print('  drawing its taskbar over the app, so the app window is not the device and')
    print('  content at the bottom of a page is lost. Boot an image without a taskbar or')
    print('  hide it; the frame is not in the set.')
    raise SystemExit(1)
if bottom == dh and nav_top is None:
    # The app fills the display: there is no bar and nothing to crop. The composer
    # already honours a .nobars marker by pasting the capture whole, but nothing
    # ever wrote one, so an immersive capture would still have had 120 rows taken
    # off its bottom - the same defect moved from the walk into the composer.
    open(sys.argv[3], 'w').write('immersive: the app window is the display\n')
if bottom != expect:
    print('REFUSED %s: the app window ends at row %d and the %s starts at row %d - %d rows'
          % (name, bottom, 'navigation bar' if nav_top is not None else 'display bottom',
             expect, expect - bottom))
    print('  of the display are neither the app nor chrome, so the frame is of a smaller')
    print('  device than the one it claims. Not in the set.')
    raise SystemExit(1)
PYWIN
}

bar_slice() {  # name
  # The dump must be of the moment the frame was taken. On 2026-12-25 the
  # seven-inch Today frame came back with the page scrolled - the card's top
  # edge above the app bar, "Safe to spend today" hidden, 271.00 sliced through
  # its digits - and the dump the check read said the page was at its top, with
  # the card at row 160 and the label present. So the check was judging a
  # different moment than the picture. The walk already dumps at shot time for
  # the route assertion; that dump is the one to judge, and the later one is only
  # a fallback for a screen that has none.
  if [ -s "/tmp/ui-shot-$1.xml" ]; then
    cp "/tmp/ui-shot-$1.xml" "/tmp/ui-$1.xml" 2>/dev/null || true
  else
    ui_dump_retry "/tmp/ui-$1.xml" || true
  fi
  # The dump ships with the frame, so the check's verdict can be re-run and
  # argued with after the run instead of being taken on trust from a log line.
  cp "/tmp/ui-$1.xml" "$OUT/$1.ui.xml" 2>/dev/null || true
  python3 tool/bar_slice_check.py --dump "/tmp/ui-$1.xml" --frame "$OUT/$1.png" --name "$1"
}

# Scroll until the app bar's bottom edge lands in a gap, then shoot from there.
#
# A page is scrolled at all only to move the app's own bottom navigation off a
# title; and because the app bar has no bottom padding, the same scroll can put
# a line of text under it. Candidates are tried in order and the first offset
# that cuts nothing wins. If none does, the frame is refused by name instead of
# shot: a frame with a sliced line is worse than a missing frame.
# One clock for the whole set.
CAPTURE_DATE="${CAPTURE_DATE:-121512002026.00}"   # 15 December 2026, 12:00
CAPTURE_TZ="${CAPTURE_TZ:-Europe/Istanbul}"

pin_clock() {
  adb root >/dev/null 2>&1 || true
  sleep 2
  adb wait-for-device >/dev/null 2>&1 || true
  adb shell setprop persist.sys.timezone "$CAPTURE_TZ" >/dev/null 2>&1 || true
  adb shell "date $CAPTURE_DATE" >/dev/null 2>&1 || true
  local now
  now=$(adb shell date 2>/dev/null | tr -d '\r')
  echo "clock: now reads '$now' (pinned to $CAPTURE_DATE $CAPTURE_TZ, best effort)"
}

nudge_clean() {  # name rows...
  local name="$1"; shift
  local prev=0 cand delta
  # A probe set that is all the same number is not a search. The pitch comes from
  # the dump, and when that measurement fails every candidate becomes 0: on 26
  # December Arabic ten-inch paydays probed offset 0 three times, found the bottom
  # cut every time, and reported a search that had never moved the page. A
  # measurement that fails must not produce a plausible list, so a set with fewer
  # than two distinct offsets is refused here and the caller falls back.
  local distinct
  distinct=$(printf '%s\n' "$@" | sort -un | wc -l)
  if [ "$distinct" -lt 2 ]; then
    echo "nudge_clean $name: every candidate offset is the same number ($*), so the row pitch measurement produced no search; refusing this probe set"
    return 3
  fi
  # The dump taken before the first scroll: the page's own top, to judge every
  # later candidate against. On 26 December the loop accepted 392 rows on
  # seven/en budget because the bottom thinned out there, and 392 rows had
  # already taken the period header off the top - a clean bottom bought with a
  # lost headline, which is the trade the composer's rule exists to refuse.
  local base="/tmp/nudge-top-$name.xml"
  rm -f "$base" 2>/dev/null || true
  for cand in "$@"; do
    delta=$((cand - prev)); prev=$cand
    if [ "$delta" -ne 0 ]; then scroll_rows "$delta" || true; sleep 1; fi
    adb wait-for-device >/dev/null 2>&1 || true
    adb exec-out screencap -p > /tmp/nudge-probe.png 2>/dev/null || true
    ui_dump_retry /tmp/nudge-probe.xml || true
    [ -s "$base" ] || cp /tmp/nudge-probe.xml "$base" 2>/dev/null || true
    python3 tool/bar_slice_check.py --dump /tmp/nudge-probe.xml \
      --frame /tmp/nudge-probe.png --name "probe-$name@$cand"; local rc=$?
    if [ "$rc" -eq 0 ]; then
      # The probe and the judge have to measure the same edge. This used to
      # return success on the app bar's edge alone, and the shipping check then
      # refused the same frame on its bottom edge - the probe passed at 0 rows on
      # ten-inch budget while edge_thin cut it, so the frame was shot, composed
      # and refused with the probe's success still in the log. Success now means
      # the check that refuses would keep this frame.
      local thin trc
      thin=$(python3 tool/edge_thin.py /tmp/nudge-probe.png 2>&1); trc=$?
      if [ "$trc" -eq 0 ]; then
        if [ "$cand" -ne 0 ] && [ -s "$base" ] && \
           ! python3 tool/nav_slice_check.py --dump /tmp/nudge-probe.xml \
               --same-top "$base" --name "$name" >/dev/null 2>&1; then
          echo "nudge_clean $name: $cand rows clears the bottom but takes the page's top off; next candidate"
          continue
        fi
        # The probe and the shot are two pictures. On 26 December a candidate
        # passed here and the frame was cut when it was shot: ten_ar_05_invoices
        # came back with a line sliced at the bottom edge, and the lane's own
        # check said so while nudge_clean had already accepted the offset. So a
        # candidate is confirmed the way shot() takes a picture - settle, dump,
        # screencap - and must pass the same two checks on the second picture
        # before it is accepted.
        #
        # The lesson from the first version of this step, and it generalises: a
        # guard you add to protect a screen has to be checked against the guard
        # that already protects that screen. This confirmation scrolled the one
        # screen that must never be scrolled - a labelled figure is shot at the
        # page top - and took the Arabic budget page's period header off the
        # frame. Two guards, each correct alone, wrong together. Any step added
        # here that can move the page must ask takes_labelled_figure first.
        sleep 2
        adb wait-for-device >/dev/null 2>&1 || true
        adb exec-out screencap -p > /tmp/nudge-confirm.png 2>/dev/null || true
        ui_dump_retry /tmp/nudge-confirm.xml || true
        if [ -s /tmp/nudge-confirm.png ] && \
           ! python3 tool/bar_slice_check.py --dump /tmp/nudge-confirm.xml \
               --frame /tmp/nudge-confirm.png --name "confirm-$name@$cand" >/dev/null 2>&1; then
          echo "nudge_clean $name: $cand rows passed the probe and is cut on the second look"
          if takes_labelled_figure "$name"; then
            # A labelled figure is shot at the page top and never scrolled, so
            # the second look may not send this screen to another offset: doing
            # that on 26 December took the Arabic budget page's period header off
            # the top, which is the frame Musa asked for.
            echo "nudge_clean $name: this screen is shot at the page top, so it stays at $cand rows"
            return 0
          fi
          echo "nudge_clean $name: next candidate"
          continue
        fi
        if [ -s /tmp/nudge-confirm.png ] && \
           ! python3 tool/edge_thin.py /tmp/nudge-confirm.png >/dev/null 2>&1; then
          echo "nudge_clean $name: $cand rows passed the probe and its bottom thins out only on the first look"
          if takes_labelled_figure "$name"; then
            echo "nudge_clean $name: this screen is shot at the page top, so it stays at $cand rows"
            return 0
          fi
          echo "nudge_clean $name: next candidate"
          continue
        fi
        echo "nudge_clean $name: the bar's edge is in a gap and the bottom thins out at $cand rows"
        return 0
      fi
      echo "nudge_clean $name: the bar's edge is in a gap at $cand rows but the bottom edge is $([ "$trc" -eq 1 ] && echo cut || echo unjudged), so the page moves on: $thin"
      continue
    fi
    if [ "$rc" -eq 2 ]; then
      # Not measured is not a cut, and refusing the frame because the check
      # could not see it is how a page that never scrolled at 10 inches (all
      # five probes said NOTHING MOVED) lost its budget frame on 2026-12-24.
      # Keep the page where it is and let shot's own check name the frame.
      echo "nudge_clean $name: the bar could not be measured at $cand rows; keeping the page here rather than refusing it unseen"
      return 0
    fi
  done
  # No offset cleared. That is a fact about the screen, not a fault in the
  # frame: report, the expense list and debts pin an action button to the bottom
  # of the window, so no scroll position has a gap above it. Since 26 December
  # the composer's rule is that a frame must never end inside the device image
  # and, when no gap exists, it ends at the device's own bottom edge. So the page
  # goes back to the top and is shot as it stands.
  echo "no gap for $name at any offset ($*); shooting it where it stands and letting the composer end the frame at the device's own bottom edge"
  # Back to the TRUE top, not merely by the last offset: the offset loop leaves
  # the page wherever the last candidate put it, and on ten/en budget that was
  # enough for the app bar to cut the page's first line - a different refusal
  # from the bottom edge this function is about. Four swipes down is the same
  # shape as scroll_end, in the other direction.
  local w
  w=$(adb shell wm size | sed -n 's/.*size: *\([0-9]*\)x.*/\1/p' | head -1)
  [ -n "$w" ] || w=1080
  local i=0
  while [ $i -lt 4 ]; do
    adb shell input swipe $((w / 4)) 700 $((w / 4)) 1500 250 >/dev/null 2>&1 || true
    adb shell input swipe $((w * 3 / 4)) 700 $((w * 3 / 4)) 1500 250 >/dev/null 2>&1 || true
    sleep 1
    i=$((i + 1))
  done
  sleep 1
  return 0
}


# A frame whose point is a labelled figure is taken at the page top.
#
# "Left this period" and "Safe to spend today" are labels, and the number under
# each one means nothing without it. On 26 December the offset loop accepted 392
# rows on seven/en budget because the bottom thinned out there, and 392 rows had
# already carried "Left this period" off the top: the frame showed 3,036.00 with
# nothing naming it. A scroll can be right about rows and blind about meaning,
# so on the screens whose whole point is a labelled figure the page is not
# scrolled at all, whatever its bottom edge does. The composer ends that frame
# at the device's own bottom edge instead (bottom_verdict), and the Arabic
# seven-inch budget frame already ships this way - it opens at the page top with
# the label in place - so the unscrolled frame is the same screen, not a guess.
takes_labelled_figure() {  # name
  case "$1" in
    today|budget|*_today|*_budget) return 0 ;;
  esac
  return 1
}

# The nudge, and then the end of the list.
#
# Every offset lands mid-row on a page whose list runs past the frame, so on
# 26 December three screens refused every candidate including their own measured
# pitch: ten/en budget, seven/ar bills, seven/en invoices. Scrolling to the top
# of the list and hunting for a gap is the wrong end to search from - a list that
# ENDS has background under its last row, and that is a bottom edge the composer
# can trim to without cutting anything. So: try the offsets from where the page
# stands, and if none clears, go to the end of the list and try again there.
nudge_or_end() {  # name dumpbase
  local name="$1" base="$2" pitch
  if takes_labelled_figure "$name"; then
    echo "$name: a labelled figure is what this frame is for, so it is shot at the page top and never scrolled"
    nudge_clean "$name" 0
    return 0
  fi
  ui_dump_retry "/tmp/ui-pitch-$base.xml" || true
  pitch=$(python3 tool/row_pitch.py --dump "/tmp/ui-pitch-$base.xml" || true)
  # The page's own pitch first, then the fixed list the lane used before it could
  # measure one: budget has cleared at 140 rows on that list, and dropping it
  # would trade one refusal for another.
  if [ -n "${pitch:-}" ] && [ "${pitch:-0}" -gt 0 ]; then
    if nudge_clean "$name" 0 "$pitch" "$(( pitch * 2 ))" "$(( pitch * 3 ))" \
         140 20 40 120 100 60 180; then
      return 0
    fi
  else
    # No pitch: say it, then probe the fixed list rather than a list of zeros.
    echo "$name: the row pitch could not be measured from the dump, so the probes are the fixed list and the log says so"
    if nudge_clean "$name" 0 140 20 40 120 100 60 180; then
      return 0
    fi
  fi
  echo "$name: no offset cleared from where the page stands; scrolling to the end of the list"
  scroll_end
  ui_dump_retry "/tmp/ui-pitch-$base.xml" || true
  pitch=$(python3 tool/row_pitch.py --dump "/tmp/ui-pitch-$base.xml" || true)
  nudge_clean "$name" 0 "${pitch:-0}" "$(( ${pitch:-0} * 2 ))" "$(( ${pitch:-0} * 3 ))"
}

shot() {
  local name="$1" try=0
  while [ $try -lt 2 ]; do
    # A scroll fling can still be running when screencap fires, and adb can drop
    # for a moment between commands. Both show up as a 0-byte file, so each
    # attempt waits for the device and lets the screen settle first.
    sleep 2
    adb wait-for-device >/dev/null 2>&1 || true
    # The invariant, here where the frame is made rather than in whichever check
    # reads it: the dump is taken immediately BEFORE the screencap that produces
    # the frame, so a check can never judge a different moment than the picture.
    # Three separate defects on 25 December came from a dump taken at another
    # moment - the scrolled Today page, the bar check that passed it, and the
    # offset loop that re-shot without re-dumping.
    ui_dump_retry "/tmp/ui-shot-$name.xml" || true
    adb exec-out screencap -p > "$OUT/$name.png" 2>/dev/null || true
    if [ -s "$OUT/$name.png" ]; then
      echo "captured $name at $(adb shell wm size | sed 's/.*: //')"
      # A modal over the page is not the page. On 2026-12-24 the amount sheet was
      # left open over the goals frame: the composer measured that picture
      # correctly, the trim was right, and the frame was of a scrim. Nothing in
      # the log said so. Every capture is checked for a scrim before it is
      # accepted, except the sheet's own screen.
      if [ -s "/tmp/ui-shot-$name.xml" ] && grep -q 'content-desc="Scrim"' "/tmp/ui-shot-$name.xml"; then
        case "$name" in
          *addexpense)
            # The exception proves itself. A silent pass is how a check ends up
            # covering one screen more than it should after a rename: the log now
            # names the screen that was granted it, so a drift shows up here
            # instead of as a frame that got through.
            echo "scrim present, exception granted for $name: the expense sheet is the"\
                 "one screen whose top route is a modal" ;;
          *)
            echo "MODAL OVER $name: a scrim is on the page, so this frame is of the sheet"
            echo "  and not of $name. Not in the set; close the sheet before the shot."
            REFUSED="${REFUSED:-} $name"
            rm -f "$OUT/$name.png"
            return 1 ;;
        esac
      fi
      # The route assertion: the marker this screen was recognised by must still be
      # on the page at the moment of the shot. A nudge, a swipe that landed on a
      # button, a tap that went one route too far - all of them move the page after
      # the check and before the capture, and the frame is then of somewhere else.
      if [ -n "${MARK_OK:-}" ] && [ -s "/tmp/ui-shot-$name.xml" ] &&
         ! grep -q "$MARK_OK" "/tmp/ui-shot-$name.xml"; then
        echo "WRONG ROUTE at shot time for $name: '$MARK_OK' is no longer on the page,"
        echo "  so the frame is of whatever the walk moved to. Not in the set."
        REFUSED="${REFUSED:-} $name"
        rm -f "$OUT/$name.png"
        return 1
      fi
      # The picture decides, not dumpsys. On 2026-12-23 policy_control read back
      # immersive.full=*, the app was force-stopped and relaunched, the log said
      # "confirmed on the device" - and the taskbar and the navigation buttons
      # were drawn in all 32 captures. The sidecar then recorded 0 rows, the
      # composer cropped nothing, and every frame carried a launcher. So a frame
      # with system controls in it fails here, before any sidecar is written:
      # a wrong sidecar is a wrong compose, and a cropped frame loses real app
      # content at 10 inches, which is worse than a missing frame.
      # The window test already proved the app fills the display; on a fullscreen
      # capture a dark band at the bottom is the app's own content, and bar_probe's
      # heuristic reads it as a system bar. It runs only when the window is short.
      # The window test runs first: it is the fact the rest of this depends on.
      adb shell dumpsys window windows 2>/dev/null | tr -d '\r' > /tmp/win_$name.txt || true
      window_check "$name" || return 1
      if [ ! -s "$OUT/$name.nobars" ] && ! python3 tool/bar_probe.py "$OUT/$name.png"; then
        echo "SYSTEM BAR IN $name: the capture carries the taskbar or the"
        echo "navigation buttons, so the app is not immersive and this frame is"
        echo "not a frame. No sidecar written, run stopped. Do not crop it: fix"
        echo "immersive (STORE_IMMERSIVE in lib/main.dart) and shoot again."
        exit 1
      fi
      record_insets "$name"
      bar_slice "$name"; local brc=$?
      if [ "$brc" -eq 1 ]; then
        rm -f "$OUT/$name.png" "$OUT/$name.insets"
        REFUSED="${REFUSED:-} $name"
        echo "REFUSED $name: the app bar cut a line of text. The frame is not in the"
        echo "set and is named as missing; fix the scroll before this screen, not the frame."
        return 1
      fi
      nav_slice "$name"; local nrc=$?
      # The bottom edge is the composer's to refuse. What the walk needs is the
      # smallest offset whose bottom the composer's trim can finish within its
      # ceiling - not the first offset that is pixel-clean. The old objective
      # minimised "nothing is cut at the bottom" and bought it on the Today page
      # with 270 rows of scroll, which put "Safe to spend today" under the app
      # bar: a clean bottom and a lost headline, which no edge witness can see.
      cp "/tmp/ui-$name.xml" "/tmp/ui-$name-offset0.xml" 2>/dev/null || true
      local offset_used=0 verdict why nudge h
      # The edge decides, and it is asked on every frame - the gate that ran this
      # check only on frames with rows to trim is how a frame nobody measured
      # counted as measured. Three outcomes, because a check whose failure is
      # indistinguishable from its pass is not a check: keep, refuse on a
      # decision, refuse as an error.
      why=$(python3 tool/edge_thin.py "$OUT/$name.png" 2>&1); verdict=$?
      if [ "$verdict" -eq 1 ]; then
        # One scroll to look for a gap, never a loop: a page that cannot show a
        # gap is refused, not scrolled until something passes.
        h=$(adb shell wm size | sed -n 's/.*size: *[0-9]*x\([0-9]*\).*/\1/p' | head -1)
        [ -n "$h" ] || h=1600
        # Measured, not guessed: the fixed nudge moved the invoices cut from
        # seven rows deep to twelve and the frame was refused for a scroll that
        # made it worse. The dump knows where the last card ends, so the edge can
        # be put in the gap under it.
        nudge=$(python3 tool/nudge_rows.py --dump "/tmp/ui-shot-$name.xml" --height "$h" 2>/dev/null)
        if [ -z "$nudge" ]; then
          nudge=$((h / 40))
          echo "  no card in the dump to measure against; falling back to $nudge rows"
        fi
        cap=$((h / 6))
        if [ "$nudge" -gt "$cap" ]; then
          echo "  the measured nudge ($nudge rows) would jump too much of the page; capped at $cap"
          nudge=$cap
        fi
        echo "edge $name: $why"
        echo "  scrolling $nudge rows once, measured from the last card's bottom, to look for a gap"
        if scroll_rows "$nudge"; then
          ui_dump_retry "/tmp/ui-shot-$name.xml" || true
          adb exec-out screencap -p > "$OUT/$name.png" 2>/dev/null || true
          ui_dump_retry "/tmp/ui-$name.xml" || true
          cp "/tmp/ui-$name.xml" "$OUT/$name.ui.xml" 2>/dev/null || true
          offset_used=$nudge
          # The nudge must not buy a clean bottom with a lost top: if the first
          # text node of the page has gone, the scroll goes back and the frame is
          # judged where it was shot.
          if ! python3 tool/nav_slice_check.py --dump "/tmp/ui-$name.xml" \
                --same-top "/tmp/ui-$name-offset0.xml" --name "$name" >/dev/null 2>&1; then
            echo "  the nudge took content off the top of $name; scrolling back"
            scroll_rows "-$nudge" || true
            sleep 2
            ui_dump_retry "/tmp/ui-shot-$name.xml" || true
            adb exec-out screencap -p > "$OUT/$name.png" 2>/dev/null || true
            ui_dump_retry "/tmp/ui-$name.xml" || true
            cp "/tmp/ui-$name.xml" "$OUT/$name.ui.xml" 2>/dev/null || true
            offset_used=0
          fi
          why=$(python3 tool/edge_thin.py "$OUT/$name.png" 2>&1); verdict=$?
        fi
      fi
      case "$verdict" in
        0) echo "edge $name: $why" ;;
        1) # Kept, not refused. The composer decides what a good bottom edge is,
           # and since 26 December its rule is that a frame must never end inside
           # the device image: when no gap exists above the device's bottom, the
           # frame ends at the device's own bottom edge, which is where the
           # picture ends. Screens with a pinned action button - report's Export
           # CSV, the expense list's Add an expense, debts' Add a debt - have no
           # gap at any scroll position, so refusing them here is refusing a
           # screen for being what it is. The cut is reported and the composer
           # rules on it.
           echo "edge $name: $why"
           echo "  kept: the composer ends this frame at the device's own bottom edge"
           echo "  when it finds no gap above it. Reported here so the trim is not silent."
           OFFSET_CUT="${OFFSET_CUT:-} $name" ;;
        *) echo "ERROR $name: the bottom edge could not be judged (exit $verdict): $why"
           echo "  A check that cannot run is not a pass: refused as an error, not"
           echo "  as a decision, and named here so it cannot be read as either."
           ERRORS="${ERRORS:-} $name"
           REFUSED="${REFUSED:-} $name"
           rm -f "$OUT/$name.png" "$OUT/$name.insets"
           return 1 ;;
      esac
      OFFSET_USED="$offset_used"
      # The offset loop re-shoots the frame, so the check has to judge the frame it
      # re-shot. On 2026-12-25 the seven-inch Today frame was scrolled 240 rows by
      # this loop and kept, and the bar check had passed it earlier on the dump
      # taken before the scroll - the same defect as the one that let the scrolled
      # frame through in the first place, one level deeper. Whatever the frame
      # ships as, the check runs on the dump taken with it.
      if [ "$offset_used" -gt 0 ] && [ -s "/tmp/ui-$name.xml" ]; then
        if ! python3 tool/bar_slice_check.py --dump "/tmp/ui-$name.xml" \
              --frame "$OUT/$name.png" --name "$name"; then
          echo "REFUSED $name: after scrolling ${offset_used} rows the app bar covers"
          echo "  content, so the frame is not in the set. A page that cannot be shown"
          echo "  whole at its own top is the wrong page to photograph, not the wrong frame."
          REFUSED="${REFUSED:-} $name"
          rm -f "$OUT/$name.png" "$OUT/$name.insets"
          return 1
        fi
      fi
      if [ "$brc" -eq 2 ]; then
        UNVERIFIED="${UNVERIFIED:-} $name"
        echo "UNVERIFIED $name: the app bar's bottom edge could not be measured, so"
        echo "nobody has checked this frame for a cut line. It is in the set and named here."
      fi
      # Last, so the line carries the offset the frame was finally shot at.
      record_meta "$name"
      return 0
    fi
    try=$((try + 1))
    echo "empty capture for $name (try $try); retrying"
    sleep 3
  done
  echo "FAILED to capture $name"
  return 1
}

# The bottom inset band in pixels: the navigation bar is 48dp, and uiautomator's
# window stops at its top edge while the app paints underneath in immersive mode.
inset_rows() {
  local dpi
  dpi=$(adb shell wm density | sed -n 's/.*density: *\([0-9]*\).*/\1/p' | head -1)
  [ -n "$dpi" ] || dpi=320
  echo $((48 * dpi / 160))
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
    # The two fields are matched SEPARATELY, not concatenated. A bottom-nav tab
    # carries its label in content-desc with an empty text, and concatenating put
    # a leading space in front of it - so '^Calculator' missed on four runs while
    # the tab was on screen. bills, goals and invoices worked because their
    # labels are in text; this one is not, and only that screen showed it.
    text = node.get('text') or ''
    desc = node.get('content-desc') or ''
    m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', node.get('bounds') or '')
    if not (((text and pat.search(text)) or (desc and pat.search(desc))) and m):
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

# A node below the fold reports bounds [0,0][0,0], so its centre is (0,0) and a
# tap there lands on the corner of the screen. The 50/30/20 entry sits under the
# Today cards: on 25 December the walk tapped (0,0) three times, the page never
# changed, and the calculator frame was reported as a wrong screen. Scroll until
# the label has a real position, then let the tap find it.
scroll_to_node() { # pattern [tries]
  local pat="$1" tries="${2:-4}" i=0 pos
  while [ "$i" -lt "$tries" ]; do
    pos=$(find_node "$pat")
    if [ -n "$pos" ] && [ "$pos" != "0 0" ]; then
      echo "$pos"
      return 0
    fi
    echo "no position for '$pat' yet (off the fold); scrolling" >&2
    scroll_rows 200 || return 1
    i=$((i + 1))
  done
  return 1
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
    # The two fields are matched SEPARATELY, not concatenated. A bottom-nav tab
    # carries its label in content-desc with an empty text, and concatenating put
    # a leading space in front of it - so '^Calculator' missed on four runs while
    # the tab was on screen. bills, goals and invoices worked because their
    # labels are in text; this one is not, and only that screen showed it.
    text = node.get('text') or ''
    desc = node.get('content-desc') or ''
    m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', node.get('bounds') or '')
    if not (((text and pat.search(text)) or (desc and pat.search(desc))) and m):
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
    # The two fields are matched SEPARATELY, not concatenated. A bottom-nav tab
    # carries its label in content-desc with an empty text, and concatenating put
    # a leading space in front of it - so '^Calculator' missed on four runs while
    # the tab was on screen. bills, goals and invoices worked because their
    # labels are in text; this one is not, and only that screen showed it.
    text = node.get('text') or ''
    desc = node.get('content-desc') or ''
    m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', node.get('bounds') or '')
    if not (((text and pat.search(text)) or (desc and pat.search(desc))) and m):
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
  local pat="$1" tries=0 coords="" blind=0 inset_tried=0
  while [ "$tries" -lt 4 ] && [ -z "$coords" ]; do
    coords=$(find_node "$pat")
    # A rect of [0,0][0,0] is not a position. The label is in the tree but the
    # node is not laid out, so its centre is (0,0) and the tap goes to the corner
    # of the screen - then the screen takes the blame. Three runs on 25 December
    # reported "the screen did not open" for the 50/30/20 tile, which had exactly
    # this rect. A tile below the fold is the same symptom, so scroll and look
    # again; if it still has no rect, say what is wrong instead of tapping.
    if [ "$coords" = "0 0" ]; then
      blind=1
      coords=""
      # A control inside the bottom inset band has no rect. The band is the
      # navigation bar's 48dp, which the app paints under in immersive mode and
      # uiautomator's window excludes - measured at 96 rows on both sets, on all
      # 29 frames of the 25 December runs, with the top and both sides at zero.
      # So an empty rect here usually means "under the inset", not "unreachable":
      # scroll it up by the band once and read again, and only then refuse.
      if [ "${inset_tried:-0}" = 0 ]; then
        inset_tried=1
        inset_px=$(inset_rows)
        echo "  '$pat' has no rect; it may be under the bottom inset - scrolling $inset_px rows and reading again"
        adb shell input swipe 540 1500 540 $((1500 - inset_px)) 600 >/dev/null 2>&1 || true
      else
        adb shell input swipe 540 1400 540 700 300 >/dev/null 2>&1 || true
      fi
      sleep 2
    elif [ -z "$coords" ]; then
      # A tile can sit below the fold on the shorter of the two tablets.
      adb shell input swipe 540 1400 540 700 300 >/dev/null 2>&1 || true
      sleep 2
      coords=$(find_node "$pat")
    fi
    [ -n "$coords" ] || sleep 2
    tries=$((tries + 1))
  done
  if [ -z "$coords" ] && [ "$blind" = 1 ]; then
    echo "NODE HAS NO POSITION for '$pat': it is on the page with an empty rect,"
    echo "  so a tap would land at the corner of the screen and the screen would be"
    echo "  blamed for a tap that never happened. Not tapping. This is the walk"
    echo "  being wrong, not the app, and it is not a miss either."
    return 3
  fi
  if [ -z "$coords" ]; then
    echo "MISS $pat"
    # What the screen actually offered. A miss with no list costs a 40-minute
    # run to explain - '^Calculator' missed on five runs while the tile on the
    # page read '50/30/20 calculator', and nothing in the log said so.
    adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
    adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1 || true
    python3 - <<'PYMISS' || true
import xml.etree.ElementTree as ET
try:
    root = ET.parse('/tmp/ui.xml').getroot()
except Exception:
    raise SystemExit
seen = []
for n in root.iter('node'):
    for k in ('text', 'content-desc'):
        v = (n.get(k) or '').strip()
        if v and v not in seen:
            seen.append(v)
print('  on screen: ' + ' | '.join(seen[:40]))
PYMISS
    return 1
  fi
  # A tap that is sent reports that it was sent, so a walk can send ninety of
  # them and land none and still look green: another lane did exactly that with
  # taps at a fraction of the screen. Every tap says where it went, and every
  # walk can be counted afterwards - taps sent against taps that had a node.
  echo "tap '$pat' at $coords"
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
  return 1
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
entries = (get('entries') or [])[:8]
put('entries', entries)

bills = get('bills') or []
have = {b.get('id') for b in bills}
extra = [
    ('water', 'Water', 'الماء', 'home', 14200, 3),
    ('mobile', 'Mobile data', 'بيانات الجوال', 'home', 8900, 6),
    ('schoolbus', 'School bus', 'باص المدرسة', 'school', 32000, 9),
    ('gym2', 'Sports club', 'النادي الرياضي', 'health', 18500, 12),
    ('streaming', 'Streaming', 'الاشتراكات', 'home', 5500, 18),
]
for bid, en, ar, cat, cents, day in extra:
    if bid in have:
        continue
    bills.append({'id': bid, 'en': en, 'ar': ar, 'cat': cat, 'cents': cents, 'day': day})
put('bills', bills)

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
s = re.sub(r'(name="flutter\.is_premium"[^>]*value=")false(")', r'\1true\2', s)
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
      if [ "$water" -ge 1 ] && [ "$carloan" -ge 1 ]; then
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
  adb shell settings put global policy_control immersive.full=* >/dev/null 2>&1 || true
  adb shell settings put secure immersive_mode_confirmations confirmed >/dev/null 2>&1 || true
  sleep 1
  # Both writes end in `|| true`, and every capture in the last run still carried
  # a 99-127 row status bar: the step was called, did nothing, and said nothing.
  # Read the policy back. Immersive is the only way to have no bars to measure,
  # and a bar that is hidden cannot be mis-measured - but only if it is hidden.
  local pol
  pol=$(adb shell settings get global policy_control 2>/dev/null | tr -d '\r')
  if [ "$pol" != "immersive.full=*" ]; then
    echo "IMMERSIVE NOT SET: policy_control reads '$pol' after writing 'immersive.full=*'."
    echo "  The system bars will be in every capture and the composer will have to"
    echo "  guess their height, which is how ten frames lost content. Stopping."
    exit 1
  fi
  IMMERSIVE=1
  echo "immersive.full=* confirmed on the device"
}

# A list that the device edge cuts mid-row reads as a broken frame even when the
# frame is whole: scroll to the end of the list first, so the last row is the
# last row of the screen.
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

# The page's own pixels, so a scroll can be proved to have moved it. This
# emulator gives no scroll offset and the app exposes none; the capture is the
# only witness, and a page that ignores a swipe returns the same bytes.
#
# An empty capture is not a signature: screencap returns 0 bytes on this
# emulator often enough that the lane already retries it, and the md5 of
# nothing is a stable value that would read as "the page did not move". EMPTY
# says so instead, and the caller treats it as an answer it does not have.
EMPTY_SIG=d41d8cd98f00b204e9800998ecf8427e
screen_sig() {
  local try=0 sig
  while [ "$try" -lt 2 ]; do
    sig=$(adb exec-out screencap -p 2>/dev/null | md5sum | cut -d' ' -f1)
    if [ "$sig" != "$EMPTY_SIG" ]; then
      echo "$sig"
      return 0
    fi
    try=$((try + 1))
    sleep 2
  done
  echo EMPTY
}

# Move the page once, by a chosen number of rows, and say whether it moved.
#
# A nudge, not scroll_end: the two frames that came back sliced (the budget
# list under the app's own bottom bar, the goals page under the band the
# composer takes off the bottom of every capture) need the edge to land in a
# gap between cards, not at the end of the list. scroll_end moves the page as
# far as it will go, which puts the last card's padding at the edge and the
# card's own content inside the band.
#
# The swipe is slow on purpose. scroll_end's 250ms swipe is a fling, and a
# fling still running when screencap fires is the empty-capture bug this lane
# already documents; it also overshoots, which is the opposite of a nudge.
scroll_rows() { # rows
  local rows="${1:-140}" w x sig_before sig_after unknown=0
  # A zero-length swipe is not a scroll. `input swipe x y x y` with the same start
  # and end is a tap, and a tap at the middle of the screen lands on a card's Add
  # money button: that is how the English goals frame of 25 December came back as
  # a picture of the amount sheet, and how the run after it died looking for a
  # page the tap had replaced. NUDGE_GOALS_EN is 0, so the step is skipped rather
  # than turned into a tap.
  if [ "$rows" -le 0 ]; then
    echo "scroll_rows $rows: no nudge asked for, not swiping (a zero-length swipe is a tap)"
    return 0
  fi
  # A swipe shorter than a finger's slop is a tap, and a tap on a list row opens
  # an edit sheet. Run 51956020285 asked for six rows on invoices; Android read it
  # as a tap, the Change this expense sheet came up with its keyboard, and the
  # shot was taken of that. The scroll-back was then refused for the same reason
  # and the page stayed where the tap had left it. So the minimum is explicit and
  # a nudge under it fails loudly instead of being taken.
  if [ "$rows" -lt "${MIN_SWIPE_ROWS:-40}" ]; then
    echo "scroll_rows $rows: REFUSED - a swipe under ${MIN_SWIPE_ROWS:-40} rows is a tap, and a tap on a row opens a sheet; asking for a real scroll instead"
    return 1
  fi
  w=$(adb shell wm size | sed -n 's/.*size: *\([0-9]*\)x.*/\1/p' | head -1)
  [ -n "$w" ] || w=1080
  sig_before=$(screen_sig)
  for x in $((w / 2)) $((w / 4)) $((w * 3 / 4)); do
    adb shell input swipe "$x" 1300 "$x" $((1300 - rows)) 800 >/dev/null 2>&1 || true
    sleep 1
    sig_after=$(screen_sig)
    if [ "$sig_before" = "EMPTY" ] || [ "$sig_after" = "EMPTY" ]; then
      unknown=1
      sig_before="$sig_after"
      continue
    fi
    if [ "$sig_after" != "$sig_before" ]; then
      echo "scroll_rows $rows: moved on a swipe at x=$x"
      return 0
    fi
  done
  if [ "$unknown" = "1" ]; then
    echo "scroll_rows $rows: could not tell whether the page moved (empty capture); shot anyway, check the frame"
    return 0
  fi
  echo "scroll_rows $rows: NOTHING MOVED - the page is at its end, or no swipe reached the scrollable"
  return 1
}

# The goals page, which is the one screen that has to be nudged differently per
# language: the Arabic page's fourth card sits lower, so the gap between cards
# needs about 80 more rows of scroll to reach the edge.
nudge_goals() { # locale
  if [ "${1:-en}" = "ar" ]; then
    scroll_rows "$NUDGE_GOALS_AR" || true
  else
    scroll_rows "$NUDGE_GOALS_EN" || true
  fi
  # A slow swipe that starts on the Add money button is a tap, and the sheet it
  # opens covers the page: the English goals frame of 24 December was a picture of
  # that sheet. Check after the nudge and back out rather than shoot it.
  adb shell uiautomator dump /sdcard/ui_nudge.xml >/dev/null 2>&1 || true
  adb pull /sdcard/ui_nudge.xml /tmp/ui_nudge.xml >/dev/null 2>&1 || true
  if [ -s /tmp/ui_nudge.xml ] && grep -q 'content-desc="Scrim"' /tmp/ui_nudge.xml; then
    echo "nudge_goals: the swipe opened a sheet; closing it and shooting the page"
    back
  fi
  return 0
}

# A launch that never took focus killed two of four runs on 2026-12-24, each at
# screen one and each costing half an hour of a saturated runner. The failure is
# the launcher, not the frame: nothing in the offset loop has been entered when
# it happens, so a retry here cannot hide a frame problem. Three attempts, and if
# the third fails the run dies with the evidence that tells a broken launch from a
# slow fleet - the focus line, the window list and the package's own logcat -
# instead of the bare "focus never reached" that said nothing either way.
# A form reading 0.00 looks like nobody used the app: the screen works, but the
# picture says empty. Type an amount that reads like a real expense before the
# shot. The field has no text to find it by, so its own node is used - an
# EditText, whichever the language.
add_amount() { # amount
  adb shell uiautomator dump /sdcard/ui_add.xml >/dev/null 2>&1 || true
  adb pull /sdcard/ui_add.xml /tmp/ui_add.xml >/dev/null 2>&1 || true
  local xy
  xy=$(python3 - <<'PYAMT'
import re
import xml.etree.ElementTree as ET
try:
    root = ET.parse('/tmp/ui_add.xml').getroot()
except Exception:
    raise SystemExit
vb = re.compile(r'\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]')
for el in root.iter('node'):
    if 'EditText' not in (el.get('class') or ''):
        continue
    m = vb.search(el.get('bounds', '') or '')
    if not m:
        continue
    x1, y1, x2, y2 = map(int, m.groups())
    print((x1 + x2) // 2, (y1 + y2) // 2)
    break
PYAMT
)
  if [ -z "$xy" ]; then
    echo "ADD AMOUNT: no amount field in the dump; shooting the sheet as it is"
    return 0
  fi
  # shellcheck disable=SC2086
  adb shell input tap $xy
  sleep 1
  adb shell input text "$1"
  sleep 1
}

launch() {
  # The route marker belongs to the screen that set it. Without this reset the
  # budget frame was refused on 25 December with "WRONG ROUTE ... 'Safe to spend'
  # is no longer on the page" - that marker was today's, and budget proves itself
  # by the Today page being gone rather than by a marker of its own.
  MARK_OK=""
  local attempt=1 focus
  while [ "$attempt" -le 3 ]; do
    adb shell am force-stop "$PKG" >/dev/null 2>&1 || true
    if [ "$attempt" -eq 1 ]; then
      start_out=$(adb shell am start -S -W -n "$PKG/.MainActivity" 2>&1 | tr -d '\r' | grep -E 'Status|Error|Activity' | head -2 | tr '\n' ' ')
    else
      # A different mechanism, not the same one again: am start reports Status:
      # ok and the process never appears, so the retry asks the launcher path to
      # start it instead of asking the activity manager twice more.
      start_out=$(adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 2>&1 | tr -d '\r' | tail -2 | tr '\n' ' ')
    fi
    sleep 8
    if wait_for_app; then
      if [ "$attempt" -gt 1 ]; then echo "launch: focused on attempt $attempt"; fi
      sleep 3
      return 0
    fi
    focus=$(adb shell dumpsys window 2>/dev/null | grep -m1 -E 'mCurrentFocus|mFocusedApp' | tr -d '\r')
    echo "launch: attempt $attempt of 3 did not focus $PKG (${focus:-no focus line in the dump})"
    echo "  am start said: ${start_out:-nothing}"
    attempt=$((attempt + 1))
    sleep 4
  done
  echo "LAUNCH FAILED: three attempts and the app never took focus."
  echo "  last focus line: $(adb shell dumpsys window 2>/dev/null | grep -m1 -E 'mCurrentFocus|mFocusedApp' | tr -d '\r')"
  echo "  am start said: ${start_out:-nothing}"
  echo "  windows naming the package:"
  adb shell dumpsys window windows 2>/dev/null | grep -E "Window #|$PKG" | head -20 | sed 's/^/    /' || true
  echo "  pid of $PKG: $(adb shell pidof "$PKG" 2>/dev/null | tr -d '\r' | sed 's/^$/none - the process never started/')"
  echo "  the device's last 25 logcat lines, unfiltered (a filter that matches"
  echo "  nothing prints nothing, which is how three attempts said nothing):"
  adb logcat -d -t 25 2>/dev/null | tr -d '\r' | tail -25 | sed 's/^/    /' || true
  exit 1
}

adb shell settings put global window_animation_scale 0 >/dev/null 2>&1 || true
adb shell settings put global transition_animation_scale 0 >/dev/null 2>&1 || true
adb shell settings put global animator_duration_scale 0 >/dev/null 2>&1 || true

# A tap that misses leaves the walk on the wrong screen and the frame that ships
# is of the wrong screen. The Arabic pass lost paydays and debts this way after
# the bills list: the page behind it was not the Today the label lives on. One
# relaunch and a second try, and the failure is reported rather than captured.
tap_retry() {
  local rc
  tap "$1"
  rc=$?
  [ "$rc" -eq 0 ] && return 0
  # A node with no position is not a miss: relaunching the app cannot give it a
  # rect, and pretending to retry buries the one line that explains the run.
  [ "$rc" -eq 3 ] && return 3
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
  local marker="$1" name="$2" soft="${3:-hard}" try=0
  # The title is drawn after the page is up, and a dump taken in the gap has no
  # title in it. One dump and a skip dropped the bills frame from every set on
  # one run while the guard and the app's own string were both correct, and a
  # set that is silently one frame short reads as complete. Wait for the marker,
  # then fail the run rather than shipping the hole.
  while [ "$try" -lt 8 ]; do
    if ui_has "$marker"; then
      # The marker this screen was recognised by, kept for the capture's own
      # provenance line: the composer compares it with the slot it is filling.
      MARK_OK="$marker"
      return 0
    fi
    try=$((try + 1))
    sleep 2
  done
  if [ "$soft" = "soft" ]; then
    # A fallback marker: the caller has a second line to try, so this one says
    # it did not match and returns, and the chain decides. Without this the
    # first marker of a two-marker screen ended the run before the second was
    # read - the bills frame has a body line precisely because the Arabic app
    # bar truncates its title.
    echo "no '$marker' for $name after $((try * 2))s; trying the next marker"
    return 1
  fi
  echo "WRONG SCREEN for $name (no '$marker') after $((try * 2))s; failing the run"
  echo "  the frame is not skipped: a set missing a frame is not a set"
  exit 1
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
    # Today is a list page like the others and was shot with no nudge, so where
    # its bottom landed was luck. On 26 December that luck put a new card's top
    # edge 30 rows above the frame's bottom on both ten-inch sets: a sliver,
    # which the ink test cannot see because the card surface and the page
    # background are six levels apart. It takes its own dump, measures its own
    # pitch and nudges like budget, bills and invoices.
    today)    launch && expect_screen "$M_TODAY" today &&
              { ui_dump_retry /tmp/ui-pitch-today.xml || true;
                pitch=$(python3 tool/row_pitch.py --dump /tmp/ui-pitch-today.xml || true);
                nudge_clean today 0 "${pitch:-0}" "$(( ${pitch:-0} * 2 ))" "$(( ${pitch:-0} * 3 ))"; } &&
              shot "${size}_${loc}_01_today" ;;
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
              # A screen that proves itself only by another screen being gone has
              # no identity of its own, and the route assertion then checks a stale
              # marker: that is exactly how the budget frame was refused in both
              # languages on 25 December. "Left this period" is on this page and
              # nowhere else, so budget sets a marker like every other screen.
              expect_screen "$M_BUDGET" budget || return 1
              # The list runs under the app's own bottom navigation bar, and at
              # the top of the list the bar's top edge crossed the
              # "Subscriptions" title: the glyph tops above the edge and the
              # rest behind the bar. One nudge, so the edge lands in the gap
              # between two cards. The frame's content is the month header and
              # "Left this period", which is why this is not scroll_end.
              # Offset 0 first, like every other screen: if the page needs no
              # scroll at all, the cheapest answer is the one that also cannot
              # move a line under the app bar. The Arabic page then gets two
              # finer candidates, because its title sits lower and every coarse
              # offset tried on 24 December (140 120 100 60 180) put a line under
              # the bar while the English page cleared at 140.
              # The candidates start from the page's own pitch, measured from the
              # dump: multiples of it are the offsets that put the bottom edge in a
              # gap between two rows. The fixed list below is the fallback, and it
              # is why this frame was refused six times - the budget page's pitch is
              # 196 rows and no number in that list reaches one full card.
              # The dump has to be this page's, taken now. This read
              # /tmp/ui-shot-budget.xml, a file shot() never writes (it writes
              # ui-shot-<size>_<loc>_<n>_<slug>.xml), so row_pitch was handed a
              # path that did not exist on every run: it returned nothing, the
              # four candidates became 0 0 0 0, and the fixed fallback list did
              # the work. The pitch measurement has never once run on budget.
              nudge_or_end budget budget || return 1
              shot "${size}_${loc}_02_budget" ;;
    # The screen is checked before the list is scrolled, not after: the marker
    # for debts is the page heading, which the scroll takes off the top of an
    # 800dp page, so the check ran on the one screen where the title had just
    # been scrolled away and refused every English 10-inch debts frame.
    # scroll_end did not move this page: the composed frame still shows the
    # page's own subheading and its first card, and the bottom edge landed in
    # the fourth card's progress bar. A nudge that proves it moved, instead.
    # The nudge is a slow swipe that starts where a card sits, and on the shorter
    # device that is a tap: it pushes a route rather than opening a sheet, so the
    # scrim check sees nothing and only the route assertion catches it. If the
    # marker is gone after the nudge, go back and shoot the page unscrolled.
    goals)    launch; tap_retry "$T_GOALS" && expect_screen "$M_GOALS" goals &&
              nudge_goals "$loc" &&
              { if ! ui_has "$M_GOALS"; then
                  echo "goals: the nudge left the page; going back and shooting it unscrolled"
                  back
                  expect_screen "$M_GOALS" goals || return 1
                fi; } &&
              shot "${size}_${loc}_03_goals" ;;
    report)   launch; tap_retry "$T_REPORTS" && expect_screen "$M_REPORT" report &&
              shot "${size}_${loc}_04_report" ;;
    # Shot at the page's natural top, not scrolled to the end of the list: at the
    # end the top of the frame is a row cut in half by the app bar (the chips row
    # on the seven-inch frames, 2026-12-24), while a row running off the bottom
    # edge is what a scrollable page looks like and is accepted.
    # The expense list is a list like the other two, and it was the only one shot
    # with no nudge at all: whether its bottom edge landed in a gap was luck. On
    # 26 December that luck ran out in three of the four sets - "ink cut flat at
    # the edge, 1 stroke, the last row at 1.0000 of the peak" - while the fourth
    # passed, which is a coin flip presented as a check. It now takes its own
    # dump, measures its own pitch and nudges like budget and bills.
    invoices) launch; tap_retry "$T_EXPENSES" && expect_screen "$M_EXPENSES" invoices &&
              nudge_or_end invoices invoices &&
              shot "${size}_${loc}_05_invoices" ;;
    # The 50/30/20 calculator is a learning tool with empty space under its
    # inputs at any width; the bills list is the app in use and fills the screen.
    # The bills page is proved by its title or, failing that, by the intro line
    # under it: the Arabic app bar truncates "الفواتير الشهرية" at 720dp, so the
    # title check refused every Arabic 7-inch bills frame on every run.
    bills)    launch; tap_retry "$T_BILLS" &&
              { expect_screen "$T_BILLS_MARK" 06_bills soft ||
                expect_screen "$M_BILLS_BODY" 06_bills; } &&
              # The bills list is shot as it stands today and refused at the bottom
              # edge on seven/ar (6 strokes). Its pitch comes from the dump like the
              # budget page's, so the candidates are its own card multiples rather
              # than a number chosen here.
              # Same wrong path as budget, same consequence: /tmp/ui-shot-bills.xml
              # is never written, so bills tried 0 0 0 0 and nothing else. The dump
              # is taken here, from the page as it stands.
              # Shot where it stands: the nudge that found a gap at 144 rows
              # scrolled the intro line off the top, and that line is the only
              # marker the Arabic page has (its title truncates at 720dp), so the
              # route check refused the frame at shot time. The composer ends the
              # bottom at the device's own edge when there is no gap, which is
              # what this page has.
              # The search runs now, with the marker re-checked after it: the
              # nudge that once scrolled the intro off the top is a reason to
              # check the route after the scroll, not a reason never to scroll.
              # Main, 26 December: a cap or a decision not to try is not the same
              # as a page that cannot be shot.
              nudge_or_end bills bills &&
              { if ! ui_has "$M_BILLS_BODY"; then
                  # Going back is not enough: back lands on the tab that opened
                  # the page, not on the page, and on 26 December the run then
                  # failed the whole job looking for a bills marker on the budget
                  # tab. The page is reopened and re-checked, then shot unscrolled.
                  echo "bills: the nudge left the page; reopening it and shooting it unscrolled"
                  back
                  tap_retry "$T_BILLS" || return 1
                  { expect_screen "$T_BILLS_MARK" 06_bills soft ||
                    expect_screen "$M_BILLS_BODY" 06_bills; } || return 1
                fi; } &&
              shot "${size}_${loc}_06_bills" ;;
    # scroll_end swipes the page to its end, and at the end the top row sits under the
    # app bar: run 51561024154 refused this frame for exactly that - "the app bar cut a
    # line of text ... fix the scroll before this screen, not the frame". One card pitch
    # instead, the same shape as the budget nudge, so the first row stays below the bar.
    paydays)  launch; tap_retry "$T_PAYDAYS" && expect_screen "$M_PAYDAYS" paydays &&
              # One fixed scroll was not a search. It probes its own pitch and
              # its own multiples now, and keeps the page it lands on only if the
              # marker survives.
              nudge_or_end paydays paydays &&
              { if ! ui_has "$M_PAYDAYS"; then
                  echo "paydays: the nudge left the page; reopening it and shooting it unscrolled"
                  back
                  tap_retry "$T_PAYDAYS" || return 1
                  expect_screen "$M_PAYDAYS" paydays || return 1
                fi; } &&
              shot "${size}_${loc}_07_paydays" ;;
    # scroll_end put the first row under the app bar and the frame was refused for
    # it on 26 December, in three of the four sets - the same failure the paydays
    # note above describes. The debts page is short (it ends after two cards), so
    # there is nothing at the end worth scrolling to: nudge_clean probes a few
    # offsets and asserts the bar's bottom edge sits in a gap BEFORE the frame is
    # taken, rather than taking it and refusing it afterwards.
    debts)    launch; tap_retry "$T_DEBTS" && expect_screen "$M_DEBTS" debts &&
              nudge_clean debts 0 "${NUDGE_DEBTS:-40}" 80 120 20 || return 1 &&
              shot "${size}_${loc}_08_debts" ;;
    # The ninth screen exists so a set can be eight frames when one screen will
    # not come back: a different real screen in the slot, captioned for what it
    # is, rather than seven frames and a paragraph of explanation.
    # The lesson list is taller than a 720dp page, so the last row was cut by
    # the bottom edge in the Arabic 7-inch frame. Scroll it to its end like the
    # other lists.
    lessons)  launch; tap_retry "$T_LESSONS" &&
              expect_screen "$T_LESSONS_MARK" lessons &&
              scroll_end && shot "${size}_${loc}_09_lessons" ;;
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
    # The expense sheet focuses its amount field, so the keyboard is up and the
    # IME brings the navigation bar back with it: both ten-inch expense frames
    # from run 51400664391 carried a 1440x126 black bar under the keypad, and the
    # guard of the time only looked for dark controls on a light bar and passed
    # them. Back closes the keyboard and leaves the sheet where it is.
    # The sheet is taller than the screen and the frame is of the sheet, so it
    # has to be scrolled to its end before the shot. Unscrolled, the composed
    # frame ends mid-sheet: the composer refuses it as a cut, correctly, because
    # no crop can reveal a button that was never captured. Scroll until the page
    # stops moving, then shoot whatever is there.
    addexpense) launch; tap_retry "$T_ADDEXP" && expect_screen "$M_ADDEXP" addexpense &&
              add_amount "${ADDEXP_AMOUNT:-38.40}" &&
              adb shell input keyevent 4 >/dev/null 2>&1; sleep 1
              # No scroll here. The composer terminates the sheet on its own
              # surface, and this step used to hunt 240 rows for a bottom it could
              # never reach and then report "no scroll left" - a failure that read
              # exactly like success.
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
    # The slot list calls this screen "calc" and the case called it "calculator",
    # so the seven-inch pass printed "unknown screen: calc" and lost the frame in
    # both languages. Both names are the same screen.
    calc|calculator) launch; scroll_to_node "$T_CALC" >/dev/null &&
              tap_retry "$T_CALC" && expect_screen "$M_CALC" calculator &&
              shot "${size}_${loc}_05_calc" ;;
    # Settings is a real screen with no gate and no price on it: it holds the
    # language, the currency and the backup row.
    settings) launch; tap_retry "$T_SETTINGS" && expect_screen "$M_SETTINGS" settings &&
              scroll_end && shot "${size}_${loc}_08_settings" ;;
    # Two steps in, the lesson page carries its three steps and fills the
    # screen; the first page is a title, one line and blank space. The continue
    # button is tapped until the page stops changing rather than a fixed count:
    # at 800dp the second tap landed before the page had settled and the frame
    # came back as the first page, which the marker then refused.
    lesson3)  launch; tap_retry "$T_LESSONS" && tap_retry "$T_LESSON1" || return 1
              local n=0
              while [ "$n" -lt 5 ]; do
                tap "$T_CONTINUE" >/dev/null 2>&1 || true
                n=$((n + 1))
                if ui_has "$M_LESSON3"; then break; fi
              done
              # The step counter is the proof, not the line that only the
              # first page carries: after the taps the page is a step, and the
              # marker that refused the frame was the one that belongs to the
              # page we had just left.
              { expect_screen "$M_LESSON3" lesson3 soft || expect_screen "$M_LESSON" lesson3; } &&
              shot "${size}_${loc}_14_lesson3" ;;
    diagbills) diag_bills ;;
    *) echo "unknown screen: $name"; return 1 ;;
  esac
}

# A chunk is a few screens that finish inside five minutes. The emulator dies at
# around six minutes on this runner, so a chunk that fits under five can be
# retried whole instead of leaving a set with a hole in it.
# What to shoot, from the same file the composer places from. Two lists drifted:
# the walk shot paydays and debts, which have no slot, and never shot addexpense
# or lesson3, which do - and a missing capture is skipped, not failed, so the
# compose would have gone green over six frames. One list, two readers.
SLOTS_FILE="${SLOTS_FILE:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/store/tablet_slots.json}"
slots_for() { # size_name
  python3 - "$SLOTS_FILE" "$1" <<'PYSLOTS'
import json, sys
path, size = sys.argv[1], sys.argv[2]
rows = json.load(open(path, encoding="utf-8"))["slots"]
out = []
for row in rows:
    alt = (row.get("overrides") or {}).get(size)
    out.append((alt or row)["slug"])
print(",".join(out))
PYSLOTS
}

walk() { # locale size_name
  local loc="$1" size="$2" name
  local screens="${SCREENS:-$(slots_for "$size")}"
  echo "screens $size/$loc: $screens (from store/tablet_slots.json)"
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


# Does the app draw the tablet layout at the width the system reports? One screen,
# three densities, and the dump's own scrollable node as the witness: in the rail
# layout the body starts to the right of a 96dp rail (x about 172 at 288dpi), in the
# phone layout it starts at x=0 and runs the full width. Run 51570645936's frames are
# 1080x1920 at 288dpi - 600.0dp by arithmetic - and their scrollable starts at x=0,
# so either the app sees a width just under 600 or the width is not the variable.
# This settles which, without touching lib/.
density_probe() { # locale
  local loc="${1:-en}" dpi focus attempt
  for dpi in 287 288 290; do
    if ! set_size 1080 1920 "$dpi"; then
      echo "PROBE dpi=$dpi: set_size refused, skipping"
      continue
    fi
    echo "PROBE dpi=$dpi: wm size -> $(adb shell wm size | tr -d '\r' | tr '\n' ' ')"
    echo "PROBE dpi=$dpi: wm density -> $(adb shell wm density | tr -d '\r' | tr '\n' ' ')"
    # The app is started twice and both attempts are recorded. Run 51575740537
    # stopped at the first density: the app never reached the foreground, the
    # screen wait failed the run, and there was no reading for 288 or 290 and no
    # record of why the launch failed. A probe that dies on its first density
    # answers nothing. And a reading taken from the launcher would be a wrong
    # answer dressed as a measurement, because the launcher workspace scrolls
    # from x=0 and looks exactly like the phone layout the probe is looking for,
    # so the dump has to prove the app drew it.
    focus=0
    for attempt in 1 2; do
      adb shell am force-stop "$PKG" >/dev/null 2>&1 || true
      echo "PROBE dpi=$dpi: am start (attempt $attempt) -> $(adb shell am start -W -n "$PKG/.MainActivity" 2>&1 | tr -d '\r' | grep -E 'Status|Error|TotalTime' | tr '\n' ' ')"
      sleep 10
      if adb shell dumpsys window 2>/dev/null | grep -q "mCurrentFocus.*$PKG"; then
        focus=1
        break
      fi
      echo "PROBE dpi=$dpi: not focused after attempt $attempt -> $(adb shell dumpsys window 2>/dev/null | grep -m1 -E 'mCurrentFocus|mFocusedApp' | tr -d '\r')"
      sleep 5
    done
    echo "PROBE dpi=$dpi: focus -> $focus"
    if [ "$focus" = "0" ]; then
      echo "PROBE dpi=$dpi: app never reached the foreground; crashes, if any:"
      adb logcat -d -t 400 2>/dev/null | grep -iE 'FATAL EXCEPTION|AndroidRuntime' | tail -12 || true
    fi
    ui_dump_retry /tmp/probe.xml || true
    python3 - "$dpi" "$PKG" <<'PYPROBE'
import re, sys
dpi, pkg = sys.argv[1], sys.argv[2]
try:
    txt = open('/tmp/probe.xml').read()
except Exception as exc:
    print('PROBE dpi=%s: no dump (%s)' % (dpi, exc)); raise SystemExit
if ('package="%s"' % pkg) not in txt:
    print('PROBE dpi=%s: no reading - the dump has no %s node, so the app did not draw the screen'
          % (dpi, pkg)); raise SystemExit
B = re.compile(r'bounds="\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]"')
best = None
for m in re.finditer(r'<node[^>]*scrollable="true"[^>]*>', txt):
    b = B.search(m.group(0))
    if b:
        x1, y1, x2, y2 = map(int, b.groups())
        if best is None or (y2 - y1) > (best[3] - best[1]):
            best = (x1, y1, x2, y2)
if not best:
    print('PROBE dpi=%s: no scrollable node in the dump' % dpi); raise SystemExit
x1, y1, x2, y2 = best
dp = round(x2 / (int(dpi) / 160.0), 1)
print('PROBE dpi=%s: scrollable [%d,%d][%d,%d] width %dpx = %.1fdp, body starts at x=%d -> %s'
      % (dpi, x1, y1, x2, y2, x2, dp, x1,
         'TABLET (rail drawn)' if x1 > 40 else 'PHONE layout (no rail)'))
PYPROBE
  done
  adb shell wm size reset >/dev/null 2>&1 || true
  adb shell wm density reset >/dev/null 2>&1 || true
}

# No override: the panel's own size and density, read back, refused unless the
# width it reports is in the band this set is for.
#
# The overrides are what broke the 7-inch set. 1080x1920 at 288dpi is 600.0dp by
# arithmetic and the app's breakpoint is >= 600, yet the frames came back in the
# phone layout with the body at x=0 - so the app was not seeing the density it
# was told (1080px at the panel's own 320dpi is 540dp). A width the app never
# saw is a claim about a layout the app never ran, which is the one error this
# lane exists to prevent. So it stops overriding and uses a device profile whose
# own width is the width it wants: Nexus 10 is 800x1280dp and takes the ten-inch
# slot, Nexus 7 is 601dp and takes the seven-inch one.
set_size_physical() { # min_dp max_dp label
  local min="$1" max="$2" label="$3" w h dpi short_px short_dp
  # Kept for verify_width, which checks the width the app actually laid out at
  # once it is running. This function can only see the panel, and on a tablet
  # the panel's short side is not the width the app gets: the Nexus 10 is 800dp
  # across its short side and 1280dp across the frame it draws in.
  BAND_MIN="$min"; BAND_MAX="$max"; BAND_LABEL="$label"
  adb shell wm size reset >/dev/null 2>&1 || true
  adb shell wm density reset >/dev/null 2>&1 || true
  # The frames are portrait, so the panel is held portrait and the width is its
  # short side. Left to itself a 1280dp panel can land landscape and put the
  # two-pane layout into the seven-inch slot.
  adb shell settings put system accelerometer_rotation 0 >/dev/null 2>&1 || true
  adb shell settings put system user_rotation 0 >/dev/null 2>&1 || true
  sleep 3
  w=$(adb shell wm size | sed -n 's/Physical size: *\([0-9]*\)x\([0-9]*\).*/\1/p' | head -1)
  h=$(adb shell wm size | sed -n 's/Physical size: *\([0-9]*\)x\([0-9]*\).*/\2/p' | head -1)
  dpi=$(adb shell wm density | sed -n 's/Physical density: *\([0-9]*\).*/\1/p' | head -1)
  echo "device ${w:-none}x${h:-none} at ${dpi:-none}dpi, no override"
  if [ -z "${w:-}" ] || [ -z "${h:-}" ] || [ -z "${dpi:-}" ] || [ "${dpi:-0}" = "0" ]; then
    echo "cannot read the device's own size and density, so no frame may claim a width"
    return 1
  fi
  short_px=$(( w < h ? w : h ))
  short_dp=$(( short_px * 160 / dpi ))
  echo "short side ${short_px}px at ${dpi}dpi = ${short_dp}dp (the ${label} set wants ${min}-${max}dp)"
  if [ "$short_dp" -lt "$min" ] || [ "$short_dp" -gt "$max" ]; then
    echo "REFUSED: this device is ${short_dp}dp wide and the ${label} set needs ${min}-${max}dp."
    echo "A frame in the ${label} folder shot at ${short_dp}dp is a claim about a layout the app never ran."
    return 1
  fi
  return 0
}

# The width the app actually laid out at, measured from its own window frame.
#
# set_size_physical can only check the panel, and it checked the short side. The
# Nexus 10 draws in landscape, so the app had 1280dp while the gate verified
# 800dp; on a Nexus 7 the same gate would pass a 601dp short side and put a
# 961dp two-pane frame in the seven-inch folder. This reads the window the app
# is drawing into, after it is running, and refuses the run when that width is
# not in the set's band.
verify_width() { # label
  local label="${1:-set}" dpi w h dp src
  dpi=$(adb shell wm density | sed -n 's/Physical density: *\([0-9]*\).*/\1/p' | head -1)
  # The width the app laid out at, read from its own hierarchy rather than from
  # the panel. The first version asked dumpsys window for the app's frame and
  # found none on API 34, so it refused a run whose app was installed and
  # running - refusing an unmeasured width is right, but the measurement was
  # available all along: uiautomator's root node carries the app's package and
  # its bounds in the current orientation.
  ui_dump_retry /tmp/verify.xml >/dev/null 2>&1 || true
  read -r w h src < <(python3 - /tmp/verify.xml "$PKG" <<'PYW'
import re, sys
try:
    txt = open(sys.argv[1], errors='replace').read()
except Exception:
    txt = ''
pkg = sys.argv[2]
m = re.search(r'<node[^>]*package="([^"]*)"[^>]*bounds="\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]"', txt)
if not m or m.group(1) != pkg:
    print('0 0 none')
else:
    x1, y1, x2, y2 = map(int, m.groups()[1:])
    print('%d %d hierarchy' % (x2 - x1, y2 - y1))
PYW
)
  if [ "${w:-0}" = "0" ]; then
    # The hierarchy did not name the app. The panel's own width is still a
    # measurement of the display the app fills, so it is used and labelled.
    read -r w h < <(adb shell wm size | sed -n 's/Physical size: *\([0-9]*\)x\([0-9]*\).*/\1 \2/p' | head -1)
    src="panel"
  fi
  if [ "${w:-0}" = "0" ] || [ "${dpi:-0}" = "0" ]; then
    echo "WIDTH NOT MEASURED: neither the hierarchy nor wm size gave a width, so the"
    echo "width the app laid out at is unknown. A frame whose width is unknown cannot"
    echo "fill a slot."
    return 1
  fi
  dp=$(( w * 160 / dpi ))
  echo "app width ${w}px at ${dpi}dpi = ${dp}dp (${src}, the ${label} set wants ${BAND_MIN:-0}-${BAND_MAX:-9999}dp)"
  if [ "$dp" -lt "${BAND_MIN:-0}" ] || [ "$dp" -gt "${BAND_MAX:-9999}" ]; then
    echo "REFUSED: the app laid out ${dp}dp wide and the ${label} set is ${BAND_MIN}-${BAND_MAX}dp."
    echo "A frame shot at ${dp}dp in the ${label} folder is a claim about a layout the app did not run."
    return 1
  fi
  return 0
}

# A function that an edit removed is not caught by bash -n and only shows up when
# a chunk refuses its first screen, which is how all sixteen jobs produced
# nothing. Check the ones the walk depends on before spending a boot.
for fn in shot find_node tap tap_retry expect_screen ui_has scroll_end launch nudge_or_end \
          screen_sig scroll_rows nudge_goals nudge_clean bar_slice nav_slice ui_dump_retry add_amount \
          set_size set_size_physical slots_for verify_width record_meta \
          hide_system_bars wait_for_app; do
  if ! declare -F "$fn" >/dev/null; then
    echo "missing function: $fn"
    exit 1
  fi
done

# The check that decides whether a frame is cut has to be able to run. Its first
# version asked PIL for the frame's pixels, the runner has none, the import
# failed inside a try, and it said nothing about any frame while the run went
# green. So the witnesses prove themselves before an emulator is booted.
if ! python3 tool/bar_slice_check.py --selftest; then
  echo "bar_slice_check cannot run on this machine, so no frame this lane shoots"
  echo "can be called clean. The run stops here rather than at the last frame."
  exit 1
fi

# The engine decides rasterisation, so two frames shot on different Flutter
# versions differ for reasons that have nothing to do with the app - and the
# repos in this estate mostly float on stable. One line per run puts the
# revision next to the size and density, so a later diff can be attributed to
# the app or to the machine instead of argued about.
#
# The first version read it from `flutter --version --machine` and printed
# engineHash= on every run: that field is not where it looked on 3.50.3, so the
# line existed to attribute a diff and attributed nothing. An always-empty field
# is a green tick over a step that never ran. It now reads the toolchain's own
# files, and says so when they carry nothing, because "not recorded" is a fact
# and a blank is not.
engine_revision() {
  local root="${FLUTTER_ROOT:-}" hash=""
  if [ -z "$root" ] && command -v flutter >/dev/null 2>&1; then
    root=$(cd "$(dirname "$(command -v flutter)")/.." && pwd)
  fi
  if [ -n "$root" ] && [ -r "$root/bin/cache/flutter.version.json" ]; then
    hash=$(python3 - "$root/bin/cache/flutter.version.json" <<'PYJ'
import json, sys
try:
    d = json.load(open(sys.argv[1], encoding="utf-8"))
except Exception:
    raise SystemExit
for key in ("engineCommit", "engineRevision", "engineContentHash", "engine"):
    val = d.get(key)
    if isinstance(val, str) and val:
        print(val)
        break
PYJ
)
  fi
  if [ -z "$hash" ] && [ -n "$root" ] && [ -r "$root/bin/internal/engine.version" ]; then
    hash=$(head -1 "$root/bin/internal/engine.version" | tr -d '\r\n')
  fi
  echo "${hash:-not recorded by this toolchain}"
}

echo "engine: $(flutter --version 2>/dev/null | head -1 | tr -d '\r') | engineRevision=$(engine_revision)"

if [ "${DENSITY_PROBE:-0}" = "1" ]; then
  density_probe "${LOCALE:-en}"
  exit 0
fi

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
    M_LESSON3='الخطوة'
    M_BILLS_BODY='الفاتورة تعود كل فترة'
    T_LESSONS='دروس'; T_LESSONS_MARK='دروس المال'
    M_TODAY='آمن للإنفاق'; M_BUDGET='المتبقي في هذه الفترة'; M_GOALS='أهداف الادخار'
    M_REPORT='تقرير الشهر'; M_EXPENSES='مصاريفك'; M_PAYDAYS='الرواتب القادمة'
    M_DEBTS='ديون بفوائد'; T_SETTINGS='^الإعدادات'; M_SETTINGS='الإعدادات'
    # The page's own title, not a string the page it opens from also carries:
    # '50' matches the Today page's '50/30/20 calculator' row, so a tap that never
    # opened the calculator passed this check and the calc frame was a second copy
    # of Today (25 December, both languages). The Arabic title is on the page.
    T_CALC='50/30/20'; M_CALC='تقسيم الدخل الشهري'
  else
    T_TODAY='^Today'; T_BUDGET='^Budget'; T_EXPENSES='^Your expenses'
    T_GOALS='^Savings goals'; T_REPORTS='^Month report'; T_BILLS='^Bills'
    T_PAYDAYS='^Next paydays'; T_DEBTS='^Debts'; T_BILLS_MARK='^Monthly bills'
    T_GROUPS='Edit groups'; M_GROUPS='Add, rename, or delete'
    T_ADDEXP='^Add an expense'; M_ADDEXP='How much'
    T_FORECAST='^Money forecast'; M_FORECAST='A simple guess'
    T_LESSON1='^Where does my money go'; M_LESSON='After this lesson'; T_CONTINUE='^Continue'
    M_LESSON3='Step '
    M_BILLS_BODY='A bill comes back every period'
    T_LESSONS='Lessons'; T_LESSONS_MARK='Money lessons'
    M_TODAY='Safe to spend'; M_BUDGET='Left this period'; M_GOALS='Savings goals'
    M_REPORT='Month report'; M_EXPENSES='Your expenses'; M_PAYDAYS='Next paydays'
    M_DEBTS='Debts with interest'; T_SETTINGS='^Settings'; M_SETTINGS='Settings'
    # The Today page's entry point is the SECTION label, '50/30/20 calculator',
    # not the page title 'Calculator' - the title is the AppBar of the page it
    # opens, so '^Calculator' could never match the thing that opens it. The
    # numerals are the same in both languages.
    T_CALC='50/30/20'; M_CALC='Monthly income split'
  fi
  # Each language is its own build (the locale is a dart-define), so the data
  # has to be wiped between them or the first language keeps the seed.
  adb wait-for-device >/dev/null 2>&1 || true
  if [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" != "1" ]; then
    echo "emulator is gone before the $loc pass"; exit 1
  fi
  # One date for every job and every language. The Today page's daily figure is
  # the period's remainder over the days left, so two language jobs captured on
  # different days show the same app with different numbers - the same class of
  # untruth as a currency that follows the interface language, and invisible to
  # every check that looks at one frame. Best effort: an image that will not give
  # root keeps its own clock, and the line printed says which it was.
  pin_clock
  # One language per job: the second install is what killed the emulator on the
  # two previous runs, so a job installs its own language once and shoots both
  # widths from it.
  # The two language builds are signed with different keys, so the second
  # install is an update over an incompatible signature and adb refuses it:
  # INSTALL_FAILED_UPDATE_INCOMPATIBLE: Existing package ... signatures do not
  # match newer version. That is why the Arabic pass never ran on three runs in
  # a row - and it was reported as "install failed for ar", which sounds like a
  # build problem. pm clear leaves the package in place; uninstall is what
  # clears the signature.
  adb uninstall "$PKG" >/dev/null 2>&1 || true
  if ! adb install -r -t "build/app/outputs/flutter-apk/app-$loc.apk"; then
    echo "install failed for $loc"; exit 1
  fi
  hide_system_bars
  # The size goes on before the app is ever started, so the app builds at the
  # width the frame claims and nothing has to survive a resize mid-session.
  case "${SIZE:-ten}" in
    seven) set_size_physical 600 719 seven || exit 1 ;;
    ten)   set_size_physical 720 4000 ten || exit 1 ;;
    *)     echo "SIZE must be seven or ten, not '${SIZE}'"; exit 1 ;;
  esac
  # The seed writes the app's first month; these two pages need the rest of it.
  launch
  boost_fixtures "$loc"
  verify_width "${SIZE:-ten}" || exit 1
  # 600dp is exactly the app's tablet breakpoint and the emulator reports it a
  # hair under, so the 7-inch slot is shot at 720dp: still a tablet width, and
  # not one that can round its way back to the phone layout.
  # One width per job too. Shooting both widths from one boot is what killed the
  # last frame of the second width on four runs: the emulator stopped answering
  # screencap about six minutes into the second pass. SIZE=seven or SIZE=ten
  # runs one width; without it, both, for a local run.
  case "${SIZE:-ten}" in
    seven) walk "$loc" seven || rc=1 ;;
    ten)   walk "$loc" ten || rc=1 ;;
    *)     echo "SIZE must be seven or ten, not '${SIZE}'"; exit 1 ;;
  esac
done

adb shell wm size reset >/dev/null 2>&1 || true
adb shell wm density reset >/dev/null 2>&1 || true
if [ -n "${REFUSED:-}" ]; then
  echo "REFUSED frames, not in the set:$REFUSED"
  rc=1
fi
if [ -n "${ERRORS:-}" ]; then
  echo "CHECKS THAT COULD NOT RUN, refused as errors:$ERRORS"
  rc=1
fi
exit $rc

echo "--- tablet screens ---"
ls -l "$OUT"

# (lane trigger marker)
