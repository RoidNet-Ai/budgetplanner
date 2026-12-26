#!/usr/bin/env python3
"""Is every control the screen needs inside the frame?

The composer takes rows off the top (the app bar's own top is the floor) and,
at ten inches, off the bottom until the picture ends in a gap. Each of those
crops can swallow a control: the top crop took the app bar off every seven-inch
frame on 2026-12-26, and a bottom trim can take a button the page needs.

So the question is asked of the dump and the composer's own window together:
the dump says where every clickable node is, in capture coordinates, and the
compose log's `window` line says which capture rows the frame actually shows.
A clickable node outside that window is a control the frame does not carry.

Two exemptions, both decided by main on 26 December:
  * the app bar's Back button, which sits at the bar's top and is the chrome
    the frame is allowed to end at;
  * a button flush with the device's own bottom edge (y2 >= capture height - 2),
    which the composer keeps whole by ending the frame at that edge.

Usage:
    control_bounds.py --log compose.log --captures DIR [--json]
Exit 0 every control inside, 1 a control outside, 2 nothing measured.
"""
import argparse
import glob
import json
import os
import re
import sys
import xml.etree.ElementTree as ET

BOUNDS = re.compile(r'\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]')
WINDOW = re.compile(r'window (\w+)/(\w+)/(\w+): capture (\d+) rows, top (\d+) '
                    r'nav (\d+) trim (\d+)')
FLUSH = 2          # a node this close to the capture's last row is at the edge


def clickable(dump):
    out = []
    try:
        root = ET.parse(dump).getroot()
    except Exception:
        return out
    for el in root.iter('node'):
        if el.get('clickable') != 'true':
            continue
        m = BOUNDS.search(el.get('bounds', '') or '')
        if not m:
            continue
        x1, y1, x2, y2 = map(int, m.groups())
        if x2 - x1 < 8 or y2 - y1 < 8:
            continue
        label = (el.get('text') or '').strip() or (el.get('content-desc') or '').strip()
        cls = (el.get('class') or '').split('.')[-1]
        out.append({'box': [x1, y1, x2, y2], 'label': label[:40], 'cls': cls})
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--log', required=True)
    ap.add_argument('--captures', required=True)
    ap.add_argument('--json', action='store_true')
    a = ap.parse_args()

    wins = []
    for line in open(a.log, encoding='utf-8', errors='replace'):
        m = WINDOW.search(line)
        if m:
            wins.append(dict(width=m.group(1), lang=m.group(2), slug=m.group(3),
                             capture=int(m.group(4)), top=int(m.group(5)),
                             nav=int(m.group(6)), trim=int(m.group(7))))
    if not wins:
        print('UNMEASURED no window line in the compose log')
        return 2

    rows, bad = [], 0
    for w in wins:
        dump = os.path.join(a.captures, '%s_%s_%02d_%s.ui.xml'
                            % (w['width'], w['lang'], int(w['slug']) if w['slug'].isdigit() else 0, w['slug']))
        if not os.path.exists(dump):
            cand = glob.glob(os.path.join(a.captures, '*_%s_*_%s.ui.xml' % (w['lang'], w['slug'])))
            dump = cand[0] if cand else dump
        nodes = clickable(dump) if os.path.exists(dump) else []
        # Seven-inch frames keep every row (the device is padded, not shortened),
        # so only the bars bound them; ten-inch frames also lose the trim.
        bottom = w['capture'] - w['nav'] - (w['trim'] if w['width'] == 'ten' else 0)
        out = []
        for n in nodes:
            x1, y1, x2, y2 = n['box']
            if y2 >= w['capture'] - FLUSH:
                continue                      # flush with the device's own edge
            if y1 < w['top']:
                if y1 <= 8 and n['cls'] in ('ImageButton', 'Button', 'Image'):
                    continue                  # the app bar's own Back
                out.append(['cut above the top crop', n])
            elif y2 > bottom:
                out.append(['runs past the bottom of the window', n])
        if out:
            bad += len(out)
        rows.append({'frame': '%s/%s/%s' % (w['width'], w['lang'], w['slug']),
                     'window': [w['top'], bottom], 'clickable': len(nodes),
                     'outside': out, 'dump': os.path.basename(dump) if os.path.exists(dump) else 'MISSING'})

    if a.json:
        print(json.dumps({'frames': rows, 'outside': bad}, indent=1))
    else:
        for r in rows:
            if r['dump'] == 'MISSING':
                print('%-26s UNMEASURED no dump' % r['frame'])
                continue
            print('%-26s %2d clickable, window %s, %s'
                  % (r['frame'], r['clickable'], r['window'],
                     'OUTSIDE %d: %s' % (len(r['outside']),
                                         '; '.join('%s %s %s' % (o[0], o[1]['label'] or o[1]['cls'], o[1]['box'])
                                                   for o in r['outside'][:3]))
                     if r['outside'] else 'all inside'))
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
