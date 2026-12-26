#!/usr/bin/env python3
"""The page's own row pitch, measured from the rendered tree.

Why this exists. The capture lane's nudge candidates were a hand-picked list -
20, 40, 120, 100, 60, 180 rows - and the budget page's card pitch is 196. The
loop therefore never tried the one offset that lands in the gap between two
cards, and refused the same frame six times for the same reason. A list of
numbers chosen by hand is the same defect as a fixed alphabetical prefix: it
works until the page changes.

The pitch is the dominant vertical distance between consecutive content rows in
the dump. Multiples of it are the offsets that put the frame's bottom edge in a
gap between rows rather than through one.

Prints the pitch in rows, or nothing when the page does not have one (fewer than
three repeats of any gap). Callers fall back to their fixed nudges on empty.

An empty answer has three causes and the caller cannot tell them apart from the
exit status of the first version, which returned 0 for all of them: the dump
could not be read, the dump holds too few text nodes to measure, or the page
really has no repeating pitch. On 26 December a caller passed a path that is
never written, so budget and bills measured nothing on every run and the log
read "0 0 0 0" - a measurement failing, presented as a page without a pitch.
Now: 0 measured, 3 dump unreadable, 4 too few rows to measure. Nothing on stdout
except the number, so `pitch=$(...)` still works.
"""
import argparse
import re
import sys
from collections import Counter


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dump", required=True)
    ap.add_argument("--min-repeats", type=int, default=3)
    a = ap.parse_args()
    try:
        txt = open(a.dump, encoding="utf-8", errors="replace").read()
    except OSError as e:
        print("row_pitch: cannot read %s (%s)" % (a.dump, e.strerror or e), file=sys.stderr)
        return 3
    if not txt.strip():
        print("row_pitch: %s is empty" % a.dump, file=sys.stderr)
        return 3
    tops = []
    for m in re.finditer(r'<node[^>]*bounds="\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]"[^>]*>', txt):
        tag = m.group(0)
        if not re.search(r'(text|content-desc)="[^"]+"', tag):
            continue
        y1, y2 = int(m.group(2)), int(m.group(4))
        if y2 - y1 <= 0:
            continue
        tops.append(y1)
    tops = sorted(set(tops))
    gaps = Counter()
    for i in range(1, len(tops)):
        d = tops[i] - tops[i - 1]
        if 40 <= d <= 600:
            gaps[d] += 1
    if len(tops) < 4:
        print("row_pitch: %s holds %d text row(s), too few to measure a pitch"
              % (a.dump, len(tops)), file=sys.stderr)
        return 4
    if not gaps:
        return 0
    pitch, count = gaps.most_common(1)[0]
    if count < a.min_repeats:
        print("row_pitch: no gap repeats %d times in %s; the page has no pitch to give"
              % (a.min_repeats, a.dump), file=sys.stderr)
        return 0
    print(pitch)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
