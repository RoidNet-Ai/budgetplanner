#!/usr/bin/env python3
"""How far to scroll so the frame's bottom edge lands in the gap under a card.

The fixed nudge was the wrong instrument for a list of unknown length: on the
invoices page at ten inches, 40 rows moved a cut line from seven rows deep to
twelve, and the frame was refused for a scroll that made it worse. The dump knows
where the cards end, so the distance is measured rather than guessed.

Prints the row count to scroll, or nothing when the dump has no card to measure
(the caller falls back to a fixed nudge and says so).

    nudge_rows.py --dump ui.xml --height 1600
"""
import argparse
import re
import sys
import xml.etree.ElementTree as ET

BOUNDS = re.compile(r'\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]')


def nudge(dump, height, pad=6, min_width=200, min_height=40):
    root = ET.parse(dump).getroot()
    best = None
    for node in root.iter('node'):
        m = BOUNDS.match(node.get('bounds') or '')
        if not m:
            continue
        x1, y1, x2, y2 = (int(v) for v in m.groups())
        # A card, not a label and not the page: wide enough and tall enough, and
        # already on the screen. Anything past the edge is what the cut is made
        # of, so it is not what we measure against.
        if x2 - x1 < min_width or y2 - y1 < min_height:
            continue
        if y2 <= 0 or y2 > height:
            continue
        if best is None or y2 > best:
            best = y2
    if best is None:
        return None
    return max(1, height - best + pad)


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument('--dump', required=True)
    ap.add_argument('--height', type=int, required=True)
    ap.add_argument('--pad', type=int, default=6)
    args = ap.parse_args(argv[1:])
    try:
        n = nudge(args.dump, args.height, args.pad)
    except Exception as exc:  # noqa: BLE001 - the caller falls back and says so
        sys.stderr.write('could not measure a nudge: %s\n' % exc)
        return 1
    if n is None:
        sys.stderr.write('no card in the dump to measure a nudge against\n')
        return 1
    print(n)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
