#!/usr/bin/env python3
"""Picture-side checks the uiautomator dump cannot make on its own.

Each one is aimed at a defect that the dump reported clean on 2026-12-26:

  A  bar-sliver     one row of glyph ink on the app bar's own bottom row with a
                    blank row under it: the top of a text line is cut by the bar.
                    The dump cannot see it, because the text node's bounds start
                    exactly at the bar's bottom.
  B  declared-blank a node the dump says is on screen whose rectangle is blank in
                    the picture: the frame was taken while the screen was still
                    settling, so the tree and the pixels disagree. ten/en bills
                    lost its Add a bill button this way with the button still in
                    the dump at [1217,314][2528,430].
  D  header-above   the budget page's period header must be painted above the
                    progress card. A page scrolled past its own header shows the
                    value with nothing over it.

No PIL: the capture runner has none, and a check that cannot run where the frame
is made is a check that only ever runs afterwards. The PNG is read with the same
stdlib decoder the bar and edge checks use.

Usage:
    frame_checks.py --dump x.ui.xml --frame x.png [--slot budget] [--only NAME] [--json]
Exit 0 clean, 1 a check failed, 2 nothing could be measured.
"""
import argparse
import json
import os
import re
import sys
import xml.etree.ElementTree as ET

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bar_slice_check import png_top  # noqa: E402  - one PNG decoder for the lane

BOUNDS = re.compile(r'\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]')
INK_SUM = 560          # darker than the page surface by roughly 40 a channel
SLIVER_MIN = 4         # ink samples on the bar's own bottom row
SLIVER_BLANK = 2       # ink samples allowed on the row under it


def _bounds(el):
    m = BOUNDS.search(el.get('bounds', '') or '')
    return tuple(map(int, m.groups())) if m else None


def load_dump(dump):
    root = ET.parse(dump).getroot()
    nodes = []

    def walk(el, inbar):
        box = _bounds(el)
        cls = el.get('class') or ''
        text = (el.get('text') or '').strip() or (el.get('content-desc') or '').strip()
        bar = inbar or ('Toolbar' in cls)
        nodes.append({'box': box, 'text': text, 'bar': bar, 'cls': cls.split('.')[-1]})
        for ch in el:
            walk(ch, bar)

    walk(root, False)
    return nodes


def bar_bottom(nodes):
    boxes = [n['box'] for n in nodes if n['box']]
    if not boxes:
        return None
    w = max(b[2] for b in boxes)
    h = max(b[3] for b in boxes)
    cand = [n['box'] for n in nodes
            if n['box'] and n['box'][1] <= 8 and (n['box'][2] - n['box'][0]) >= 0.5 * w
            and n['box'][3] < 0.3 * h]
    return max((c[3] for c in cand), default=None)


def ink_at(lines, ch, x, y, thr=INK_SUM):
    row = lines[y]
    i = x * ch
    return row[i] + row[i + 1] + row[i + 2] < thr


def ink_in(lines, ch, box, step=2):
    x1, y1, x2, y2 = box
    n = 0
    for y in range(y1, y2, step):
        for x in range(x1, x2, step):
            if ink_at(lines, ch, x, y):
                n += 1
    return n


def check_sliver(lines, ch, bb, x0, x1):
    rows = [sum(1 for x in range(x0, x1, 2) if ink_at(lines, ch, x, y))
            for y in range(bb, bb + 6)]
    hit = rows[0] >= SLIVER_MIN and rows[1] <= SLIVER_BLANK and rows[2] <= SLIVER_BLANK
    return hit, rows


def check_declared_blank(nodes, lines, ch, w, h, bb):
    blank = []
    for n in nodes:
        b = n['box']
        if not b or not n['text'] or n['bar']:
            continue
        x1, y1, x2, y2 = b
        if x2 - x1 < 40 or y2 - y1 < 20:
            continue
        # a node running into the capture's last row is partly off-screen: the
        # band under it is the system bar, not a blank the app left
        if y1 < (bb or 0) or y2 > h - 4:
            continue
        if ink_in(lines, ch, (x1, y1, x2, y2)) < 5:
            blank.append([n['text'][:40], list(b)])
    return blank


def check_header_above(nodes, bb):
    cards = [n for n in nodes if n['cls'] == 'ProgressBar' and n['box']]
    if not cards:
        return None
    top = min(c['box'][1] for c in cards)
    above = [n for n in nodes
             if n['text'] and n['box'] and not n['bar']
             and n['box'][3] <= top and n['box'][1] >= (bb or 0)]
    return len(above) == 0


def run(dump, frame, slot='', only=''):
    nodes = load_dump(dump)
    w, h, lines, ch = png_top(frame, 10 ** 9)
    bb = bar_bottom(nodes)
    fails = []
    want = (lambda name: not only or only == name)

    if bb is None:
        return None, ['no app bar node found']

    if want('bar-sliver'):
        texts = [n for n in nodes if n['text'] and n['box'] and not n['bar'] and n['box'][3] > bb]
        texts.sort(key=lambda n: n['box'][1])
        if texts:
            x0 = min(t['box'][0] for t in texts[:3])
            x1 = min(max(t['box'][2] for t in texts[:3]), w)
        else:
            x0, x1 = int(w * 0.1), int(w * 0.9)
        hit, rows = check_sliver(lines, ch, bb, x0, x1)
        if hit:
            fails.append(['A bar-sliver',
                          'ink on the bar row %d then blank: %s' % (bb, rows)])

    if want('declared-blank'):
        blank = check_declared_blank(nodes, lines, ch, w, h, bb)
        if blank:
            fails.append(['B declared-blank',
                          '%d node(s) blank in the picture: %s' % (len(blank), blank[:3])])

    if want('header-above') and slot == 'budget':
        if check_header_above(nodes, bb):
            fails.append(['D header-above',
                          'no text above the progress card: the page is scrolled past its header'])

    return bb, fails


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--dump', required=True)
    ap.add_argument('--frame', required=True)
    ap.add_argument('--slot', default='')
    ap.add_argument('--only', default='')
    ap.add_argument('--json', action='store_true')
    a = ap.parse_args()

    bb, fails = run(a.dump, a.frame, a.slot, a.only)
    if bb is None:
        out = {'dump': a.dump, 'frame': a.frame, 'slot': a.slot,
               'unmeasured': fails[0] if fails else 'no app bar node found', 'fails': []}
        print(json.dumps(out) if a.json else '%-28s UNMEASURED no app bar node'
              % os.path.basename(a.dump))
        return 2
    out = {'dump': a.dump, 'frame': a.frame, 'slot': a.slot, 'bar_bottom': bb,
           'fails': [{'check': c, 'why': why} for c, why in fails]}
    if a.json:
        print(json.dumps(out))
    else:
        print('%-28s %s' % (os.path.basename(a.dump),
                            'FAIL ' + '; '.join(c for c, _ in fails) if fails else 'pass'))
        for c, why in fails:
            print('   %s: %s' % (c, why))
    return 1 if fails else 0


if __name__ == '__main__':
    sys.exit(main())
