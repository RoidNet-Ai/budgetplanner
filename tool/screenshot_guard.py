#!/usr/bin/env python3
"""Decide whether a captured frame is a drawn screen or still the launch image.

A splash screen is not blank: it has the app icon on a background, and the
status bar clock moves, so two splash frames are never byte-identical. The
identity test that was meant to catch this passed on a real splash. This
compares pixels on a coarse grid instead and asks whether enough of the screen
changed to be a different picture.

    python3 tool/screenshot_guard.py launch.png candidate.png --min-diff 0.12

Exits 0 when the candidate differs from the launch frame by at least the
threshold, 1 when it does not (still the splash), 2 on a bad input. Standard
library only: the runner has python3 and nothing else guaranteed.
"""
import argparse
import struct
import sys
import zlib

GRID_W, GRID_H = 24, 48


def read_png(path):
    """Return (width, height, rows) for an 8-bit RGB/RGBA/grey PNG."""
    with open(path, 'rb') as f:
        data = f.read()
    if data[:8] != b'\x89PNG\r\n\x1a\n':
        raise ValueError('not a png: %s' % path)
    pos = 8
    width = height = depth = colour = None
    idat = bytearray()
    while pos < len(data):
        (length,) = struct.unpack('>I', data[pos:pos + 4])
        ctype = data[pos + 4:pos + 8]
        body = data[pos + 8:pos + 8 + length]
        pos += 12 + length
        if ctype == b'IHDR':
            width, height, depth, colour = struct.unpack('>IIBB', body[:10])
        elif ctype == b'IDAT':
            idat += body
        elif ctype == b'IEND':
            break
    if depth != 8 or colour not in (0, 2, 4, 6):
        raise ValueError('unsupported png (depth %s, colour %s)' % (depth, colour))
    channels = {0: 1, 2: 3, 4: 2, 6: 4}[colour]
    raw = zlib.decompress(bytes(idat))
    stride = width * channels
    rows = []
    prev = bytearray(stride)
    pos = 0
    for _ in range(height):
        ftype = raw[pos]
        pos += 1
        line = bytearray(raw[pos:pos + stride])
        pos += stride
        if ftype == 1:
            for i in range(channels, stride):
                line[i] = (line[i] + line[i - channels]) & 0xFF
        elif ftype == 2:
            for i in range(stride):
                line[i] = (line[i] + prev[i]) & 0xFF
        elif ftype == 3:
            for i in range(stride):
                left = line[i - channels] if i >= channels else 0
                line[i] = (line[i] + ((left + prev[i]) >> 1)) & 0xFF
        elif ftype == 4:
            for i in range(stride):
                a = line[i - channels] if i >= channels else 0
                b = prev[i]
                c = prev[i - channels] if i >= channels else 0
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                pr = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                line[i] = (line[i] + pr) & 0xFF
        elif ftype != 0:
            raise ValueError('bad filter %s' % ftype)
        rows.append(line)
        prev = line
    return width, height, rows, channels


def grid(path):
    width, height, rows, channels = read_png(path)
    cells = []
    for gy in range(GRID_H):
        y0 = gy * height // GRID_H
        y1 = max(y0 + 1, (gy + 1) * height // GRID_H)
        for gx in range(GRID_W):
            x0 = gx * width // GRID_W
            x1 = max(x0 + 1, (gx + 1) * width // GRID_W)
            total = 0
            count = 0
            for y in range(y0, y1):
                line = rows[y]
                for x in range(x0, x1):
                    i = x * channels
                    total += line[i] + line[i + 1] + line[i + 2] if channels >= 3 else line[i]
                    count += 1
            cells.append(total / (count * (3 if channels >= 3 else 1)))
    return cells


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('launch')
    ap.add_argument('candidate')
    ap.add_argument('--min-diff', type=float, default=0.12,
                    help='fraction of grid cells that must change')
    ap.add_argument('--cell-delta', type=float, default=12.0,
                    help='how much a cell has to change to count')
    args = ap.parse_args()
    try:
        a = grid(args.launch)
        b = grid(args.candidate)
    except Exception as exc:  # noqa: BLE001 - the step must fail loudly
        print('::error::cannot read a frame: %s' % exc)
        return 2
    changed = sum(1 for x, y in zip(a, b) if abs(x - y) >= args.cell_delta)
    fraction = changed / len(a)
    print('changed %.3f of the grid (%.1f%%), threshold %.3f'
          % (fraction, fraction * 100, args.min_diff))
    return 0 if fraction >= args.min_diff else 1


if __name__ == '__main__':
    sys.exit(main())
