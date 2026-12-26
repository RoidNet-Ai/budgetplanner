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
"""
import argparse
import re
from collections import Counter


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dump", required=True)
    ap.add_argument("--min-repeats", type=int, default=3)
    a = ap.parse_args()
    try:
        txt = open(a.dump, encoding="utf-8", errors="replace").read()
    except OSError:
        return 0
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
    if not gaps:
        return 0
    pitch, count = gaps.most_common(1)[0]
    if count < a.min_repeats:
        return 0
    print(pitch)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
