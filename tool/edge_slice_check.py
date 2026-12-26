#!/usr/bin/env python3
"""Is any glyph cut by an edge of the composed store frame?

The defect, budgetplanner 2026-12-24: the capture's scrollable has no bottom inset,
so the last card runs under whatever is drawn at the bottom. On a pushed screen that
is the system taskbar, and the composer crops the taskbar off at a fixed 108 rows -
which leaves the half-cut date line in the store image ("12 December" sliced through
the middle, composed frame 05_invoices of run 51570645936).

This check is the net, not the fix. It judges the COMPOSED frame, because that is the
artifact that ships, and it asks one question with no bar detection, no density and no
knowledge of the app: does dark ink touch any of the four edges?

Why that question: a bar at the bottom of a composed frame is a uniform band, and its
own icons sit above its bottom padding, so a clean frame's outermost rows are either
background or bar colour. A row of text clipped by the frame's own edge leaves dark
glyph pixels in the outermost row, which is what 05_invoices shows and no other frame
in that set does.

Interior cuts are a different defect and this check cannot see them: 02_budget's
"Spent 0.00" is sliced by the app's own nav bar inside the frame. That one needs the
bar-top witness, and it is why this file is one of two.

    edge_slice_check.py --frame composed.png [--name slug] [--json] [--rows 2]
    edge_slice_check.py --selftest

Exit 0 no ink at an edge, 1 ink at an edge (refuse the frame), 2 the frame could not
be read (unverified - never clean).
"""

import argparse
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bar_slice_check import png_top  # noqa: E402  - one PNG decoder for the lane

DARK_LUMA = 140
EDGE_ROWS = 2


BG_TOL = 18   # per-channel distance from the corner pixel that is still background


def ink_at_edges(path, rows=EDGE_ROWS, luma=DARK_LUMA):
    """(counts, width, height) of dark pixels that are not the frame's background.

    The background is the frame's own corner pixel, not an assumption. The
    composed canvas is dark teal and the check used to count every pixel of it as
    ink, so on 2026-12-24 it flagged all four edges of all seven ten-inch frames -
    and the same verdict on art committed days earlier. A composed frame's
    background is whatever the composer painted; the corner is the definition of
    it, and a pixel close to that colour is background however dark it is.
    """
    w, h, lines, ch = png_top(path, 0)  # 0 rows decodes the header only
    w, h, lines, ch = png_top(path, h)
    line0 = lines[0]
    bg = (line0[0], line0[1], line0[2])

    def is_ink(line, i):
        r, g, b = line[i], line[i + 1], line[i + 2]
        if abs(r - bg[0]) <= BG_TOL and abs(g - bg[1]) <= BG_TOL and abs(b - bg[2]) <= BG_TOL:
            return False
        return (r * 299 + g * 587 + b * 114) // 1000 < luma

    counts = {'top': 0, 'bottom': 0, 'left': 0, 'right': 0}
    for y in list(range(0, rows)) + list(range(max(0, h - rows), h)):
        line = lines[y]
        for x in range(0, w):
            if is_ink(line, x * ch):
                counts['top' if y < rows else 'bottom'] += 1
    for y in range(0, h):
        line = lines[y]
        for x in list(range(0, rows)) + list(range(max(0, w - rows), w)):
            if is_ink(line, x * ch):
                counts['left' if x < rows else 'right'] += 1
    return counts, w, h


def measure_image(im, rows=EDGE_ROWS):
    """The same question asked of the device image, before it is pasted.

    The composed frame cannot answer it: the canvas is painted by the composer,
    its background is a generated pattern, and "dark ink" on it is the composer's
    own artwork. The device image is the app's pixels, which is what a sliced
    glyph is made of.
    """
    im = im.convert("RGB")
    w, h = im.size
    px = im.load()
    bg = px[0, 0]

    def is_ink(p):
        r, g, b = p
        if abs(r - bg[0]) <= BG_TOL and abs(g - bg[1]) <= BG_TOL and abs(b - bg[2]) <= BG_TOL:
            return False
        return (r * 299 + g * 587 + b * 114) // 1000 < DARK_LUMA

    counts = {'top': 0, 'bottom': 0, 'left': 0, 'right': 0}
    for y in list(range(0, rows)) + list(range(max(0, h - rows), h)):
        for x in range(0, w):
            if is_ink(px[x, y]):
                counts['top' if y < rows else 'bottom'] += 1
    for y in range(0, h):
        for x in list(range(0, rows)) + list(range(max(0, w - rows), w)):
            if is_ink(px[x, y]):
                counts['left' if x < rows else 'right'] += 1
    edges = [e for e, n in counts.items() if n > 0]
    return {'code': 1 if edges else 0, 'edges': edges, 'counts': counts}


def measure(path, rows=EDGE_ROWS):
    if not path or not os.path.exists(path):
        return {'code': 2, 'why': 'no frame at %s' % path}
    try:
        counts, w, h = ink_at_edges(path, rows)
    except Exception as exc:                                   # noqa: BLE001
        return {'code': 2, 'why': 'could not read the frame: %s' % exc}
    cut = [edge for edge, n in counts.items() if n > 0]
    return {'code': 1 if cut else 0, 'counts': counts, 'edges': cut,
            'width': w, 'height': h}


def report(name, r, as_json=False):
    if as_json:
        print(json.dumps({'name': name, **r}))
        return
    if r['code'] == 2:
        print('UNVERIFIED %s: %s - not clean, not judged' % (name, r['why']))
        return
    c = r['counts']
    if r['code'] == 0:
        print('edges %s: clean (top %d bottom %d left %d right %d dark pixels)'
              % (name, c['top'], c['bottom'], c['left'], c['right']))
        return
    print('CUT %s: ink at the %s edge (top %d bottom %d left %d right %d) - a glyph '
          'is sliced by the frame\'s own edge, so the composed frame is not shippable'
          % (name, ', '.join(r['edges']), c['top'], c['bottom'], c['left'], c['right']))


def _write_png(path, w, h, rows):
    """A tiny PNG writer for the selftest: one row per (r,g,b) list."""
    import struct
    import zlib

    def chunk(tag, data):
        return (struct.pack('>I', len(data)) + tag + data
                + struct.pack('>I', zlib.crc32(tag + data) & 0xffffffff))

    raw = b''.join(b'\x00' + bytes(v for px in row for v in px) for row in rows)
    png = (b'\x89PNG\r\n\x1a\n'
           + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0))
           + chunk(b'IDAT', zlib.compress(raw))
           + chunk(b'IEND', b''))
    open(path, 'w').write('') if False else None
    with open(path, 'wb') as fh:
        fh.write(png)


def selftest():
    import tempfile
    ok = True
    with tempfile.TemporaryDirectory() as d:
        # clean: background everywhere, a dark block well inside the frame
        rows = [[(240, 245, 240)] * 40 for _ in range(30)]
        for y in range(10, 20):
            for x in range(10, 30):
                rows[y][x] = (20, 20, 20)
        clean = os.path.join(d, 'clean.png')
        _write_png(clean, 40, 30, rows)
        r = measure(clean)
        print('selftest clean frame -> code %d (want 0)' % r['code'])
        ok = ok and r['code'] == 0

        # cut: the same dark block runs to the last row
        rows2 = [[(240, 245, 240)] * 40 for _ in range(30)]
        for y in range(20, 30):
            for x in range(10, 30):
                rows2[y][x] = (20, 20, 20)
        cut = os.path.join(d, 'cut.png')
        _write_png(cut, 40, 30, rows2)
        r = measure(cut)
        print('selftest cut frame   -> code %d, edges %s (want 1, bottom)'
              % (r['code'], r.get('edges')))
        ok = ok and r['code'] == 1 and r.get('edges') == ['bottom']

        r = measure(os.path.join(d, 'missing.png'))
        print('selftest missing     -> code %d (want 2)' % r['code'])
        ok = ok and r['code'] == 2
    print('edge_slice_check selftest: %s' % ('both directions run' if ok else 'FAILED'))
    return 0 if ok else 1


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--frame')
    ap.add_argument('--name', default='')
    ap.add_argument('--rows', type=int, default=EDGE_ROWS)
    ap.add_argument('--json', action='store_true')
    ap.add_argument('--selftest', action='store_true')
    a = ap.parse_args()
    if a.selftest:
        return selftest()
    r = measure(a.frame, a.rows)
    report(a.name or a.frame or '?', r, a.json)
    return r['code']


if __name__ == '__main__':
    sys.exit(main())
