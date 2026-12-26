#!/usr/bin/env python3
"""Does this frame end on a card, or does it end inside one?

    python3 tool/torn_card_check.py frame.png

Prints YES when the bottom edge of the app window lands on page background, so
no card is crossed. Prints NO, with the reason, when a card runs through the
bottom edge - the case that reads to a buyer as a torn card - and when the card
that crosses starts so high that the page cannot have been shown whole.

It works on a single PNG with no capture rig, no UI dump and no knowledge of the
app. Everything it needs is in the pixels:

  * the app window is the picture's largest light region, so the bezel and the
    outer background are skipped by lightness, not by a fixed inset;
  * a card's fill is a flat colour a shade off the page behind it, so at the
    window's bottom row each stretch of colour says what the edge landed on:
    page background (nothing is crossed), card fill (a card is crossed), or a
    line darker than both (a card's own border, or its shadow);
  * text is much darker than either, so ink in the last few rows says the card
    was cut through its text rather than through its padding.

Method limit, and it is the important one: a card whose bottom border lands
exactly on the edge and a card cut through by the edge leave the same pixels.
This answers "what did the bottom edge land on", and when that is a line it says
so and points at the crop rather than guessing. The crop is the instrument; this
is the overview.

--padding-ok  also passes a card that crosses the edge with only its padding cut
              (no ink in the last rows). Off by default: a card crossing the edge
              is a NO.
--crop PATH   where to write the 1:1 crop of the bottom edge (default: the frame's
              own name with -bottom.png beside it).

Exit status: 0 for YES, 1 for NO, 2 for a frame it could not read.
"""
import os
import sys

try:
    from PIL import Image
except ImportError:
    print("NO - Pillow is not installed (python3 -m pip install pillow)")
    raise SystemExit(2)

CROP_ROWS = 240
INK_ROWS = 8
MIN_WINDOW_ROWS = 200
CARD_MIN_WIDTH = 0.12          # of the window's width
HIGH_ON_PAGE = 0.40            # a card crossing above this is a page shown in part


def lum(c):
    return (c[0] * 299 + c[1] * 587 + c[2] * 114) // 1000


def near(a, b, tol):
    return all(abs(a[i] - b[i]) <= tol for i in range(3))


def main(argv):
    args, crop_path, padding_ok = [], None, False
    i = 1
    while i < len(argv):
        a = argv[i]
        if a == '--padding-ok':
            padding_ok = True
        elif a == '--crop':
            i += 1
            crop_path = argv[i] if i < len(argv) else None
        elif a.startswith('-'):
            print(f"NO - unknown option {a}")
            return 2
        else:
            args.append(a)
        i += 1
    if len(args) != 1:
        print("usage: python3 tool/torn_card_check.py FRAME.png [--padding-ok] [--crop PATH]")
        return 2
    path = args[0]

    try:
        im = Image.open(path).convert('RGB')
    except Exception as exc:
        print(f"NO - the frame could not be read ({exc})")
        return 2
    w, h = im.size
    px = im.load()
    step = max(1, w // 400)

    # The app window: the rows and columns where the picture is light.
    def row_light(y):
        n = sum(1 for x in range(0, w, step) if lum(px[x, y]) >= 200)
        return n / len(range(0, w, step)) >= 0.30

    yb = None
    for y in range(h - 1, -1, -1):
        if row_light(y):
            yb = y
            break
    if yb is None:
        print("NO - no app window found in this picture; it is not a frame of a screen")
        return 2
    # The window's top: the highest light row in the picture. Walking up from the
    # bottom and stopping at the first dark band does not work - a page puts dark
    # bands inside itself (a filled button, a header) - and it made two frames
    # here look a third of their real height.
    yt = None
    for y in range(0, max(0, yb - 100)):
        if row_light(y):
            yt = y
            break
    if yt is None or yb - yt < MIN_WINDOW_ROWS:
        print("NO - no app window found in this picture; it is not a frame of a screen")
        return 2
    page_h = yb - yt + 1

    # The page behind the cards: the commonest light colour in the window.
    counts = {}
    for y in range(yt, yb + 1, max(1, page_h // 200)):
        for x in range(0, w, step * 2):
            c = px[x, y]
            if lum(c) >= 200:
                counts[c] = counts.get(c, 0) + 1
    # The two colours the window is mostly made of: the page behind the cards and
    # the cards' own fill. The page is the lighter of the two - picking the most
    # common colour instead picks the cards, because cards cover more of a page
    # than the gaps between them, and that inverts every answer below.
    top = sorted(counts.items(), key=lambda kv: -kv[1])[:2]
    if len(top) == 1 or abs(lum(top[0][0]) - lum(top[1][0])) < 3:
        page = top[0][0]
        card_page_split = False
    else:
        page = max(top, key=lambda kv: lum(kv[0]))[0]
        card_page_split = True

    # What the bottom row landed on, left to right, inside the window only.
    row = []
    for x in range(0, w, step):
        c = px[x, yb]
        row.append((x, c, 'out' if lum(c) < 200 else
                    'page' if near(c, page, 4) else 'card'))

    # Stretches of card at the bottom edge, wide enough to be a card.
    spans, start = [], None
    for x, c, kind in row + [(w, None, 'out')]:
        if kind == 'card' and start is None:
            start = x
        elif kind != 'card' and start is not None:
            spans.append((start, x))
            start = None
    min_w = CARD_MIN_WIDTH * w
    spans = [s for s in spans if (s[1] - s[0]) >= min_w]

    def crop():
        out = crop_path or path.rsplit('.', 1)[0] + '-bottom.png'
        top = max(0, yb - CROP_ROWS + 1)
        d = os.path.dirname(out)
        if d and not os.path.isdir(d):
            os.makedirs(d, exist_ok=True)
        im.crop((0, top, w, yb + 1)).save(out)
        print(f"     crop at 1:1: {out} (rows {top}-{yb})")

    if not card_page_split:
        print(f"YES - the frame is one flat surface to its bottom edge at row {yb}; no card is crossed")
        crop()
        return 0

    if not spans:
        edge = 'page background' if any(k == 'page' for _, _, k in row) else 'nothing'
        print(f"YES - the frame ends on {edge} at row {yb}; no card is crossed")
        crop()
        return 0

    x0, x1 = spans[0]
    fill = px[(x0 + x1) // 2, yb]

    # Where the card starts: the first row above the edge that is page background
    # again. Inside a card the row is fill, text or border - all of them not-page -
    # so a line of text does not end the card early; the gap between two cards does.
    def mostly_page(y):
        n = 0
        total = 0
        for x in range(x0, x1, step):
            total += 1
            if near(px[x, y], page, 4):
                n += 1
        return total and n / total >= 0.5

    y = yb
    while y > yt and not mostly_page(y - 1):
        y -= 1
    card_top = y
    frac = (card_top - yt) / page_h

    # Ink at the edge: text is sparse and dark; a border or a shadow is a
    # continuous line. Measured across the whole window, because the cut line can
    # sit anywhere in it.
    ink = 0
    for yy in range(max(yt, yb - INK_ROWS), yb + 1):
        lit = [x for x in range(0, w, step) if lum(px[x, yy]) >= 200]
        if not lit:
            continue
        lo, hi = min(lit), max(lit)
        span = range(lo, hi, step)
        dark = sum(1 for x in span if lum(px[x, yy]) < lum(fill) - 25) / max(1, len(span))
        if 0.02 <= dark <= 0.35:
            ink += 1

    crop()
    where = (f"the card crossing the edge starts at row {card_top}, "
             f"{yb - card_top + 1} rows above it ({frac:.0%} down the page)")
    if ink:
        print(f"NO - torn: text is cut at the bottom edge. {where}.")
        return 1
    if frac < HIGH_ON_PAGE:
        print(f"NO - the page cannot be shown whole at this size: {where}, above the 40% line.")
        return 1
    if padding_ok:
        print(f"YES - a card crosses the bottom edge but only its padding is cut. {where}.")
        return 0
    print(f"NO - a card crosses the bottom edge; only its padding is cut, so it reads as "
          f"more below rather than as torn. {where}.")
    return 1


if __name__ == '__main__':
    raise SystemExit(main(sys.argv))
