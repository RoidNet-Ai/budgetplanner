#!/usr/bin/env python3
"""Is a line cut by the bar at the bottom of a RAW capture?

Two different bars cut content at the bottom of this app's captures, and the dump
only knows about one of them:

  a tab screen   Scaffold(bottomNavigationBar: NavigationBar) puts the app's own bar
                 at the bottom, and the ListView clips its content at the viewport
                 edge, which is that bar's top row. The app nav bar has no node in
                 the dump - it is Flutter-drawn - so its top is measured as the
                 taskbar's top minus the bar's height in pixels (80dp at the
                 capture density).
  a pushed page  has no app bar at the bottom, so the body runs to the screen edge
                 and the system taskbar clips it. The taskbar's top is in the dump.

The witness is the picture, as it is for the top edge: a line straddling the edge
leaves dark ink in the few rows just above it. A list at a clean offset leaves a gap
between the last card and the bar.

Exit 0 clean, 1 a line is cut (shoot the screen at a different offset), 2 the bar
could not be located (unverified - never clean).

    nav_slice_check.py --frame f.png --taskbar-top 1812 --density 288 [--name slug]
    nav_slice_check.py --selftest
"""

import argparse
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bar_slice_check import png_top  # noqa: E402  - one PNG decoder for the lane

NAV_BAR_DP = 80        # NavigationBar's default height, which this app does not override
BOUNDS = re.compile(r'\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]')
INK_ROWS = 6
DARK_LUMA = 140
FILL_SHARE = 0.6       # a row this dark across this share is a fill, not a line


def ink_above(path, row, rows=INK_ROWS, luma=DARK_LUMA):
    """(count, fill_share) of dark pixels in the rows just above `row`."""
    try:
        w, _h, lines, ch = png_top(path, row + 1)
    except Exception:                                          # noqa: BLE001
        return None, None
    total = 0
    widest = 0.0
    xs = list(range(int(w * 0.03), int(w * 0.97), 2))
    for y in range(max(0, row - rows), min(len(lines), row)):
        line = lines[y]
        dark = 0
        for x in xs:
            i = x * ch
            if (line[i] * 299 + line[i + 1] * 587 + line[i + 2] * 114) // 1000 < luma:
                dark += 1
        total += dark
        widest = max(widest, dark / max(1, len(xs)))
    return total, widest


def content_edge(dump):
    """(row, witness) of the bottom of the page's own scrollable viewport.

    The dump gives this exactly, per frame, with no bar detection and no density:
    a tab screen's ListView ends where the app's nav bar begins (1668 here), and a
    pushed page's ends at the taskbar (1812). That difference is why one fixed bar
    height gave seven different answers - the two screens have different edges.
    """
    if not dump or not os.path.exists(dump):
        return None, 'no dump'
    best = None
    for m in re.finditer(r'<node[^>]*scrollable="true"[^>]*>', open(dump).read()):
        b = BOUNDS.search(m.group(0))
        if not b:
            continue
        y1, y2 = int(b.group(2)), int(b.group(4))
        if y2 - y1 < 100:
            continue
        best = y2 if best is None else max(best, y2)
    if best is None:
        return None, 'no scrollable node in the dump'
    return best, 'scrollable'


def measure(frame, taskbar_top, density, dump=None):
    if not frame or not os.path.exists(frame):
        return {'code': 2, 'why': 'no frame at %s' % frame}
    row, why = content_edge(dump)
    if row:
        ink, widest = ink_above(frame, row)
        if ink is None:
            return {'code': 2, 'why': 'the frame could not be read'}
        if ink and widest < FILL_SHARE:
            return {'code': 1, 'edge': 'content edge (%s)' % why, 'row': row,
                    'ink': ink, 'widest': round(widest, 3)}
        return {'code': 0, 'row': row, 'witness': why}
    if not taskbar_top:
        return {'code': 2, 'why': why}
    if not density:
        return {'code': 2, 'why': 'no density: the app nav bar height cannot be derived'}
    nav_px = round(NAV_BAR_DP * density / 160.0)
    candidates = [('app nav bar', int(taskbar_top) - nav_px),
                  ('taskbar', int(taskbar_top))]
    for edge, row in candidates:
        if row <= 0:
            continue
        ink, widest = ink_above(frame, row)
        if ink is None:
            return {'code': 2, 'why': 'the frame could not be read'}
        if ink and widest < FILL_SHARE:
            return {'code': 1, 'edge': edge, 'row': row, 'ink': ink,
                    'widest': round(widest, 3)}
    return {'code': 0, 'nav_row': int(taskbar_top) - nav_px,
            'taskbar_row': int(taskbar_top)}


def report(name, r):
    if r['code'] == 2:
        print('UNVERIFIED %s: %s - not clean, not judged' % (name, r['why']))
    elif r['code'] == 0:
        print('bottom %s: clean (no ink in the %d rows above the content edge at %d, '
              'found by %s)' % (name, INK_ROWS, r['row'], r.get('witness', '?')))
    else:
        print('CUT %s: a line straddles the %s at row %d (%d dark pixels, widest row '
              '%.0f%% of the width) - shoot this screen at a different offset'
              % (name, r['edge'], r['row'], r['ink'], r['widest'] * 100))


def selftest():
    import struct
    import tempfile
    import zlib

    def write_png(path, w, h, rows):
        def chunk(tag, data):
            return (struct.pack('>I', len(data)) + tag + data
                    + struct.pack('>I', zlib.crc32(tag + data) & 0xffffffff))
        raw = b''.join(b'\x00' + bytes(v for px in row for v in px) for row in rows)
        with open(path, 'wb') as fh:
            fh.write(b'\x89PNG\r\n\x1a\n'
                     + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0))
                     + chunk(b'IDAT', zlib.compress(raw))
                     + chunk(b'IEND', b''))

    ok = True
    with tempfile.TemporaryDirectory() as d:
        w, h = 40, 60
        base = [[(240, 245, 240)] * w for _ in range(h)]
        # clean: a dark line well above both candidate rows
        rows = [list(r) for r in base]
        for y in range(10, 16):
            for x in range(5, 20):
                rows[y][x] = (20, 20, 20)
        p = os.path.join(d, 'clean.png')
        write_png(p, w, h, rows)
        r = measure(p, 50, 160)     # nav bar row = 50-80 = -30 (skipped), taskbar 50
        print('selftest clean        -> code %d (want 0)' % r['code'])
        ok = ok and r['code'] == 0

        # cut at the taskbar edge
        rows = [list(r) for r in base]
        for y in range(44, 50):
            for x in range(5, 20):
                rows[y][x] = (20, 20, 20)
        p2 = os.path.join(d, 'cut.png')
        write_png(p2, w, h, rows)
        r = measure(p2, 50, 160)
        print('selftest cut          -> code %d edge %s (want 1, taskbar)'
              % (r['code'], r.get('edge')))
        ok = ok and r['code'] == 1 and r.get('edge') == 'taskbar'

        # a full-width fill just above the bar is not a line
        rows = [list(r) for r in base]
        for y in range(44, 50):
            for x in range(0, w):
                rows[y][x] = (20, 20, 20)
        p3 = os.path.join(d, 'fill.png')
        write_png(p3, w, h, rows)
        r = measure(p3, 50, 160)
        print('selftest fill         -> code %d (want 0)' % r['code'])
        ok = ok and r['code'] == 0

        r = measure(p2, None, 160)
        print('selftest no taskbar   -> code %d (want 2)' % r['code'])
        ok = ok and r['code'] == 2
        r = measure(p2, 50, None)
        print('selftest no density   -> code %d (want 2)' % r['code'])
        ok = ok and r['code'] == 2
    print('nav_slice_check selftest: %s' % ('all five cases run' if ok else 'FAILED'))
    return 0 if ok else 1


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--frame')
    ap.add_argument('--dump', default=None)
    ap.add_argument('--taskbar-top', type=int, default=None)
    ap.add_argument('--density', type=int, default=None)
    ap.add_argument('--name', default='')
    ap.add_argument('--selftest', action='store_true')
    a = ap.parse_args()
    if a.selftest:
        return selftest()
    r = measure(a.frame, a.taskbar_top, a.density, a.dump)
    report(a.name or a.frame or '?', r)
    return r['code']


if __name__ == '__main__':
    sys.exit(main())
