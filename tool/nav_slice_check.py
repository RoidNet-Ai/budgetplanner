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

# Ink is the loud case and shape is the quiet one. A line of text cut through
# leaves dark pixels; the top of the next card cut through leaves a light
# rounded rectangle with no text in it at all, and the ink test called that
# clean on ten_en_01_today. The rule that covers both: the last visible content
# row must be page background. Anything that is not the background is something
# being cut - a line, a card, a divider, a button.
SHAPE_ROWS = 6
SHAPE_TOL = 10         # per-channel distance from the page background
SHAPE_MIN_PX = 4       # pixels in one row before it is a shape and not antialiasing
SHAPE_SKIP = 0.03      # ignore the outer 3% each side: bezel shadow, not content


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


def page_background(path, row):
    """The page's own background colour, as the modal colour above the edge.

    Sampled rather than assumed: the app's background is white on the light
    theme and something else under another, and a hard-coded white would call
    every card a cut on a dark theme.
    """
    try:
        w, _h, lines, ch = png_top(path, max(1, row))
    except Exception:                                          # noqa: BLE001
        return None
    counts = {}
    for y in range(0, len(lines), 13):
        line = lines[y]
        for x in range(0, w, 7):
            i = x * ch
            # The exact colour, not a bucket: rounding white to 248 shrank the
            # distance to a 238-card to 10 and the tolerance swallowed it. The
            # selftest caught that, which is why the card case is in it.
            key = (line[i], line[i + 1], line[i + 2])
            counts[key] = counts.get(key, 0) + 1
    if not counts:
        return None
    return max(counts, key=counts.get)


def cut_shape(path, row, rows=SHAPE_ROWS, tol=SHAPE_TOL, min_px=SHAPE_MIN_PX):
    """{} when the last rows are page background, else what is touching the edge.

    Returns None when the frame cannot be read - which is unverified, never
    clean.
    """
    bg = page_background(path, row)
    if bg is None:
        return None
    try:
        w, _h, lines, ch = png_top(path, row + 1)
    except Exception:                                          # noqa: BLE001
        return None
    x0, x1 = int(w * SHAPE_SKIP), int(w * (1 - SHAPE_SKIP))
    for y in range(max(0, row - rows), min(len(lines), row)):
        line = lines[y]
        first = None
        n = 0
        for x in range(x0, x1):
            i = x * ch
            d = max(abs(line[i] - bg[0]), abs(line[i + 1] - bg[1]),
                    abs(line[i + 2] - bg[2]))
            if d > tol:
                n += 1
                if first is None:
                    first = (x, (line[i], line[i + 1], line[i + 2]), d)
        # A row that is one non-background colour across most of the width is a
        # bar rather than content: the app's own navigation bar sits directly
        # above the viewport edge and is not something being cut.
        # 95%, not 60%: a bar spans the width, a card does not. At 60% the
        # selftest's own card case was skipped as if it were a bar, which is
        # exactly the sort of threshold that quietly disables a check.
        if n >= int((x1 - x0) * 0.95):
            continue
        if n >= min_px:
            return {'row': y, 'x': first[0], 'colour': first[1],
                    'delta': first[2], 'count': n}
    return {}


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
    """The bottom of the window uiautomator reported, in its own coordinates.

    The first node in a dump is the window, and in immersive mode its bottom is
    the navigation bar's top edge, not the display's: the app paints the bar's
    48dp underneath and the dump's window excludes it. Measured on 25 December -
    1504 of 1600 at ten inches and 1824 of 1920 at seven, on all 29 frames, with
    the top and both sides at zero.
    """
    if not dump or not os.path.exists(dump):
        return None
    m = re.search(r'<node[^>]*bounds="\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]"',
                  open(dump, encoding='utf-8', errors='replace').read())
    return int(m.group(4)) if m else None


def content_edge(dump, frame_height=None):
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
    # A scrollable that reaches the window's bottom edge has not ended there: the
    # window ends at the navigation bar and the page continues under it. So the
    # page's real bottom is the frame's, and the check must look there - reading
    # the window's edge as the content's is how 28 "clean" verdicts measured rows
    # 1498-1504 and never 1505-1600, and passed a frame cut at row 1919.
    win = window_bottom(dump)
    if frame_height and win and best >= win and frame_height > win:
        return frame_height, 'scrollable+inset'
    return best, 'scrollable'


def modal_edge(dump):
    """The bottom of the topmost dialog, when the screen has one.

    addexpense is a modal over the Today page: there is no scrollable node, so
    the content edge is the dialog's own bottom. Without this the witness has
    nothing to read and reports unverified - honest, but useless for a slot that
    is in the set.
    """
    if not dump or not os.path.exists(dump):
        return None
    try:
        txt = open(dump, encoding='utf-8', errors='replace').read()
    except OSError:
        return None
    best = None
    for m in re.finditer(r'<node[^>]*class="[^"]*(Dialog|BottomSheet|Modal)[^"]*"[^>]*>', txt):
        b = BOUNDS.search(m.group(0))
        if not b:
            continue
        y2 = int(b.group(4))
        best = y2 if best is None else max(best, y2)
    if best:
        return best
    # Flutter draws its own dialogs, so there is no android Dialog class to find:
    # addexpense's tree is FrameLayout, LinearLayout, View, EditText, Button. What
    # it does have is the app's own window, which is the largest node under the
    # root - [0,0][2560,1480] on the ten-inch frames, with the taskbar's own
    # [0,1480][2560,1600] view beside it. That bottom is the edge to test.
    nodes = []
    for m in re.finditer(r'<node[^>]*>', txt):
        b = BOUNDS.search(m.group(0))
        if not b:
            continue
        x1, y1, x2, y2 = map(int, b.groups())
        nodes.append(((x2 - x1) * (y2 - y1), y2))
    nodes.sort(reverse=True)
    if len(nodes) > 1:
        return nodes[1][1]
    return None


def node_cut(dump, edge):
    """A node that crosses `edge` with less than a quarter of itself visible.

    Used where the tree does describe the thing being cut - a dialog's own
    controls - and not as a general bottom rule, because this app's cards are
    not nodes at all.
    """
    if not dump or not os.path.exists(dump):
        return None
    try:
        txt = open(dump, encoding='utf-8', errors='replace').read()
    except OSError:
        return None
    worst = None
    for m in re.finditer(r'<node[^>]*>', txt):
        node = m.group(0)
        b = BOUNDS.search(node)
        if not b:
            continue
        x1, y1, x2, y2 = map(int, b.groups())
        if not (y1 < edge < y2) or (y2 - y1) < 8 or (x2 - x1) < 8:
            continue
        frac = (edge - y1) / (y2 - y1)
        if frac < 0.25 and (worst is None or frac < worst['fraction']):
            t = re.search(r'text="([^"]*)"', node)
            worst = {'top': y1, 'bottom': y2, 'fraction': round(frac, 3),
                     'text': (t.group(1) if t else '')[:40]}
    return worst


def measure(frame, taskbar_top, density, dump=None):
    if not frame or not os.path.exists(frame):
        return {'code': 2, 'why': 'no frame at %s' % frame}
    row, why = content_edge(dump, image_height(frame))
    if not row:
        row = modal_edge(dump)
        why = 'dialog' if row else why
        if row:
            cut = node_cut(dump, row)
            if cut:
                return {'code': 1, 'edge': 'dialog edge', 'row': row, 'node': cut}
            return {'code': 0, 'row': row, 'witness': 'dialog'}
    if row:
        ink, widest = ink_above(frame, row)
        if ink is None:
            return {'code': 2, 'why': 'the frame could not be read'}
        if ink and widest < FILL_SHARE:
            return {'code': 1, 'edge': 'content edge (%s)' % why, 'row': row,
                    'ink': ink, 'widest': round(widest, 3)}
        shape = cut_shape(frame, row)
        if shape is None:
            return {'code': 2, 'why': 'the frame could not be read for shapes'}
        if shape:
            return {'code': 1, 'edge': 'content edge (%s)' % why, 'row': shape['row'],
                    'shape': shape}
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
        shape = cut_shape(frame, row)
        if shape is None:
            return {'code': 2, 'why': 'the frame could not be read for shapes'}
        if shape:
            return {'code': 1, 'edge': edge, 'row': shape['row'], 'shape': shape}
    return {'code': 0, 'nav_row': int(taskbar_top) - nav_px,
            'taskbar_row': int(taskbar_top)}


def report(name, r):
    if r['code'] == 2:
        print('UNVERIFIED %s: %s - not clean, not judged' % (name, r['why']))
    elif r['code'] == 0:
        print('bottom %s: clean (no ink in the %d rows above the content edge at %d, '
              'found by %s)' % (name, INK_ROWS, r['row'], r.get('witness', '?')))
    elif 'node' in r:
        nd = r['node']
        print('CUT %s: a node straddles the %s at row %d - "%s" is %d px tall and only '
              '%.0f%% of it is visible, a sliver not a fold'
              % (name, r['edge'], r['row'], nd['text'] or '(no text)',
                 nd['bottom'] - nd['top'], nd['fraction'] * 100))
    elif 'shape' in r:
        sh = r['shape']
        print('CUT %s: a shape straddles the %s at row %d - first non-background '
              'pixel at x=%d, colour #%02x%02x%02x (delta %d), %d px in that row '
              '- shoot this screen at a different offset'
              % (name, r['edge'], sh['row'], sh['x'], sh['colour'][0], sh['colour'][1],
                 sh['colour'][2], sh['delta'], sh['count']))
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
        base = [[(255, 255, 255)] * w for _ in range(h)]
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

        # A light card edge above the boundary is a cut the ink test cannot see:
        # the top of the next card is a rounded rectangle with no text in it.
        rows = [list(r) for r in base]
        for y in range(44, 50):
            for x in range(4, 30):
                rows[y][x] = (238, 244, 238)
        p4 = os.path.join(d, 'shape.png')
        write_png(p4, w, h, rows)
        r = measure(p4, 50, 160)
        print('selftest shape cut    -> code %d colour %s (want 1, a shape)'
              % (r['code'], r.get('shape', {}).get('colour')))
        ok = ok and r['code'] == 1 and 'shape' in r

        # ...and a background row at the boundary is clean even though the page
        # above it is busy, which is the case a threshold tuned on ink alone
        # gets wrong in the other direction.
        rows = [list(r) for r in base]
        for y in range(20, 30):
            for x in range(4, 30):
                rows[y][x] = (238, 244, 238)
        p5 = os.path.join(d, 'gap.png')
        write_png(p5, w, h, rows)
        r = measure(p5, 50, 160)
        print('selftest clean gap    -> code %d (want 0)' % r['code'])
        ok = ok and r['code'] == 0

        r = measure(p2, None, 160)
        print('selftest no taskbar   -> code %d (want 2)' % r['code'])
        ok = ok and r['code'] == 2
        r = measure(p2, 50, None)
        print('selftest no density   -> code %d (want 2)' % r['code'])
        ok = ok and r['code'] == 2
    print('nav_slice_check selftest: %s' % ('all seven cases run' if ok else 'FAILED'))
    return 0 if ok else 1


def same_top(dump, old_dump):
    """0 when the first text node of `old_dump` is still on the page.

    Scrolling to make the bottom clean can take content off the top: on the
    Today page 270 rows of search put "Safe to spend today" under the app bar,
    and the frame that came back had a clean bottom and no headline. The first
    text node is the cheapest witness for that, and it is the app's own tree
    rather than a guess.
    """
    if not dump or not old_dump or not os.path.exists(dump) or not os.path.exists(old_dump):
        return 2
    def texts(path):
        # Parsed as XML, not matched with a regex: an attribute value can contain
        # a '>' and the regex then silently finds nothing, which reads as "no
        # text on the page" rather than "the pattern was wrong".
        import xml.etree.ElementTree as ET
        try:
            root = ET.parse(path).getroot()
        except Exception:                                      # noqa: BLE001
            return []
        # The app bar's own title is the first text on every screen, so it says
        # nothing about whether this page kept its content. Skip the bar: 12% of
        # the frame's height clears it on both widths.
        height = 0
        for node in root.iter('node'):
            b = BOUNDS.search(node.get('bounds') or '')
            if b:
                height = max(height, int(b.group(4)))
        floor = int(height * 0.12)
        out = []
        for node in root.iter('node'):
            # Flutter puts its labels in content-desc as often as in text; a
            # check that reads only text sees an empty page.
            t = ((node.get('text') or '') or (node.get('content-desc') or '')).strip()
            b = BOUNDS.search(node.get('bounds') or '')
            if t and b and int(b.group(2)) >= floor:
                out.append((t, int(b.group(2))))
        out.sort(key=lambda p: p[1])
        return out
    old = texts(old_dump)
    new = texts(dump)
    if not old:
        return 2
    first_text = old[0][0]
    for t, y in new:
        if t == first_text:
            return 0
    print('TOP LOST: "%s" was the first text on the page and is not on it after the scroll'
          % first_text)
    return 1


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--frame')
    ap.add_argument('--dump', default=None)
    ap.add_argument('--taskbar-top', type=int, default=None)
    ap.add_argument('--density', type=int, default=None)
    ap.add_argument('--same-top', default=None)
    ap.add_argument('--name', default='')
    ap.add_argument('--selftest', action='store_true')
    a = ap.parse_args()
    if a.selftest:
        return selftest()
    if a.same_top:
        return same_top(a.dump, a.same_top)
    r = measure(a.frame, a.taskbar_top, a.density, a.dump)
    report(a.name or a.frame or '?', r)
    return r['code']


if __name__ == '__main__':
    sys.exit(main())
