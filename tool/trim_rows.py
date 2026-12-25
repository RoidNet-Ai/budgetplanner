#!/usr/bin/env python3
"""How many rows must come off the bottom so the frame ends in background.

The composer applies this rule to decide the device image's bottom edge. The walk
needs the same answer before it decides how far to scroll: the offset search used
to minimise "nothing is cut at the bottom", and on the Today page it found that by
scrolling 270 rows, which put the headline under the app bar. A clean bottom
bought with a lost headline is not a clean frame.

One rule, one implementation, two callers. Prints the row count, or OVER when the
ceiling would be exceeded.

    trim_rows.py --frame f.png [--ceiling-pct 100]
    trim_rows.py --selftest
"""
import argparse
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bar_slice_check import png_top  # noqa: E402  - one PNG decoder for the lane

TOL = 6
RAIL_SKIP = 0.10   # the rail's divider runs the full height; the row test is right of it


def modal_colour(path):
    w, h, lines, ch = png_top(path, 0)
    # png_top with rows=0 gives geometry only; decode the whole frame instead
    w, h, lines, ch = png_top(path, h)
    counts = {}
    for y in range(0, len(lines), 17):
        line = lines[y]
        for x in range(0, w, 11):
            i = x * ch
            key = (line[i], line[i + 1], line[i + 2])
            counts[key] = counts.get(key, 0) + 1
    return max(counts, key=counts.get)


BOUNDS = re.compile(r'bounds="\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]"')


def image_height(path):
    """The PNG's height from its IHDR, so this module needs no image library."""
    try:
        with open(path, 'rb') as fh:
            head = fh.read(33)
        if head[:8] != b'\x89PNG\r\n\x1a\n':
            return None
        return int.from_bytes(head[20:24], 'big')
    except OSError:
        return None


def window_bottom(dump):
    """The bottom of the window the dump reports, in its own coordinates."""
    if not dump or not os.path.exists(dump):
        return None
    m = re.search(r'<node[^>]*bounds="\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]"',
                  open(dump, encoding='utf-8', errors='replace').read())
    return int(m.group(4)) if m else None


def content_edge(dump, frame_height=None):
    """The row that becomes the frame's bottom, from the app's own hierarchy.

    The raw capture still carries the taskbar; the composer crops it before it
    trims. Asking the dump for the scrollable's bottom gives the same row the
    composer will crop to, so the walk and the composer measure the same thing.
    """
    if not dump or not os.path.exists(dump):
        return None
    txt = open(dump, encoding='utf-8', errors='replace').read()
    best = None
    for m in re.finditer(r'<node[^>]*scrollable="true"[^>]*>', txt):
        b = BOUNDS.search(m.group(0))
        if not b:
            continue
        y1, y2 = int(b.group(2)), int(b.group(4))
        if y2 - y1 < 100:
            continue
        best = y2 if best is None else max(best, y2)
    if best:
        # A scrollable that reaches the window's bottom has not ended there: the
        # window stops at the navigation bar's 48dp and the app paints under it,
        # so the page's real bottom is the frame's. Without this the composer
        # trims from the bar's top edge, which takes 48dp of the app's own content
        # with it.
        win = window_bottom(dump)
        if frame_height and win and best >= win and frame_height > win:
            return frame_height
        return best
    nodes = []
    for m in re.finditer(r'<node[^>]*>', txt):
        b = BOUNDS.search(m.group(0))
        if not b:
            continue
        x1, y1, x2, y2 = map(int, b.groups())
        nodes.append(((x2 - x1) * (y2 - y1), y2))
    nodes.sort(reverse=True)
    return nodes[1][1] if len(nodes) > 1 else None


def cut_at_edge(dump, edge):
    """Is a node inside a scrollable touching `edge`?

    The distinction the bottom edge needs: a fixed footer that ends where the
    screen ends is the app's own chrome finishing, whole - not content being
    sliced. A node inside the scrollable that touches the edge is the fold, and
    that is what the trim or the offset search is for. The dump carries the
    parent chain, so this is one walk of the tree rather than a guess from
    pixels, which cannot tell a footer from a card on this app.

    Returns True (a cut), False (nothing inside a scrollable touches it) or None
    when there is no dump to ask.
    """
    if not dump or not os.path.exists(dump):
        return None
    try:
        import xml.etree.ElementTree as ET
        root = ET.parse(dump).getroot()
    except Exception:                                          # noqa: BLE001
        return None
    hit = []
    vb = re.compile(r'\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]')

    def walk(el, inside):
        b = vb.search(el.get('bounds', '') or '')
        y1 = y2 = None
        if b:
            y1, y2 = int(b.group(2)), int(b.group(4))
        scroll = el.get('scrollable') == 'true'
        # Ends at the edge is not cut: a card whose bounds finish exactly where
        # the viewport does is whole and flush. Crosses the edge is cut: the
        # viewport is slicing it.
        if inside and y1 is not None and y1 < edge < y2:
            hit.append('%s %d-%d' % ((el.get('class') or '').split('.')[-1], y1, y2))
        for ch in el:
            walk(ch, inside or scroll)

    walk(root, False)
    return bool(hit)


def trim_rows(path, ceiling_pct=100.0, bottom=None, dump=None):
    bg = modal_colour(path)
    w, h, lines, ch = png_top(path, 10 ** 9)
    ceiling = int(h * ceiling_pct / 100.0)
    # The trim may cut content, never the app bar: the search stops at the top of
    # the content area. Without that bound a page whose content runs to the device
    # edge - Arabic today, the expense sheet - found "background" in the app bar
    # 1300 rows up and reported it as a trim.
    if dump and os.path.exists(dump):
        try:
            txt = open(dump, encoding='utf-8', errors='replace').read()
            rows = [(int(m.group(2)), 'scrollable="true"' in m.group(0))
                    for m in re.finditer(r'<node[^>]*bounds="\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]"[^>]*>', txt)]
            starts = [y for y, sc in rows if sc and y > 0]
            if not starts:
                starts = [y for y, _sc in rows if y > int(h * 0.12)]
            if starts:
                ceiling = max(1, (bottom or h) - min(starts))
        except Exception:                                      # noqa: BLE001
            pass
    x0 = int(w * RAIL_SKIP)
    last = (bottom - 1) if bottom else (len(lines) - 1)
    for k in range(0, ceiling + 1):
        y = last - k
        if y <= 0:
            return k
        line = lines[y]
        clean = True
        for x in range(x0, w):
            i = x * ch
            if not (abs(line[i] - bg[0]) <= TOL and abs(line[i + 1] - bg[1]) <= TOL
                    and abs(line[i + 2] - bg[2]) <= TOL):
                clean = False
                break
        if clean and k < ceiling:
            return k
    # The picture decides: if the last row above the content edge is not the page
    # background, the frame ends on ink and the trim runs further. A node-tree
    # exemption used to return 0 here for frames whose content ends in cards, and
    # on 24 December that shipped four cut frames the eye found in a minute.
    return None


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
        w, h = 200, 400
        base = [[(255, 255, 255)] * w for _ in range(h)]
        # a card corner in the last 30 rows -> trim 30
        rows = [list(r) for r in base]
        for y in range(h - 10, h):
            for x in range(40, 150):
                rows[y][x] = (238, 244, 238)
        p = os.path.join(d, 'corner.png')
        write_png(p, w, h, rows)
        got = trim_rows(p, 5.0)
        print('selftest corner       -> %s (want 10)' % got)
        ok = ok and got == 10

        # content all the way down -> OVER
        rows = [list(r) for r in base]
        for y in range(0, h):
            for x in range(40, 150):
                rows[y][x] = (238, 244, 238)
        p2 = os.path.join(d, 'solid.png')
        write_png(p2, w, h, rows)
        got = trim_rows(p2, 5.0)
        print('selftest solid        -> %s (want None)' % got)
        ok = ok and got is None

        # clean frame -> 0
        p3 = os.path.join(d, 'clean.png')
        write_png(p3, w, h, base)
        got = trim_rows(p3, 5.0)
        print('selftest clean        -> %s (want 0)' % got)
        ok = ok and got == 0
    print('trim_rows selftest: %s' % ('all three cases run' if ok else 'FAILED'))
    return 0 if ok else 1


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--frame')
    ap.add_argument('--ceiling-pct', type=float, default=100.0)
    ap.add_argument('--dump', default=None)
    ap.add_argument('--selftest', action='store_true')
    a = ap.parse_args()
    if a.selftest:
        return selftest()
    if not a.frame:
        ap.error('--frame is required')
    bottom = content_edge(a.dump, image_height(a.frame)) if a.dump else None
    got = trim_rows(a.frame, a.ceiling_pct, bottom, a.dump)
    print('OVER' if got is None else got)
    return 0


if __name__ == '__main__':
    sys.exit(main())
