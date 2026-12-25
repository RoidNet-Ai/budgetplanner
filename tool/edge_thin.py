"""Is the ink at the bottom edge cut flat, or thinning out?

A page longer than the screen always carries content at its bottom edge - that is
what a screenshot of a list looks like. The defect is a line sliced through: the
last row still carries full-strength ink, the glyph shapes cut flat by the edge. A
flush ending thins out instead - descenders, the space under a baseline, the
bottom of a card - so the ink fraction falls toward the edge.

Exit 1 when the edge is cut flat (refuse the frame), 0 when it thins or is blank.
"""
import sys

from PIL import Image

ROWS = 8
INK = 110          # luminance below this is ink, not card surface or page
FLOOR = 0.002      # less than this share of a row is not a line at all


def measure(path, rows=ROWS):
    im = Image.open(path).convert('L')
    w, h = im.size
    px = im.load()
    fracs = []
    for k in range(rows):
        y = h - 1 - k
        dark = 0
        for x in range(0, w, 2):
            if px[x, y] < INK:
                dark += 1
        fracs.append(dark / (w / 2.0))
    last = fracs[0]
    peak = max(fracs)
    if peak < FLOOR:
        return 0, 'blank at the edge (peak %.4f)' % peak
    if last >= 0.5 * peak:
        return 1, 'ink cut flat at the edge (last %.4f of peak %.4f)' % (last, peak)
    return 0, 'ink thins out at the edge (last %.4f of peak %.4f)' % (last, peak)


if __name__ == '__main__':
    code, why = measure(sys.argv[1])
    print(why)
    sys.exit(code)
