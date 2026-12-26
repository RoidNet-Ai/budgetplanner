#!/usr/bin/env python3
"""Is the system bar in this capture?

Reads the picture, not dumpsys. On 2026-12-23 the lane wrote
`policy_control immersive.full=*`, read it back, relaunched the app, logged
"immersive.full=* confirmed on the device" - and the Android 13 taskbar and the
three navigation buttons were still drawn in all 32 captures. The sidecar then
said "0 rows top, 0 bottom", the composer cropped nothing, and every frame
carried a launcher. A setting that reads back is not a screen that changed.

So the question is answered from pixels: the navigation cluster is a filled
dark disc and a filled dark rounded square, side by side near the right edge of
the bottom band. The app's own tab bar draws outlined icons and labels, which
are neither filled nor that size. Two such blobs next to each other is the
system; anything else is the app.

Usage:  bar_probe.py <capture.png> [--band FRACTION]
Prints: "clean" or "system-bar: <what was found>"
Exit:   0 clean, 1 system bar found, 2 could not read the picture
"""

import struct
import sys
import zlib

BAND_FRACTION = 0.135     # of the capture height, at the bottom
DARK = 90                 # luma below this is a control, not a surface
LIGHT = 205               # ... and above this, for a dark system bar
MIN_SIDE = 0.018          # blob bbox side, as a fraction of capture width
MAX_SIDE = 0.075
MIN_FILL = 0.55           # a disc is ~0.79 filled, an outline icon is ~0.25
RIGHT_FRACTION = 0.45     # the navigation cluster lives in the right 45%


def read_png(path):
    """Return (width, height, pixels) for an 8-bit RGB/RGBA non-interlaced PNG."""
    data = open(path, 'rb').read()
    if data[:8] != b'\x89PNG\r\n\x1a\n':
        raise ValueError('not a png')
    pos = 8
    idat = b''
    w = h = depth = ctype = None
    while pos < len(data):
        (length,) = struct.unpack('>I', data[pos:pos + 4])
        ctag = data[pos + 4:pos + 8]
        body = data[pos + 8:pos + 8 + length]
        pos += 12 + length
        if ctag == b'IHDR':
            w, h, depth, ctype, _, _, interlace = struct.unpack('>IIBBBBB', body)
            if depth != 8 or ctype not in (2, 6) or interlace != 0:
                raise ValueError('unsupported png: depth %s type %s interlace %s'
                                 % (depth, ctype, interlace))
        elif ctag == b'IDAT':
            idat += body
        elif ctag == b'IEND':
            break
    raw = zlib.decompress(idat)
    channels = 3 if ctype == 2 else 4
    stride = w * channels
    out = bytearray(stride * h)
    prev = bytearray(stride)
    pos = 0
    for y in range(h):
        f = raw[pos]
        pos += 1
        line = bytearray(raw[pos:pos + stride])
        pos += stride
        if f == 1:
            for i in range(channels, stride):
                line[i] = (line[i] + line[i - channels]) & 0xFF
        elif f == 2:
            for i in range(stride):
                line[i] = (line[i] + prev[i]) & 0xFF
        elif f == 3:
            for i in range(stride):
                left = line[i - channels] if i >= channels else 0
                line[i] = (line[i] + ((left + prev[i]) >> 1)) & 0xFF
        elif f == 4:
            for i in range(stride):
                a = line[i - channels] if i >= channels else 0
                b = prev[i]
                c = prev[i - channels] if i >= channels else 0
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                pr = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                line[i] = (line[i] + pr) & 0xFF
        elif f != 0:
            raise ValueError('bad filter %d' % f)
        out[y * stride:(y + 1) * stride] = line
        prev = line
    return w, h, bytes(out), channels


def blobs(w, h, px, channels, band, light=False):
    """Connected components in the bottom band, as (x0, y0, x1, y1, area, fill).

    Both polarities, because the bar follows the device theme: the capture
    emulator draws a light taskbar with dark controls, and the same emulator
    running a release build drew a BLACK bar with white controls. The first
    version of this probe only looked for dark blobs, called that frame clean,
    and would have passed a frame with the navigation buttons in it.
    """
    y0 = h - band
    dark = bytearray(w * band)
    for y in range(band):
        row = (y0 + y) * w * channels
        base = y * w
        for x in range(w):
            i = row + x * channels
            luma = (px[i] * 299 + px[i + 1] * 587 + px[i + 2] * 114) // 1000
            if (luma > LIGHT) if light else (luma < DARK):
                dark[base + x] = 1
    seen = bytearray(len(dark))
    found = []
    for start in range(len(dark)):
        if not dark[start] or seen[start]:
            continue
        stack = [start]
        seen[start] = 1
        xs = []
        ys = []
        while stack:
            i = stack.pop()
            cy, cx = divmod(i, w)
            xs.append(cx)
            ys.append(cy)
            for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
                if 0 <= ny < band and 0 <= nx < w:
                    j = ny * w + nx
                    if dark[j] and not seen[j]:
                        seen[j] = 1
                        stack.append(j)
        bx0, bx1 = min(xs), max(xs)
        by0, by1 = min(ys), max(ys)
        area = len(xs)
        box = (bx1 - bx0 + 1) * (by1 - by0 + 1)
        found.append((bx0, by0 + y0, bx1, by1 + y0, area, area / float(box)))
    return found


def main(argv):
    if len(argv) < 2:
        print('usage: bar_probe.py <capture.png> [--band FRACTION]')
        return 2
    band_fraction = BAND_FRACTION
    if '--band' in argv:
        band_fraction = float(argv[argv.index('--band') + 1])
    w, h, px, channels = read_png(argv[1])
    band = max(40, int(h * band_fraction))
    min_side = max(8, int(w * MIN_SIDE))
    max_side = int(w * MAX_SIDE)
    right = int(w * (1 - RIGHT_FRACTION))

    controls = []
    for (x0, y0, x1, y1, area, fill) in (blobs(w, h, px, channels, band, light=False)
                                        + blobs(w, h, px, channels, band, light=True)):
        bw, bh = x1 - x0 + 1, y1 - y0 + 1
        if not (min_side <= bw <= max_side and min_side <= bh <= max_side):
            continue
        if fill < MIN_FILL:
            continue
        if 0.65 <= bw / float(bh) <= 1.55:
            controls.append((x0, y0, bw, bh, fill))

    nav = [c for c in controls if c[0] >= right]
    nav.sort(key=lambda c: c[0])
    # Every pair, not the first two: the app's own content puts other dark
    # shapes in the band (an icon at the tab bar's edge cleared the size and
    # fill tests on the seven-inch capture and hid the pair behind it).
    for i in range(len(nav)):
        for j in range(i + 1, len(nav)):
            a, b = nav[i], nav[j]
            if abs((a[1] + a[3] / 2.0) - (b[1] + b[3] / 2.0)) <= max(12, a[3] * 0.5):
                print('system-bar: two filled dark controls side by side in the bottom '
                      '%d rows (%dx%d at x=%d, %dx%d at x=%d, fill %.2f/%.2f) - the '
                      'navigation buttons are on screen, so the app never went immersive'
                      % (band, a[2], a[3], a[0], b[2], b[3], b[0], a[4], b[4]))
                return 1
    # A dark band across the whole bottom is the navigation bar itself, and the
    # glyph test above cannot see it when the buttons are thin or the bar is
    # drawn without them (the ten-inch expense frame carried a 1440x126 black
    # band with 18px glyphs, under the size floor, and read as clean).
    # The band has to reach the frame's bottom edge, because that is where the
    # navigation bar is: it is the bottom of the window, so nothing of the app
    # can be below it. Without that test the rule also matched the app's own
    # full-width button - ten-inch report's "Export CSV" is 2496x116, dark, and
    # ends 76 rows above the bottom - and refused a frame whose immersive was
    # never lost, stopping both ten-inch sets at their fourth screen on
    # 26 December. A wide dark control inside the page is content; a wide dark
    # band that ends at the edge is the system.
    dark = [b for b in blobs(w, h, px, channels, band, light=False)
            if b[0] <= w * 0.02 and b[2] >= w * 0.98
            and b[3] >= h - 2
            and h * 0.02 <= (b[3] - b[1] + 1) <= h * 0.12]
    if dark:
        b = max(dark, key=lambda b: b[4])
        print('system-bar: a dark band across the whole bottom (%dx%d at y=%d, '
              'fill %.2f) - the navigation bar is on screen, so the app never went '
              'immersive' % (b[2] - b[0] + 1, b[3] - b[1] + 1, b[1], b[5]))
        return 1
    print('clean')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
