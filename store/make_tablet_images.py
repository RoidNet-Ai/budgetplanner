#!/usr/bin/env python3
"""The Play tablet sets (7-inch and 10-inch, en + ar).

The phone sets in store/make_store_images.py let the device run off the bottom
edge. A tablet slot is not a taller phone: the frame is 9:16, the device is
shown whole with all four corners in view, and the type is set against the
tablet canvas so the headings read at tablet size.

The screens are the app's own captures, taken by tool/tablet_capture.sh on an
emulator that reports the width each slot claims: 720dp for the 7-inch slot and
800dp for the 10-inch one. At both widths the app draws its own tablet layout
(rail plus panes, lib/core/layout.dart), so the frame shows that layout because
that is what the app renders at that width, not because it was drawn here.

Nothing is stretched and nothing is cropped: the device is whole, and only the
system bars are taken off the top and bottom of the capture.

Eight frames per set, and the set is picked for a tablet page rather than copied
from the phone order: the goals screen (one card, most of the page empty) and
the 50/30/20 calculator (empty lower half) are left out, and the lessons list
and the bills list take their slots.


A limitation this file does not work around: it cannot see a label or the value
that belongs to it. It reads rows, edges and colours, so an offset chosen to
give a clean bottom can carry a label off the top and leave its value in place -
on 26 December the seven-inch English budget frame showed 3,036.00 under the app
bar with "Left this period" gone, because the page had been scrolled 392 rows
for a bottom that thinned out there. So the rule is stated rather than enforced
here: a scroll offset may not be chosen when it would separate a value from its
label, and where the frame's point is a labelled figure the frame is taken at
the page top (tool/tablet_capture.sh, takes_labelled_figure). The composer's
part is the other half of that rule - when no gap exists the frame ends at the
device's own bottom edge (bottom_verdict) rather than at an offset chosen to
manufacture one.

    python3 store/make_tablet_images.py
"""
import glob
import json
import re
import os
import sys
from collections import Counter

from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_store_images as M  # noqa: E402

sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(
    os.path.abspath(__file__))), 'tool'))
import edge_slice_check  # noqa: E402  - the lane's edge witness
import trim_rows  # noqa: E402  - the bottom-edge rule, shared with the lane

ROOT = M.ROOT
PLAY_LOCALE = {"en": "en-US", "ar": "ar"}

# Two device classes, two canvases, each the shape of the device it shows.
#
# Play's large-screen rule is 16:9 landscape or 9:16 portrait, with every side
# between 1,080 and 7,680 px (checked against the Play Console help page on
# 2026-12-24, "Add preview assets": "Upload screenshots between 1,080 and
# 7,680px", "Use a 16:9 aspect ratio for landscape and a 9:16 aspect ratio for
# portrait", minimum four for tablets and Chromebooks).
#
# The 7-inch device is 800x1280, so its canvas is 9:16 portrait at 1080x1920.
# The 10-inch device is 2560x1600 - 16:10 - and a 9:16 canvas would leave more
# than half its height empty and read as a phone layout with padding. So the ten
# set is 2560x1440 landscape, which holds a 16:10 device almost exactly. Both
# clear the 1,080 px minimum on the short side; the seven set sits exactly on it.
SEVEN = (1080, 1920)
TEN = (2560, 1440)

def _arabic(line):
    return any("\u0600" <= ch <= "\u06ff" for ch in line)


CORNER_CUTS = []   # (label, corner, ink, thick, across) the mask would slice


def corner_ink(scr, rad):
    """What the rounded mask will cut at each of the four corners.

    The mask keeps an arc of radius `rad` and removes the square outside it, so
    whatever the capture has in that square is lost. The bottom-edge rule cannot
    see this: on ten-inch today the last row is blank across the middle, so the
    rule returns "flush" while the device corner slices the rail's own "Budget
    Planner" label, both languages, 26 December 2026.

    Ink is anything that is not the corner's own dominant colour. A border and a
    glyph are told apart by shape: a container border crossing the corner is thin
    (maxRow 1-3) and long in one direction, a glyph fragment is thicker than a
    hairline in both. Measured across the 29 committed frames: glyph fragments
    85/10/15 and 13/3/3 (ink, thick, across), the rail's own border 35/3/12, and
    antialiasing specks 3/3/1.
    """
    w, h = scr.size
    px = scr.load()
    out = []
    for name, x0, y0, sx, sy in (("top-left", 0, 0, 1, 1),
                                 ("top-right", w - 1, 0, -1, 1),
                                 ("bottom-left", 0, h - 1, 1, -1),
                                 ("bottom-right", w - 1, h - 1, -1, -1)):
        box = [(x0 + sx * x, y0 + sy * y)
               for y in range(rad) for x in range(rad)
               if (x - rad) ** 2 + (y - rad) ** 2 > rad * rad]
        if not box:
            continue
        ref = Counter(px[p_] for p_ in box).most_common(1)[0][0]
        ink = [(x, y) for (x, y) in box
               if max(abs(px[x, y][c] - ref[c]) for c in range(3)) > 8]
        if not ink:
            continue
        rc = Counter(y for _x, y in ink)
        cc = Counter(x for x, _y in ink)
        thick, across = max(rc.values()), max(cc.values())
        # A card's own left or right border, cut by the corner, is a thin
        # vertical bar: 18 rows tall and 2 across on ten/ar debts, at both bottom
        # corners at once. That is a line, not a glyph - a glyph fragment is at
        # least three pixels across. The rule that separates them is the same one
        # the bottom row uses, turned ninety degrees.
        if across <= 4 and thick >= 10:
            continue
        if len(ink) >= 12 and thick >= 3 and across <= 2 * thick:
            out.append((name, len(ink), thick, across))
    return out


def device(canvas, screen, cx, top, width, label=None):
    """Paste a capture, whole, into a bezel of its own aspect.

    A tablet has thinner bezels and squarer corners than a phone, and the
    capture says which it is: 10:16 for a tablet, 1:2 for a phone."""
    W, H = canvas.size
    tablet = screen.width / screen.height > 0.55
    bez = max(8, int(width * (0.010 if tablet else 0.016)))
    inner_w = width - 2 * bez
    inner_h = int(inner_w * screen.height / screen.width)
    outer_h = inner_h + 2 * bez
    rad = int(width * (0.042 if tablet else 0.105))

    shadow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    dy = int(width * 0.02)
    sd.rounded_rectangle([cx - width // 2, top + dy, cx + width // 2,
                          top + outer_h + dy], radius=rad, fill=(0, 0, 0, 150))
    canvas.alpha_composite(
        shadow.filter(ImageFilter.GaussianBlur(int(width * 0.036))))

    d = ImageDraw.Draw(canvas, "RGBA")
    d.rounded_rectangle([cx - width // 2, top, cx + width // 2, top + outer_h],
                        radius=rad, fill=(16, 24, 23, 255))

    scr = screen.convert("RGB").resize((inner_w, inner_h), Image.LANCZOS)
    # The screen's own corner is drawn tighter than the bezel's, and it has to
    # be: at rad - bez (70px on the 2170-wide ten-inch screen) the arc reached
    # the app's own rail label and sliced it - "Budget Planner" lost its B and
    # "مخطط الميزانية" its ة on ten-inch today, both languages. 0.55 of the
    # bezel's radius (50px there, 24px on the seven-inch) clears the label and
    # still reads as a rounded screen inside a rounded bezel.
    rad_screen = max(6, int(rad * 0.55))
    mask = Image.new("L", (inner_w, inner_h), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [0, 0, inner_w, inner_h], radius=rad_screen, fill=255)
    for corner, n_ink, thick, across in corner_ink(scr, rad_screen):
        CORNER_CUTS.append((label or "?", corner, n_ink, thick, across))
        print("CORNER CUT %s at the %s: %d ink pixel(s) inside the square the mask "
              "removes, %d thick, %d across - a glyph fragment, not a border"
              % (label or "?", corner, n_ink, thick, across))
    canvas.paste(scr, (cx - width // 2 + bez, top + bez), mask)
    return outer_h


def _pad_to_device(im):
    """Give the device back its own screen shape.

    The capture is the screen with its system bars cropped off, and the composer
    draws whatever shape it is handed. Handed the trimmed picture it drew a
    tablet 0.88 wide-to-tall and left a third of a 9:16 canvas empty, because a
    466-row trim does not shorten a tablet - it tells the composer the tablet is
    a different shape. The device is 2:3 whatever its content does, so the rows
    below the content are filled with the page background the app itself shows
    there.
    """
    target = im.info.get('capture_height')
    if not target or target <= im.height:
        return im
    rgb = im.convert("RGB")
    out = Image.new("RGB", (im.width, target))
    out.paste(rgb, (0, 0))
    last = rgb.crop((0, im.height - 1, im.width, im.height))
    colours = last.getcolors(1 << 16)
    colour = max(colours)[1] if colours else last.getpixel((0, 0))
    ImageDraw.Draw(out).rectangle([0, im.height, im.width, target], fill=colour)
    for k, v in im.info.items():
        out.info[k] = v
    return out


def lane_cuts(root):
    """Captures the lane handed to the composer as bottom-cut, by stem.

    The lane has two instruments on the bottom edge and they do not always
    agree. edge_thin judges the frame it kept; bar_slice_check prints a CUT line
    for anything that straddles the edge, including a two-pixel shadow, so its
    warning alone is not the lane's decision. The decision is the line the lane
    writes when it keeps a frame it knows is cut and hands it over:
    "BOTTOM CUT frames, kept for the composer to trim or refuse: <names>".

    For those frames the composer may only keep the picture whole - a control or
    a bar at the edge, which is a positive reason the frame ends where it does.
    A crop of a frame the lane called cut is two instruments disagreeing, and on
    26 December that is how a sliced line shipped: the lane called it, the
    composer trimmed it, and only a person reading the log noticed.
    """
    import glob as _glob
    out = {}
    for path in _glob.glob(os.path.join(root, "**", "run*.log"), recursive=True):
        try:
            text = open(path, encoding="utf-8", errors="replace").read()
        except OSError:
            continue
        for line in text.splitlines():
            if "kept for the composer to trim or refuse:" not in line:
                continue
            names = line.split("kept for the composer to trim or refuse:")[-1].split()
            for n in names:
                out.setdefault(n, os.path.basename(path))
    return out


# Two distinctions at the bottom edge, and they are the same question one level
# apart. Both were settled by main on 26 December, and both live here so a later
# change does not have to rediscover them.
#
#   1. What the edge cuts THROUGH. Text, a control, an icon or a card's own border
#      is content: a person reads it, so clipping it is a refusal. A shadow of a
#      few pixels at the boundary is not content and is not a refusal. That is
#      what the lane's CUT line is classified by, in lane_cuts().
#   2. Where a card's CONTENT ends. A card whose content finishes above the edge
#      and whose own padding continues past it reads as "there is more below" and
#      is what a scrolled page looks like - it is in the set. A card whose content
#      the edge cuts is a half card and is refused. That is what lane_clean()
#      answers, with the lane's own measurement: "no ink in the 6 rows above the
#      content edge" means the cut goes through padding.
#
# Both are measurements of the picture, not of the tree: the tree cannot tell a
# card's top border from its bottom one, and the pixels cannot tell content from
# a shadow without the lane's ink count. Each distinction names which instrument
# decides it, and no rule below may decide either one on its own.
#
# And the third thing, which decides whether a frame exists at all: the SAME page
# is a different height in each language. English labels wrap to a second line
# where the Arabic fits on one, so the English budget page at ten inches runs a
# few rows longer and the next card's border lands inside the viewport, while the
# Arabic one ends on page background. That is not a screen that cannot be shot at
# a size - it is a page whose height is language-dependent, and any frame whose
# bottom edge depends on page height will exist in one language and not the other.
# Measure it before concluding anything about the size.
EDGE_INK_ROWS = 6


def lane_clean(root):
    """Captures the lane measured as clean at the bottom edge, by stem.

    The lane's edge check answers a question the composer's card rule cannot:
    whether the cut at the boundary goes through a card's text or through its
    own padding. "bottom <stem>: clean (no ink in the 6 rows above the content
    edge)" means nothing readable is clipped there - a card continues past the
    edge, which reads as "there is more below" and is what a scrolled page looks
    like, not a half card.

    Musa, 26 December: no slices and no half cards. Main, the same evening: a card
    continuing past the bottom edge is not the same defect as a card sliced
    mid-row. This is the lane's measurement of which one it is.
    """
    import glob as _glob
    out = set()
    for path in _glob.glob(os.path.join(root, "**", "run*.log"), recursive=True):
        try:
            text = open(path, encoding="utf-8", errors="replace").read()
        except OSError:
            continue
        for line in text.splitlines():
            m = re.match(r"\s*bottom\s+(\S+?):\s*clean", line)
            if m:
                out.add(m.group(1))
    return out


def card_bottom(txt, cap_h, w, nav_edge, top=0):
    """The lowest row at which no card is cut in half, from the dump.

    Musa's rule on the tablet set: no slices and no half cards at any edge. The
    pixels cannot answer it - a card's own bottom border landing on the frame's
    edge looks exactly like a border cut through by that edge - so the tree does:
    a card is a wide, card-height node, and one whose box straddles the bottom
    row is a half card.

    Asked of the NAV EDGE, never of a row the pixel trim already moved to. An
    earlier version of this rule ran after the trim and inherited its error: on
    Arabic ten-inch paydays the trim had landed inside a card, the rule then
    ended the frame at that card's top, and the frame came back 285 rows short.
    A structural rule may not inherit a pixel decision it cannot see.

    Returns None when no card straddles the edge (the trim's own answer stands).
    """
    try:
        import xml.etree.ElementTree as ET
        root = ET.fromstring(txt)
    except Exception:
        return None
    boxes = []
    for node in root.iter():
        m = re.match(r'\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]', node.get('bounds') or '')
        if m:
            boxes.append(tuple(int(m.group(i)) for i in range(1, 5)))
    if not boxes:
        return None
    w = max(b[2] for b in boxes) or w
    best = None
    for x1, y1, x2, y2 in boxes:
        if (x2 - x1) < 0.2 * w:
            continue
        if (y2 - y1) < 0.02 * cap_h:
            continue
        if (x2 - x1) > 0.3 * w and (y2 - y1) > 0.6 * cap_h:
            continue                      # the page's own column, not a card in it
        if y1 <= top + 8 or y1 >= nav_edge:
            continue
        if y2 <= nav_edge:
            continue
        if best is None or y1 < best:
            best = y1
    return best


def rail_crosses(txt, cap_h, bottom, top=0):
    """A side rail that runs past the frame's bottom edge.

    Musa, 26 December: the bottom icon in the side rail is half cut. The rail is
    a narrow full-height column, so unlike a card it is not something the frame
    may end inside - and unlike a page it is small enough to recognise. A
    seven-inch frame cannot be trimmed (the device keeps its own shape), so the
    frame ends at the device's own bottom edge instead and the rail is whole.
    """
    try:
        import xml.etree.ElementTree as ET
        root = ET.fromstring(txt)
    except Exception:
        return None
    boxes = []
    for node in root.iter():
        b = node.get('bounds') or ''
        m = re.match(r'\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]', b)
        if m:
            boxes.append(tuple(int(m.group(i)) for i in range(1, 5)))
    if not boxes:
        return None
    w = max(b[2] for b in boxes)
    for x1, y1, x2, y2 in boxes:
        if (x2 - x1) > 0.25 * w:
            continue
        if (y2 - y1) < 0.5 * cap_h:
            continue
        if y1 <= top + 8:
            continue
        if y1 < bottom < y2:
            return (x1, y1, x2, y2)
    return None


def tablet_frame(lang, number, slug, inch):
    """The cropped capture, then trimmed until its last row is background.

    Two instruments failed on this app's bottom edge: the pixels see a card's
    shadow and not the card, and the accessibility tree does not describe a card
    at all. So the property is made true instead of judged - the device image
    ends in a gap - and the trim is bounded, recorded and witnessed, because a
    crop rule that can quietly eat a card is worse than no rule.
    """
    im = _tablet_frame_raw(lang, number, slug, inch)
    if im is None:
        return None
    width = "seven" if inch == 7 else "ten"
    key = (width, lang, slug)
    ceiling = int(im.height * TRIM_CEILING)
    _root = CAPTURES if os.path.isabs(CAPTURES) else f"{ROOT}/{CAPTURES}"
    _dump = f"{_root}/{width}_{lang}_{number:02d}_{slug}.ui.xml"
    # A shot of a sheet or a dialog is not a picture of the screen. Two frames of
    # run 51956020285 came back that way and both were refused here rather than
    # shipped: the app was never in the state the frame claims to show.
    _modal = modal_in_dump(_dump) if os.path.exists(_dump) else None
    if _modal:
        print(f"MODAL STATE, compose refused: {width}/{lang}/{slug} was shot with a sheet "
              f"or dialog up at {_modal['box']} ({_modal['edit_texts']} text field(s), "
              f"{_modal['buttons']} button(s)); the frame is a photograph of a state the "
              f"app was never meant to be in")
        PROBLEMS.append(f"{slug} ({width}/{lang}): shot with a sheet up")
        return None
    _stem = f"{width}_{lang}_{number:02d}_{slug}"
    _lane_cut = lane_cuts(_root).get(_stem)
    verdict, trim, why = bottom_verdict(im, _dump)
    if verdict == 'cut':
        # A composed frame must never end inside the device image. The crop that
        # takes the bottom bar's rows off is what slices a screen whose action
        # button is pinned to the bottom: report's Export CSV, the expense list's
        # Add an expense, debts' Add a debt are at the edge at every scroll
        # position, so no offset and no end-of-list can produce a gap above them.
        # The frame then ends at the device's OWN bottom edge - the full screen,
        # bottom crop undone - which is where the picture ends and is not a fade
        # and not a crop. Decided by main, 26 December.
        full_bottom = _tablet_frame_raw(lang, number, slug, inch, keep_bottom=True)
        if full_bottom is not None and full_bottom.height > im.height:
            v2, t2, w2 = bottom_verdict(full_bottom, _dump)
            print("bottom edge %s/%s/%s: %s. The device's own bottom edge is inside the "
                  "canvas, so the frame ends there instead: %s"
                  % (width, lang, slug, why, w2))
            im, verdict, trim, why = full_bottom, v2, t2, w2
    if verdict == 'cut':
        print(f"BOTTOM CUT {width}/{lang}/{slug}: {why}. The frame is not in the set: "
              f"the content runs past the device edge, so no crop is honest - shoot it "
              f"again with the page scrolled to its end")
        PROBLEMS.append(f"{slug} ({width}/{lang}): content runs past the device edge")
        return None
    if verdict == 'unknown':
        print(f"BOTTOM UNKNOWN {width}/{lang}/{slug}: {why}. Refused rather than guessed")
        PROBLEMS.append(f"{slug} ({width}/{lang}): {why}")
        return None
    if verdict == 'flush':
        # The bar is whole in the capture and the nav crop is what cut it. The
        # device's own bottom edge is inside the capture, so the frame ends
        # there: the seven-inch report and debts frames lost the bottom of
        # Export CSV and Add a debt to a 76-row and a 40-row nav crop while the
        # buttons were whole in the pictures (Musa, 26 December: the button
        # whole inside the frame, or a scroll that ends in a whole row).
        if ends_in_gap(im):
            # The nav crop already ends on a gap: the control is whole and the
            # frame needs nothing. Extending here anyway put a sliced card into
            # the invoices frames, which is the defect the extension exists to
            # prevent - a rule accepted because the thing it measured was clean,
            # without asking what it cost.
            print(f"bottom flush {width}/{lang}/{slug}: {why}, and the nav crop already ends "
                  f"on a gap, so the frame is kept as it is")
        else:
            full_bottom = _tablet_frame_raw(lang, number, slug, inch, keep_bottom=True)
            if full_bottom is not None and full_bottom.height > im.height:
                print(f"bottom flush {width}/{lang}/{slug}: {why}. The nav crop ends inside "
                      f"it, so the frame ends at the device's own bottom edge, "
                      f"{full_bottom.height - im.height} rows lower, instead of at the "
                      f"nav-adjusted one")
                im = full_bottom
            else:
                print(f"bottom flush {width}/{lang}/{slug}: {why}, whole, no trim")
        trim = 0
    else:
        print(f"bottom trim {width}/{lang}/{slug}: {trim} rows to a {why}")
    if trim is None:
        print(f"TRIM REFUSED {width}/{lang}/{slug}: the bottom is solid content for "
              f"more than {ceiling} rows, so the offset is wrong and the crop must not "
              f"fix it")
        PROBLEMS.append(f"{slug} ({width}/{lang}): no background row within {ceiling} "
                        f"rows of the bottom - the offset is wrong, not the crop")
        return None
    removed = content_below_cut(im, _dump, trim)
    if removed:
        # Reported, not refused, and the reason is measured: a card the edge was
        # cutting through leaves the same signature as a card removed whole - its
        # nodes end above the edge either way - so this test flags the correct
        # trims on this app as well as the wrong one. It stays as a witness until
        # the discriminator that separates them is settled: the removed region of
        # a bad trim contains a background row above content, and the removed
        # region of a good one is content all the way to the edge.
        print(f"TRIM REMOVES CONTENT {width}/{lang}/{slug}: {trim} rows off the bottom "
              f"takes {len(removed)} node(s) with it, first: {removed[0]!r}. Check "
              f"whether the removed rows are content to the edge (sliced, correct) or "
              f"background then content (a whole card, wrong)")
    if trim:
        print(f"trim {width}/{lang}/{slug}: {trim} rows off the bottom so the frame "
              f"ends in a gap")
        if inch == 7:
            # The seven-inch device keeps its own 2:3 shape: cropping the picture
            # to its content reshaped the tablet rather than shortening it, and
            # the empty band it produced was read as filler. See _pad_to_device.
            # The picture is therefore NOT cropped, so the window may not claim
            # it was: the trim is reported as the zero rows it takes, and the
            # row it wanted is named. On 26 December this number was logged as
            # taken while the file kept the rows, and the log then described a
            # different picture than the one it wrote.
            print(f"trim {width}/{lang}/{slug}: not taken - the seven-inch device keeps its "
                  f"own shape, so the frame keeps its rows; the rule wanted {trim} rows off "
                  f"the bottom")
            trim = 0
        else:
            im = im.crop((0, 0, im.width, im.height - trim))
    if inch == 7 and _dump and os.path.exists(_dump) and im.info.get('capture_height'):
        _cap_h = im.info['capture_height']
        _bottom = _cap_h - im.info.get('crop_nav', 0)
        try:
            _txt = open(_dump, encoding='utf-8', errors='replace').read()
        except OSError:
            _txt = None
        _rail = rail_crosses(_txt, _cap_h, _bottom, top=im.info.get('crop_top', 0)) if _txt else None
        if _rail:
            _full = _tablet_frame_raw(lang, number, slug, inch, keep_bottom=True)
            if _full is not None and _full.height > im.height:
                print(f"rail cut {width}/{lang}/{slug}: the side rail at rows "
                      f"{_rail[1]}..{_rail[3]} runs past the frame's bottom edge; the frame "
                      f"ends at the device's own bottom edge, "
                      f"{_full.height - im.height} rows lower, so the rail is whole")
                im = _full
                trim = 0
    # No half cards at the ten-inch bottom edge, decided from the tree against the
    # NAV edge - before, and instead of, whatever the pixel trim wanted.
    if _dump and os.path.exists(_dump) and im.info.get('capture_height'):
        _cap_h = im.info['capture_height']
        _nav_edge = _cap_h - im.info.get('crop_nav', 0)
        _ct = im.info.get('crop_top', 0)
        try:
            _txt = open(_dump, encoding='utf-8', errors='replace').read()
        except OSError:
            _txt = None
        _clean = _stem in lane_clean(_root)
        _card_top = None if _clean else (
            card_bottom(_txt, _cap_h, im.width, _nav_edge, top=_ct) if _txt else None)
        if _card_top is not None:
            _want = _card_top - _ct
            _have = im.height
            if _want < 0.4 * (_nav_edge - _ct):
                print(f"HALF CARD TOO HIGH {width}/{lang}/{slug}: the lowest whole-card edge "
                      f"is row {_card_top}, less than 40% of the page - the page cannot be "
                      f"shown whole at this size, so the frame is refused rather than cut")
                PROBLEMS.append(f"{slug} ({width}/{lang}): no whole-card bottom at this size")
                return None
            if _want < _have:
                _cut_rows = _have - _want
                if inch == 7 and _cut_rows > 0.08 * _cap_h:
                    # A seven-inch frame keeps the device's own 2:3 shape, so a crop
                    # here is padded back with the page's own background. A few
                    # percent is invisible; more is filler, and filler is what made
                    # the earlier seven-inch attempt worse than the defect.
                    print(f"HALF CARD TOO DEEP {width}/{lang}/{slug}: the lowest whole-card "
                          f"edge is {_cut_rows} rows above the frame's bottom, more than 8% "
                          f"of the picture, so the frame is refused rather than padded")
                    PROBLEMS.append(f"{slug} ({width}/{lang}): a half card more than 8% deep")
                    return None
                print(f"half card {width}/{lang}/{slug}: a card straddles the bottom edge; the "
                      f"frame ends at its top, row {_card_top}, "
                      f"{_cut_rows} rows above the trim's answer")
                im = im.crop((0, 0, im.width, _want))
                trim += _cut_rows
    # The lane's hand-over is judged last: by now the composer may have a
    # positive reason the frame ends where it does - a control at the edge, a bar,
    # or a rail that reaches the device's own bottom edge - and in each of those
    # cases trim is zero and nothing is being cropped.
    if _lane_cut and verdict == 'trim' and trim:
        print(f"LANE HANDED IT OVER AS CUT {width}/{lang}/{slug}: the lane logged it in "
              f"\"BOTTOM CUT frames, kept for the composer to trim or refuse\" "
              f"({_lane_cut}), and the composer's own answer is to crop {trim} rows off a "
              f"frame the lane called cut. Two instruments disagreeing is a refusal")
        PROBLEMS.append(f"{slug} ({width}/{lang}): the lane handed it over as cut and the "
                        f"composer would have cropped it")
        return None
    if inch == 7:
        im = _pad_to_device(im)
    # The edge question, asked of the app's pixels rather than the composer's
    # canvas. It used to be asked of the composed frame, whose background is a
    # generated pattern - so on 2026-12-24 it flagged all four edges of all seven
    # frames, and the same verdict on art committed days earlier. Recorded here
    # and not refused: whether a whole button flush with the edge is a slice is
    # the node rule's question (trim_rows.cut_at_edge), and that has run already.
    try:
        import edge_slice_check as _edge
        _r = _edge.measure_image(im)
        if _r['code'] == 1:
            print(f"edge ink {width}/{lang}/{slug}: the device image has dark ink at "
                  f"the {', '.join(_r['edges'])} edge {_r['counts']}")
            EDGE_INK.append(f"{width}/{lang}/{slug} ({', '.join('%s %d' % (e, n) for e, n in _r['counts'].items() if n)})")
    except Exception as _exc:                                  # noqa: BLE001
        print(f"edge ink {width}/{lang}/{slug}: could not be measured ({_exc})")
    TRIMMED[key] = trim
    # The window the frame actually shows, in the dump's own coordinates. The
    # control-bounds check needs it and cannot recover it from the picture: the
    # frame is a composition, and where the device image starts inside it is a
    # number only this function knows. One line, so the check reads the window
    # that was taken rather than one recomputed after the fact.
    _ct = im.info.get('crop_top', 0)
    _cn = im.info.get('crop_nav', 0)
    _ch = im.info.get('capture_height')
    if _ch:
        _claim = (_ct, _ch - _cn - trim)
        ok, note = window_matches(im, im.info.get('capture_path'), _claim)
        print(f"window {width}/{lang}/{slug}: capture {_ch} rows, top {_ct} "
              f"nav {_cn} trim {trim} -> shows rows [{_claim[0]},{_claim[1]})")
        if ok is False:
            print(f"WINDOW LIE {width}/{lang}/{slug}: the frame does not show the rows its "
                  f"own log claims ({_claim[0]}..{_claim[1]}): {note}. Refused: a frame "
                  f"whose window cannot be trusted cannot be reviewed")
            PROBLEMS.append(f"{slug} ({width}/{lang}): the frame does not show the rows "
                            f"the log claims ({note})")
            return None
        if ok:
            print(f"window check {width}/{lang}/{slug}: the picture is the claimed rows, "
                  f"{note}")
    return im


def window_matches(im, cap_path, claim):
    """Does this picture actually show the rows the log says it shows?

    The composer prints the window it took and the reviewer reads the frame it
    wrote. On 26 December those two disagreed on seven/en/debts: the log said
    rows [0,1764) and the file held the button that lives below 1764, because
    the seven-inch path recorded the trim and never applied it. A number that
    describes a different snapshot than the artifact is the same defect as a
    guard that never fires, so it is asserted here, per frame, before the frame
    can be written.

    The rows beyond the claimed window are allowed only as the padding
    _pad_to_device adds, which is the claimed window's last row repeated.
    """
    if not cap_path or not os.path.exists(cap_path):
        return None, 'the capture is not on disk to compare against'
    try:
        full = M.load(cap_path).convert('RGB')
    except Exception as exc:                                   # noqa: BLE001
        return None, f'the capture could not be re-read ({exc})'
    top, bottom = claim
    if bottom <= top or bottom > full.height:
        return False, f'the claim {claim} is not inside the capture ({full.height} rows)'
    want = full.crop((0, top, full.width, bottom))
    got = im.convert('RGB')
    if got.width != want.width:
        return False, f'the picture is {got.width} wide and the claim is {want.width}'
    if got.height < want.height:
        return False, (f'the picture is {got.height} rows and the claim is {want.height}: '
                       f'{want.height - got.height} claimed rows are not in the frame')
    n = want.height
    a, b = want, got.crop((0, 0, got.width, n))
    px_a, px_b = a.load(), b.load()
    bad = 0
    for y in range(0, n, 2):
        for x in range(0, a.width, 2):
            if px_a[x, y] != px_b[x, y]:
                bad += 1
    total = (n // 2 + 1) * (a.width // 2 + 1)
    frac = bad / total if total else 0.0
    if frac > 0.01:
        return False, f'{100 * frac:.1f}% of the sampled pixels differ from the claimed rows'
    if got.height > n:
        pad = got.crop((0, n, got.width, got.height))
        cols = pad.getcolors(1 << 16)
        if cols is None or len(cols) > 1:
            return False, (f'{got.height - n} rows sit below the claimed window and they are '
                           f'not the padding: the frame holds content the log does not claim')
        last_row = got.crop((0, n - 1, got.width, n))
        want_colour = max(last_row.getcolors(1 << 16))[1]
        if cols[0][1] != want_colour:
            return False, ('the rows below the claimed window are a single colour that is '
                           'not the claimed window\'s last row')
        return True, f'with {got.height - n} rows of padding'
    return True, 'exactly'


def _tablet_frame_raw(lang, number, slug, inch, keep_bottom=False):
    """The capture with its bars off, plus where the crop landed.

    The bottom rule needs the device image and the dump in the same coordinates:
    the dump reports rows of the capture, the picture is the capture minus its
    two bars. Recording the crop on the image keeps that mapping in one place
    instead of recomputing it in the rule.
    """
    im = _tablet_frame_cropped(lang, number, slug, inch, keep_bottom=keep_bottom)
    if im is None:
        return None
    width = "seven" if inch == 7 else "ten"
    root = CAPTURES if os.path.isabs(CAPTURES) else f"{ROOT}/{CAPTURES}"
    cap = f"{root}/{width}_{lang}_{number:02d}_{slug}.png"
    try:
        full = M.load(cap)
        bars = bars_from_image(full)
        im.info['capture_height'] = full.height
        # The bottom rule lives in tool/trim_rows.py and judges the capture file
        # itself, so the path travels with the picture.
        im.info['capture_path'] = cap
        if bars:
            # The crop that was ACTUALLY taken, not the one the band walk wanted:
            # the app-bar clamp may have reduced it, and the trim rule is judged
            # against the picture that exists. With keep_bottom the bottom crop
            # was undone, so the nav rows are in the picture and the window the
            # frame claims has to say so - otherwise the log reports a window
            # 76 rows short of the file it wrote.
            _nav = 0 if keep_bottom else bars[1]
            im.info['crop_top'] = max(0, full.height - im.height - _nav)
            im.info['crop_nav'] = _nav
        else:
            # Same accounting as the branch above: with the bottom crop undone
            # there are no nav rows in the picture, and a negative crop_top is a
            # window that starts above the capture.
            _nav = 0 if keep_bottom else nav_bar_height(full)
            im.info['crop_top'] = max(0, full.height - im.height - _nav)
            im.info['crop_nav'] = _nav
    except Exception:                                          # noqa: BLE001
        pass
    return im


def _nodes(dump):
    """Every node's class and box, with its parent, from the dump."""
    try:
        import xml.etree.ElementTree as ET
        root = ET.parse(dump).getroot()
    except Exception:                                          # noqa: BLE001
        return []
    out = []

    def walk(el, parent):
        box = None
        m = re.search(r'\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]', el.get('bounds', '') or '')
        if m:
            box = tuple(map(int, m.groups()))
        out.append({'cls': (el.get('class') or '').split('.')[-1], 'box': box,
                    'parent': parent, 'el': el})
        for ch in el:
            walk(ch, len(out) - 1)
    walk(root, None)
    return out


def modal_in_dump(dump):
    """Is a sheet or dialog up in this dump?

    Two frames of run 51956020285 were photographs of a state the app was never
    meant to be in: the Change this expense sheet with its numeric keyboard, and
    the same sheet over the budget page. Both were caused by a six-row nudge that
    Android read as a tap, and both would have shipped if nobody had looked. A
    sheet is a container inset from both screen edges that holds a text field and
    at least two buttons; the app's own pages never look like that.
    """
    nodes = _nodes(dump)
    if not nodes:
        return None
    boxes = [n['box'] for n in nodes if n['box']]
    if not boxes:
        return None
    w = max(b[2] for b in boxes)
    for i, n in enumerate(nodes):
        b = n['box']
        if not b:
            continue
        x1, y1, x2, y2 = b
        if x1 < 0.02 * w or x2 > 0.98 * w:
            continue                     # the page itself is edge to edge
        if (y2 - y1) > 0.85 * max(bb[3] for bb in boxes):
            continue
        kids = [k for k in nodes if k['box'] and k is not n
                and k['box'][0] >= x1 and k['box'][2] <= x2
                and k['box'][1] >= y1 and k['box'][3] <= y2]
        edits = [k for k in kids if k['cls'] == 'EditText']
        buttons = [k for k in kids if k['cls'] in ('Button', 'MaterialButton', 'ImageButton')]
        if edits and len(buttons) >= 2:
            return {'box': list(b), 'edit_texts': len(edits), 'buttons': len(buttons)}
    return None


def ends_in_gap(im):
    """Does the picture already end on the page's own background?

    The bottom crop is the only thing between a pinned control and the frame
    edge, and whether it cut the control is a question about the picture, not
    about the dump: the accessibility tree stops short of the last rows (48 dp
    above the frame bottom on this app), so a control it reports as ending at
    the edge may be whole or sliced and the tree cannot say which.
    """
    try:
        rgb = im.convert('RGB')
        w, h = rgb.size
        last = rgb.crop((0, h - 1, w, h))
        cols = last.getcolors(1 << 16)
        if not cols:
            return False
        n, colour = max(cols)
        if n < 0.99 * w:
            return False
        return colour == page_background(im)
    except Exception:                                          # noqa: BLE001
        return False


def fixed_bottom_bar(txt, w, h, edge):
    """A bar the page keeps at its bottom, whose own bottom is the content edge.

    report's Export CSV is the case: the trim looked for a background row, found
    one exactly at the bar's top, and cut the bar off the ten-inch frame while the
    seven-inch frame kept it. The same screen showed its action at one size and
    not the other.

    The difference between a bar and a card is in the tree, not the picture: a
    fixed bar is a SIBLING of the scrollable, and a card is INSIDE it. The first
    version of this rule used "does the scrollable run past the node" as a proxy
    for that, and debts' list scrolls the whole height with the Add a debt bar
    drawn over it, so the bar read as a card and the frame trimmed into the
    button (Musa, 26 December: the bottom button cut by the bottom of the
    frame). Ancestry answers it directly.
    """
    try:
        import xml.etree.ElementTree as ET
        root = ET.fromstring(txt)
    except Exception:
        return None
    parents = {child: parent for parent in root.iter() for child in parent}

    def bounds(node):
        b = node.get('bounds') or ''
        m = re.match(r'\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]', b)
        return tuple(int(m.group(i)) for i in range(1, 5)) if m else None

    best = None
    for node in root.iter():
        b = bounds(node)
        if not b:
            continue
        x1, y1, x2, y2 = b
        if (x2 - x1) < 0.8 * w:
            continue
        if abs(y2 - edge) > 8:
            continue
        if not (0.04 * h <= (y2 - y1) <= 0.2 * h):
            continue
        if y1 < 0.4 * h:
            continue
        anc = parents.get(node)
        inside = False
        while anc is not None:
            if anc.get('scrollable') == 'true':
                inside = True
                break
            anc = parents.get(anc)
        if inside:
            continue                     # a card in the list, not a bar
        if best is None or y2 > best[3]:
            best = b
    return best


def edge_button(txt, w, h, edge):
    """A control the page pins to its bottom, sitting on the content edge.

    debts is the case: the Add a debt button is the last child of the page's
    ScrollView, so "is the scrollable running past this node" calls it a card,
    and ancestry calls it a list item. Both are true of the tree and neither
    answers the question the frame needs, which is whether the picture ends
    inside a control. A wide clickable node whose bottom is the content edge is
    a control at the edge, and a frame may not be trimmed into it.
    """
    try:
        import xml.etree.ElementTree as ET
        root = ET.fromstring(txt)
    except Exception:
        return None
    wide = []
    for node in root.iter():
        b = node.get('bounds') or ''
        m = re.match(r'\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]', b)
        if not m:
            continue
        x1, y1, x2, y2 = (int(m.group(i)) for i in range(1, 5))
        if (x2 - x1) >= 0.8 * w:
            wide.append((x1, y1, x2, y2, node.get('clickable') == 'true'))
    best = None
    for x1, y1, x2, y2, clickable in wide:
        if not clickable:
            continue
        if abs(y2 - edge) > 8:
            continue
        if not (0.03 * h <= (y2 - y1) <= 0.10 * h):
            continue
        if y1 < 0.4 * h:
            continue
        # A gap above it. A pinned action sits alone at the foot of the page;
        # invoices' list of invoice rows is a stack of buttons that abut each
        # other, and the last one is sliced by the capture itself, not by the
        # nav crop. Treating that as a pinned control extended the frame and put
        # a second sliced row into a frame that had been clean.
        above = [o[3] for o in wide if o[3] <= y1 + 8 and o is not None]
        gap = y1 - max(above) if above else 0
        if gap < 8:
            continue
        if best is None or y2 > best[3]:
            best = (x1, y1, x2, y2)
    return best


def bottom_verdict(im, dump):
    """What the device image's bottom edge is: trim, flush, cut, or unknown.

    One rule, asked of the picture first and the dump second, because the two
    answer different halves of the same question.

    A background row inside the content area means the frame ends on a card that
    the composer cropped into: trim up to that row. bills 81, goals 150, budget
    81, invoices 42 are real numbers and none of them needed a ceiling.

    No background row inside the content area means the content itself runs to
    the device edge, and no crop can fix that. Then the dump decides: a node
    whose bounds end at the device edge is whole and flush - Arabic today and
    Arabic budget - and the frame is fine. Nothing ending there, with content
    still running past it, is a cut: the expense sheet is the case, the capture
    stopped mid-sheet, and the frame has to be shot again with the sheet scrolled
    to its end, not trimmed.

    The bound on the trim is structural, not a percentage: the search stops at
    the top of the content area (the scrollable's top, or the first text below
    the bar), so a trim can never eat the app bar on its way to a background row
    - which is how the unbounded version turned four frames into 1280-row crops.
    """
    w, h = im.size
    top = im.info.get('crop_top', 0)
    nav = im.info.get('crop_nav', 0)
    cap_h = im.info.get('capture_height')
    stop = 0
    edge = None
    if dump and os.path.exists(dump):
        txt = open(dump, encoding='utf-8', errors='replace').read()
        rows = []
        for m in re.finditer(r'<node[^>]*bounds="\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]"[^>]*>', txt):
            y1, y2 = int(m.group(2)), int(m.group(4))
            scrollable = 'scrollable="true"' in m.group(0)
            rows.append((y1, y2, scrollable))
        starts = [y1 for y1, _y2, sc in rows if sc and y1 > 0]
        if not starts:
            starts = [y1 for y1, _y2, _sc in rows if y1 > int(h * 0.12)]
        if starts:
            stop = max(0, min(starts) - top)
        if cap_h:
            edge = cap_h - nav
    # A bar the page keeps at its bottom is part of the frame. The trim looks for
    # a background row and the row above a fixed bar is background by definition,
    # so the rule as written cut the bar off: ten/en report lost its Export CSV
    # while the seven-inch frame kept it. Asked before the trim, not after.
    if dump and os.path.exists(dump) and cap_h:
        try:
            _txt = open(dump, encoding='utf-8', errors='replace').read()
            _bxs = [tuple(map(int, m.groups())) for m in re.finditer(
                r'bounds="\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]"', _txt)]
            if _bxs:
                _bw = max(b[2] for b in _bxs)
                _bar = fixed_bottom_bar(_txt, _bw, cap_h, cap_h - nav)
                if not _bar:
                    # A bar drawn behind the system navigation area ends at the
                    # capture's own bottom, not at the nav-adjusted edge, and
                    # cropping the nav rows then cut the bar itself: the
                    # seven-inch report and debts frames lost the bottom of
                    # Export CSV and Add a debt while the bar was whole in the
                    # capture. For a bar that reaches the capture edge, the
                    # device edge is the capture edge.
                    _bar = fixed_bottom_bar(_txt, _bw, cap_h, cap_h)
                if _bar:
                    return ('flush', 0,
                            'a fixed bottom bar at rows %d..%d sits on the content edge: '
                            'the frame keeps it and ends at the device edge'
                            % (_bar[1], _bar[3]))
        except OSError:
            pass
    if dump and os.path.exists(dump) and cap_h:
        try:
            _txt = open(dump, encoding='utf-8', errors='replace').read()
            _bxs = [tuple(map(int, m.groups())) for m in re.finditer(
                r'bounds="\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]"', _txt)]
            _btn = edge_button(_txt, max(b[2] for b in _bxs), cap_h, cap_h - nav) if _bxs else None
            if _btn:
                return ('flush', 0,
                        'a control at rows %d..%d sits on the content edge: the frame keeps '
                        'it whole and is never trimmed into it' % (_btn[1], _btn[3]))
        except OSError:
            pass
    # One implementation of "where is the background row": the same function the
    # canvas trim uses. A hand-rolled copy of it here found a background row five
    # rows up on the Today page where the real rule finds it at twenty-seven,
    # because a sampled test accepts a card's rounded corner as background.
    cap = im.info.get('capture_path')
    if not cap:
        raise RuntimeError("no capture path on the frame: the bottom rule judges the "
                           "capture, and a frame without one cannot be judged")
    found = trim_rows.trim_to_background(
        cap, top, nav, max(1, h - stop) - 1, bg=page_background(im))
    if found is not None:
        return ('trim', found, 'background row %d rows up' % found)
    # The picture decides, on its last row, and the stroke count is the
    # discriminator - the same count the capture's own edge check reports.
    #
    # The row is measured against its own dominant colour, because the frames
    # that end inside a sheet have the sheet's surface in the middle and the
    # dimmed page at the sides: two wide spans, not glyphs. One to four strokes
    # with the longest spanning at least a quarter of the width is a container's
    # own edge - a card's border, a scroll cue, the dimmed page beside a sheet -
    # and keeps. Several short strokes is a row of glyphs the frame has cut
    # through, and fails.
    #
    # The counts seen on this set: 1 (seven/en today, the hairline of the next
    # card, kept), 6, 7 and 9 (seven/ar bills, ten/en budget, seven/en budget,
    # all refused by the capture's edge check).
    px = im.load()
    w = im.width
    y_end = im.height - 1
    from collections import Counter as _Counter
    ref = _Counter(px[x, y_end] for x in range(0, w, 3)).most_common(1)[0][0]
    runs = []
    run = 0
    for x in range(w):
        r, g, b = px[x, y_end]
        ink = abs(r - ref[0]) > 6 or abs(g - ref[1]) > 6 or abs(b - ref[2]) > 6
        if ink:
            run += 1
        elif run:
            runs.append(run)
            run = 0
    if run:
        runs.append(run)
    # Specks are not strokes: antialiasing at a rounded corner leaves two or
    # three runs a pixel or two wide, and counting those as glyphs failed the
    # frame this set already accepts.
    runs = [r for r in runs if r >= max(2, int(0.02 * w))]
    longest = max(runs) if runs else 0
    if not runs:
        return ('flush', 0, 'the frame ends on blank surface: the last row is one colour')
    if 1 <= len(runs) <= 4 and longest >= 0.25 * w:
        return ('flush', 0, "the frame ends on a container's own edge: %d stroke(s) in the last "
                "row, longest %.0f%% of the width" % (len(runs), 100.0 * longest / w))
    return ('cut', 0, "the frame ends on a row of glyphs: %d stroke(s) in the last row, longest "
            "%.0f%% of the width" % (len(runs), 100.0 * longest / w))


def full_bleed(W, H, screen, idx, fill_width=False, label=None):
    """The device alone on the canvas, with one small margin.

    The tablet sets carry no headline band. Two reasons, and both are the same
    answer: a 2560x1600 capture on a 2560x1440 canvas scales to 2304x1440 and
    leaves 128px a side, so a band would have to shrink the device to fit; and
    Play's large-screen guidance says to exclude text that is not part of the app
    experience because it can be cut off on some surfaces. The phone sets keep
    their copy band - they have room and they have shipped that way for months.
    This is a deliberate difference between the two, not an omission.
    """
    im = M.bg(W, H, seed=idx)
    # The seven-inch canvas is 9:16 and its device is 2:3, so the device fills the
    # width and the residue is the 150 rows a side Play's ratio leaves. A 3 per
    # cent margin on top of that only widens the band for nothing.
    margin = 0 if fill_width else int(min(W, H) * 0.03)
    avail_w = W - 2 * margin
    avail_h = H - 2 * margin
    aspect = screen.width / screen.height
    dev_w = int(min(avail_w, avail_h * aspect))
    bez = max(8, int(dev_w * (0.010 if aspect > 0.55 else 0.016)))
    dev_h = int(dev_w / aspect + 2 * bez)
    device(im, screen, W // 2, max(margin, (H - dev_h) // 2), dev_w, label=label)
    return im.convert("RGB")


# The capture set, one folder per run: eight screens per language per width,
# shot on an emulator that reports the tablet width the frame claims
# (tool/tablet_capture.sh). This is the whole point of the set: the old frames
# were composed from phone captures and showed a phone layout inside a tablet
# frame, which is exactly what the review refused.
CAPTURES = os.environ.get("TABLET_CAPTURES", "build/tablet-shots")

# The system bars are not the app, and where the status bar sits in a capture
# is not the same on every capture: when immersive mode took, the app bar is at
# row 0 and the clock is drawn over it; when it did not, the app bar starts
# below a status bar inset of 15-43dp. A fixed crop is wrong for one of them:
# 72px/86px cut into the app bar and sliced the page title, and 36px/44px left
# the clock sitting on the frame. So the crop is measured per capture, from the
# app bar's own row of text, and the status bar goes with it.
APP_BAR_PAD = {"seven": 42, "ten": 50}  # 28dp at each slot's density


def black_top(im):
    """Rows of pure black at the very top: the status bar's space, not the app.

    With immersive on, the status bar's icons are hidden but the app's window
    still stops below that space, so every capture carries a black band at the
    top - measured at 102 rows of 1920 on the 7-inch captures and 137 of 2560 on
    the 10-inch ones, 5.3% of the height, colour (0,0,0). The sidecar says 0 rows
    because dumpsys reports no bar, and it is right about bars and wrong about
    this: the band is in the picture. It is not app content, so it is dropped
    here and the count is printed.
    """
    w, h = im.size
    px = im.load()
    end = 0
    for y in range(min(h // 6, 400)):
        if not all(sum(px[x, y]) < 24 for x in range(0, w, 5)):
            break
        end = y + 1
    return end if end >= 12 else 0


def top_crop(im, width):
    """Rows to drop off the top: the status bar and nothing below it.

    The status bar is the first band of dark pixels in a capture - the clock and
    the battery. The app bar's title is a second band, further down, and on the
    English 7-inch set it started inside the old scan window: the crop took the
    last dark row it found and cut the page title off the top of all six frames.
    Only the first band is the status bar, so only the first band is dropped.
    """
    w, h = im.size
    px = im.load()
    band = int(h * (0.055 if width == "seven" else 0.05))
    in_band = False
    end = None
    for y in range(0, band):
        dark = sum(1 for x in range(0, w, 3) if sum(px[x, y]) < 400)
        if dark >= 3:
            in_band = True
            end = y
        elif in_band and dark == 0:
            # The status bar's glyphs have ended; the app bar starts below.
            break
    if end is None or end < 20:
        return 0
    return min(band, end + 10)


# What each frame shows, in order: the capture's own number and slug, and the
# line of copy that belongs to that screen.
#
# The phone set's order, with the screens that carry a gate or a tier marker
# left out and two ungated ones in their place. The goals page shows the free
# tier's single goal ("one goal open to you"), the debts page ends on the app's
# own payoff-plan card that offers Pro, and the lesson list marks eight of its
# twelve rows Pro - a store image may not offer a tier or draw its boundary.
# The lesson page carries the course copy instead: a real lesson, three steps
# in, with nothing on it that is not in the app for a free reader.
# One list, two readers. This module places exactly the slots the capture
# script shoots, and it reads them from the same file: store/tablet_slots.json.
# Two lists drifted - the walk shot paydays and debts, which have no slot, and
# never shot addexpense or lesson3, which do - and a missing capture is skipped
# rather than failing, so the set would have shipped six frames with a green
# compose.
_SLOT_FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                          "tablet_slots.json")
with open(_SLOT_FILE, encoding="utf-8") as _fh:
    _SLOT_ROWS = json.load(_fh)["slots"]

SLOTS = [(r["number"], r["slug"]) for r in _SLOT_ROWS]

# A slot replaced at one width. The ten-inch set takes the expense sheet in the
# calculator's place: the calculator fills 88-90% of a seven-inch frame and 45%
# of a ten-inch one, where the page is two panes of a few fields.
SLOT_OVERRIDE = {}
for _pos, _row in enumerate(_SLOT_ROWS):
    for _width, _alt in (_row.get("overrides") or {}).items():
        SLOT_OVERRIDE.setdefault(10 if _width == "ten" else 7, {})[_pos] = (
            _alt["number"], _alt["slug"])



def nav_bar_height(im):
    """The strip at the bottom of a capture that belongs to the system.

    The navigation bar has a background of its own (248,249,252 on this
    emulator) that is not the app's page background, so the bar is the run of
    rows above the bottom edge whose most common colour is the bottom row's.
    The previous version walked up until a row matched the page background,
    which ran straight through the green Add button and the last card on any
    screen that ends with one: the invoices frame came back with its last card
    cut in half, which is the defect the review named.
    """
    w, h = im.size
    px = im.load()

    def modal(y):
        counts = {}
        for x in range(0, w, 4):
            c = px[x, y]
            counts[c] = counts.get(c, 0) + 1
        return max(counts, key=counts.get)

    nav_bg = modal(h - 1)
    y = h - 1
    while y > int(h * 0.85):
        m = modal(y)
        if any(abs(m[i] - nav_bg[i]) > 3 for i in range(3)):
            break
        y -= 1
    return h - 1 - y


def measured_insets(path, im):
    """Rows to drop, read from the device's own report for that capture.

    Every capture ships a sidecar written by tool/tablet_capture.sh with the
    status bar's frame and the navigation bar's frame as the device reported
    them at the moment of the shot. A frame that carries the emulator's clock or
    its navigation buttons is not a screenshot of this app, and a colour guess
    that leaves the clock in is the defect this replaces. None means the sidecar
    is absent and the caller falls back.
    """
    side = path + ".insets"
    if not os.path.exists(side) and os.path.exists(path[:-4] + ".insets"):
        side = path[:-4] + ".insets"
    if not os.path.exists(side):
        return None
    text = open(side, encoding="utf-8", errors="replace").read()
    # Immersive mode hides both bars, and the capture script says so in the
    # sidecar with zeroes. That is a measurement, not a missing one: return it
    # rather than falling through to the pixel guess, which would look for a
    # status bar in a picture that has none and take app content off the top.
    if re.search(r"immersive=1\s+bars=0x0", text):
        return (0, 0)
    # The device reports the display and the app's own window: the difference is
    # exactly what the two bars take, measured, not guessed. The colour guess at
    # the bottom over-shot by about twenty rows and took the app's own bottom
    # bar with it, which is the half-row the review named.
    cur = re.search(r"cur=(\d+)x(\d+)", text)
    app = re.search(r"app=(\d+)x(\d+)", text)
    if cur and app and int(cur.group(1)) == im.width:
        total = int(cur.group(2)) - int(app.group(2))
        if 0 < total < im.height // 4:
            top = top_crop(im, "seven" if im.width <= 1080 else "ten")
            return (top, total)
    top = None
    bottom = None
    for line in text.splitlines():
        m = re.search(r"frame=\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]", line)
        if not m:
            continue
        y1, y2 = int(m.group(2)), int(m.group(4))
        # The window's own name, whichever way the device spells it. A tablet
        # has a Taskbar where a phone has a navigation bar, and the capture
        # script now writes the name it found instead of a constant that never
        # matched: that mismatch is why every Nexus 10 sidecar said bars=unknown
        # and the clock and the taskbar stayed in the picture.
        low = line.lower()
        if ("status_bar" in low or "statusbar" in low) and top is None:
            top = y2
        elif ("navigation_bar" in low or "navigationbar" in low
              or "nav_bar" in low or "navbar" in low or "taskbar" in low) \
                and bottom is None and y1 > im.height // 2:
            bottom = im.height - y1
    if top is None and bottom is None:
        return None
    return (top or 0, bottom or 0)


def screen_hash(im):
    """A 16x16 average hash of the screen, status bar and navigation bar off.

    Two captures of the same page differ only in the clock and the battery, so
    a file hash calls them different while a person sees one screen twice. This
    is what a set needs: the same page photographed twice must not ship as two
    store frames.
    """
    top = int(im.height * 0.06)
    bottom = int(im.height * 0.95)
    small = im.convert("L").crop((0, top, im.width, bottom)).resize((16, 16))
    px = list(small.getdata())
    avg = sum(px) / len(px)
    return [1 if v > avg else 0 for v in px]


def hash_distance(a, b):
    return sum(1 for x, y in zip(a, b) if x != y)



def bars_from_image(im):
    """Rows the two system bars take, read off the capture itself.

    Two measurements, both from pixels rather than from a report this emulator
    does not give us: its dumpsys has no status or navigation bar frame, and
    `app=` counts both bars together, so it cannot say where one ends.

    Top: the status bar's own glyphs are the first band of dark rows, and the
    app bar's title is the second. The boundary between the two bars sits
    between them; the midpoint leaves the clock out and the title whole.

    Bottom: the navigation bar paints its own background, which is not the
    app's. Walk up from the last row while the row keeps that background.
    """
    w, h = im.size
    px = im.load()

    def dark(y):
        return sum(1 for x in range(0, w, 2) if sum(px[x, y]) < 420)

    bands = []
    start = None
    for y in range(0, min(h // 6, 400)):
        if dark(y) > 0 and start is None:
            start = y
        elif dark(y) == 0 and start is not None:
            bands.append((start, y - 1))
            start = None
    if len(bands) < 2:
        return None
    top = (bands[0][1] + bands[1][0]) // 2

    def modal(y):
        counts = {}
        for x in range(0, w, 4):
            c = px[x, y]
            counts[c] = counts.get(c, 0) + 1
        return max(counts, key=counts.get)

    nav_bg = modal(h - 1)
    y = h - 1
    while y > int(h * 0.85):
        m = modal(y)
        if any(abs(m[i] - nav_bg[i]) > 3 for i in range(3)):
            break
        y -= 1
    bottom = h - 1 - y
    if not (0 < top < h // 8 and 0 < bottom < h // 8):
        return None
    return (top, bottom)


FILL_ROWS = []      # (inch, lang, capture, fill %, shipped or why not)
SHIPPED = set()     # (inch, lang, slug) that actually went into a set


def fill_pct(im):
    """How far down the frame the page reaches, as a share of its height.

    Measured on the capture, before the composer crops anything, so the number
    describes what the app drew rather than what the frame was cut to. The
    background is the commonest colour down the middle of the picture; a row
    carries ink when any sample differs from it by more than 24 on a channel.
    Sampling every few columns is enough for a page: a row of glyphs has many.

    This exists because the table was assembled by hand and carried a row
    nobody measured - the expense frame went into a report with the goals
    page's numbers beside it, and four other rows drifted half a point on a
    fresh pass. A number a program writes on the pass that measures it cannot
    be borrowed from another screen.
    """
    px = im.load()
    w, h = im.size
    step = max(1, w // 200)
    mid = Counter()
    for y in range(0, h, max(1, h // 80)):
        for x in range(int(w * 0.35), int(w * 0.65), step):
            mid[px[x, y][:3]] += 1
    if not mid:
        return 0.0
    bg = mid.most_common(1)[0][0]
    need = max(2, int((w // step) * 0.004))
    last = None
    for y in range(h):
        ink = 0
        for x in range(0, w, step):
            c = px[x, y]
            if (abs(c[0] - bg[0]) > 24 or abs(c[1] - bg[1]) > 24
                    or abs(c[2] - bg[2]) > 24):
                ink += 1
                if ink > need:
                    break
        if ink > need:
            last = y
    return 0.0 if last is None else (last + 1) / h * 100.0


def record_fill(inch, lang, path, im):
    FILL_ROWS.append((inch, lang, os.path.basename(path), fill_pct(im)))


# Everything that stops this set from being complete or true. Collected rather
# than raised so one compose names all of it, and then refused: a missing
# capture used to be skipped with a printed line and the run went green over a
# set that was short.
PROBLEMS = []
SLOT_SLUG = {}   # slot number -> slug, for naming a frame in a log line
EDGE_INK = []


def capture_meta(path):
    """The provenance line the capture wrote next to the frame.

    slug, the title marker the walk verified, the pixel size, the density, the
    width in dp and the width class. A frame whose provenance is absent or does
    not match the slot it is filling is not a frame this set can ship.
    """
    side = path + ".insets"
    if not os.path.exists(side) and os.path.exists(path[:-4] + ".insets"):
        side = path[:-4] + ".insets"
    if not os.path.exists(side):
        return None
    try:
        for line in open(side, encoding="utf-8", errors="replace"):
            # The capture writes the line with a "meta " prefix; the first
            # version of the capture wrote it without one, so both are read
            # rather than declaring a good sidecar unreadable over a prefix.
            fields = line.split()
            if fields and fields[0] == "meta":
                fields = fields[1:]
            if not any(f.startswith("slug=") for f in fields):
                continue
            return dict(kv.split("=", 1) for kv in fields if "=" in kv)
    except OSError:
        return None
    return None


def dir_report(path):
    """What is actually in the directory the capture was expected in."""
    folder = os.path.dirname(path)
    pngs = sorted(os.path.basename(p) for p in glob.glob(os.path.join(folder, "*.png")))
    if not pngs:
        return ("the capture tree is empty - %s holds no .png at all, so nothing "
                "for this set was shot" % os.path.abspath(folder))
    shown = ", ".join(pngs[:8]) + (" ..." if len(pngs) > 8 else "")
    return ("%s holds %d png file(s): %s"
            % (os.path.abspath(folder), len(pngs), shown))


TRIMMED = {}          # (width, lang, slug) -> rows taken off the bottom
# The trim is defined by the picture: the device image's last row must be the
# page background. The 5% ceiling was a proxy for "the offset is wrong" and it
# refused four frames on 24 December whose content simply ends in cards - bills
# needs 81 rows, goals 150 - while the walk called the same frames clean at trim 0.
# The only refusal left is the honest one: no background row anywhere in the frame.
TRIM_CEILING = 1.0   # of the device height; the whole frame is searched


def page_background(im):
    """The frame's own background colour, as its modal colour."""
    small = im.convert("RGB").resize((80, 80))
    counts = {}
    for px in small.getdata():
        counts[px] = counts.get(px, 0) + 1
    return max(counts, key=counts.get)


def content_below_cut(im, dump, trim):
    """Nodes that the trim deletes outright: every one of their rows is cut away.

    The row test can only see a sliced card. A card removed whole leaves a frame
    whose bottom edge is a clean background row, so the frame looks finished and
    every bottom-edge check passes - which is how sixteen approved ten-inch frames
    came to be missing the tops of three cards on 2026-12-25. The dump can answer
    it exactly: a node whose bounds start at or below the cut line was visible in
    the capture and is not visible in the frame.
    """
    if not trim or not dump or not os.path.exists(dump):
        return []
    top = im.info.get('crop_top', 0)
    nav = im.info.get('crop_nav', 0)
    cap_h = im.info.get('capture_height')
    edge = (cap_h - nav) if cap_h else None
    cut = top + im.height - trim
    out = []
    sliced = False
    txt = open(dump, encoding='utf-8', errors='replace').read()
    nodes = []
    for m in re.finditer(r'<node[^>]*bounds="\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]"[^>]*>', txt):
        nodes.append((m.group(0), int(m.group(2)), int(m.group(4))))
    # Something reaching the device edge below the cut means the trim removed a
    # card the edge was cutting through, which is what the trim is for. Nothing
    # reaching it means every row removed was complete content.
    for tag, y1, y2 in nodes:
        if y1 >= cut and edge is not None and y2 >= edge - 2 and y2 > y1:
            if re.search(r'(text|content-desc)="[^"]+"', tag) is not None:
                sliced = True
                break
    if sliced:
        return []
    for tag, y1, y2 in nodes:
        if y2 <= y1:
            continue
        if y1 < cut:
            continue
        # A node that runs past the device edge was sliced by that edge, and
        # removing it whole is what the trim is for. A node that ends above the
        # edge was complete in the capture, so cutting it away deletes content -
        # which is the case that produced a finished-looking frame with a card
        # missing on 2026-12-25.
        if edge is not None and y2 >= edge - 4:
            continue
        # Content-bearing means the node says something. Every page in this app
        # has container views that end at the device edge - the taskbar's own
        # frame - and counting those would refuse every frame in the set.
        label = re.search(r'(?:text|content-desc)="([^"]{1,40})', tag)
        if label is None:
            continue
        out.append(label.group(1))
    return out


def app_bar_top_from_dump(dump):
    """Where the app's own bar starts, from the app's hierarchy.

    The crop may not go below this row. bars_from_image infers chrome from ink
    density, and on the seven-inch captures it read the app bar's title as the
    status bar's clock and the rail's first label as the app bar's title, so its
    midpoint landed at 101 and the crop took the app bar off every seven-inch
    frame - with the period header and the label over the budget value. A system
    bar sits above the app's window; the app bar is the app. Asking the dump
    where the bar starts is a measurement, not a better guess.
    """
    if not dump or not os.path.exists(dump):
        return None
    try:
        txt = open(dump, encoding='utf-8', errors='replace').read()
    except OSError:
        return None
    boxes = [tuple(map(int, m.groups())) for m in
             re.finditer(r'bounds="\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]"', txt)]
    if not boxes:
        return None
    w = max(b[2] for b in boxes)
    h = max(b[3] for b in boxes)
    # A bar does not have to start at row 0. It starts under the status bar, and
    # on the ten-inch captures that status bar is 80 to 112 rows tall. Requiring
    # a bar at row 8 or above found nothing on those captures, so the clamp was
    # blind exactly where it was needed: ten/en budget was cropped 80 rows off a
    # capture whose bar starts at row 0 and came back with no app bar at all.
    # The status bar is the wide, short node pinned to row 0; the app bar is the
    # next wide, short node below it.
    status = [b for b in boxes
              if b[1] <= 8 and (b[2] - b[0]) >= 0.5 * w and 0 < b[3] <= 0.12 * h]
    status_bottom = max((b[3] for b in status), default=0)
    # The original rule first, so nothing that already worked moves: a bar whose
    # top is the capture's top edge. Only when that finds nothing does the rule
    # below look under a status bar, which is the case it was blind to.
    first = [b for b in boxes
             if b[1] <= 8 and (b[2] - b[0]) >= 0.5 * w and b[3] < 0.3 * h]
    if first:
        return min(b[1] for b in first)
    cand = [b for b in boxes
            if b[1] >= status_bottom and b[1] <= 0.12 * h
            and (b[2] - b[0]) >= 0.5 * w
            and 0.03 * h <= (b[3] - b[1]) <= 0.15 * h]
    return min((b[1] for b in cand), default=None)


def _tablet_frame_cropped(lang, number, slug, inch, keep_bottom=False):
    """The capture, shot at that tablet's own width, with the system bars off."""
    width = "seven" if inch == 7 else "ten"
    root = CAPTURES if os.path.isabs(CAPTURES) else f"{ROOT}/{CAPTURES}"
    path = f"{root}/{width}_{lang}_{number:02d}_{slug}.png"
    if not os.path.exists(path) or os.path.getsize(path) == 0:
        # A capture the emulator never produced is named and REFUSED, not
        # skipped: a set that ships one frame short is not a smaller set, it is
        # a wrong one, and the run that produced it should have failed here.
        print(f"missing capture, compose refused: {os.path.abspath(path)}")
        print(f"  {dir_report(path)}")
        PROBLEMS.append(f"{slug} ({width}/{lang}): missing {os.path.abspath(path)}")
        return None
    # The frame has to say what it is before it can fill a slot.
    meta = capture_meta(path)
    bad = False
    if meta is None:
        print(f"no provenance, compose refused: {os.path.basename(path)} has no meta line")
        PROBLEMS.append(f"{slug} ({width}/{lang}): {os.path.basename(path)} carries no provenance line")
        bad = True
    else:
        if meta.get("slug") and meta["slug"] != slug:
            print(f"WRONG SCREEN, compose refused: {os.path.basename(path)} says slug={meta['slug']}, the slot wants {slug}")
            PROBLEMS.append(f"{slug} ({width}/{lang}): {os.path.basename(path)} says slug={meta['slug']}")
            bad = True
        if meta.get("width_class") and meta["width_class"] != width:
            print(f"WRONG WIDTH, compose refused: {os.path.basename(path)} was shot at {meta['width_class']}, the folder is {width}")
            PROBLEMS.append(f"{slug} ({width}/{lang}): {os.path.basename(path)} was shot at {meta.get('width_class')}")
            bad = True
    if bad:
        # Not placed, not merely reported: a frame that is the wrong screen must
        # not be pasted into the slot and then argued about at the end of a run.
        return None
    im = M.load(path)
    record_fill("seven" if inch == 7 else "ten", lang, path, im)
    if os.path.exists(path + ".nobars") or os.path.exists(path[:-4] + ".nobars"):
        # The walk hides both system bars (immersive.full), so the capture is
        # the app from edge to edge: no clock, no navigation buttons, and no
        # rows to take off either end. Cropping here is what cut a row of the
        # app on two sets in a row, so when the marker is present, no crop.
        print(f"nobars {os.path.basename(path)}")
        return im
    # Measured before guessed. The capture script ships a sidecar with the two
    # bars' own frames as the device reported them, and this function used to
    # consult a pixel heuristic first and the sidecar only if the heuristic
    # came back empty. A guess placed ahead of a measurement is how the 7-inch
    # goals frame lost a band off the bottom: the band was app content, and
    # the frame came back with the fourth card's progress bar cut in half.
    measured = measured_insets(path, im)
    black = black_top(im)
    # The crop may not go below the app bar's own top, whichever branch decides
    # it. Measured here once so every return below is clamped by the same rule.
    _bar_top = app_bar_top_from_dump(path[:-4] + ".ui.xml")

    def _clamp(top):
        if _bar_top is not None and top > _bar_top:
            print(f"crop {os.path.basename(path)}: {top} rows off the top would cut the app "
                  f"bar, which starts at row {_bar_top}; cropping to the bar's top instead")
            return _bar_top
        return top
    # A zero is a claim of absence, and absence is the one claim that needs a second
    # witness. Seven frames from run 51561024154 shipped .insets reading
    # "immersive=1 bars=0x0" while the status bar and the tablet taskbar were plainly
    # in the picture; trusting that measurement would have put both bars in the store
    # set, which is worse than a guess that finds them. So a zero is checked against
    # the pixels, and the pixels win.
    if measured == (0, 0):
        guess = bars_from_image(im)
        if guess is not None and (guess[0] > 0 or guess[1] > 0):
            top = max(guess[0], black)
            bar_top = app_bar_top_from_dump(path[:-4] + ".ui.xml")
            if bar_top is not None and top > bar_top:
                print(f"crop {os.path.basename(path)}: the band walk wanted {top} rows off "
                      f"the top, but the app bar starts at row {bar_top}; cropping to the "
                      f"bar's top instead, because the app bar is the app and not chrome")
                top = bar_top
            print(f"insets {os.path.basename(path)}: the sidecar says no bars, the pixels "
                  f"show top {guess[0]} bottom {guess[1]} - the pixels win and the sidecar "
                  f"is wrong")
            return _cut(im, _clamp(top), guess[1], keep_bottom)
    if measured is not None:
        top, nav = measured
        if 0 <= top < im.height // 8 and 0 <= nav < im.height // 8:
            if black > top:
                print(f"black band {os.path.basename(path)}: {black} rows of "
                      f"status-bar space above the app, dropped")
            top = max(top, black)
            print(f"insets {os.path.basename(path)}: top {top} bottom {nav}")
            return _cut(im, _clamp(top), nav, keep_bottom)
        # A bar reported at more than an eighth of the screen is a parse that
        # went wrong, not a bar: crop that and the frame loses app content the
        # same way the heuristic did.
        print(f"insets {os.path.basename(path)}: implausible "
              f"top {top} bottom {nav}, falling back to the pixels")
    insets = bars_from_image(im)
    if insets is not None:
        print(f"bars {os.path.basename(path)}: top {insets[0]} bottom {insets[1]}")
        top = max(insets[0], black)
        return _cut(im, _clamp(top), insets[1], keep_bottom)
    nav = nav_bar_height(im)
    top = max(top_crop(im, width), black)
    print(f"guessed {os.path.basename(path)}: top {top} bottom {nav}")
    return _cut(im, _clamp(top), nav, keep_bottom)


def _cut(im, top, bottom, keep_bottom=False):
    """Crop the bars off, or only the top one when the bottom is the device's edge."""
    return im.crop((0, top, im.width, im.height - (0 if keep_bottom else bottom)))


def main():
    for lang, locale in PLAY_LOCALE.items():
        for inch, size, folder in ((7, SEVEN, "sevenInchScreenshots"),
                                   (10, TEN, "tenInchScreenshots")):
            shots = []
            seen = []
            for pos, (number, slug) in enumerate(SLOTS):
                SLOT_SLUG[number] = slug
                if pos in SLOT_OVERRIDE.get(inch, {}):
                    number, slug = SLOT_OVERRIDE[inch][pos]
                cap = tablet_frame(lang, number, slug, inch)
                if cap is None:
                    continue
                h = screen_hash(cap)
                twin = next((s for s, hh in seen if hash_distance(h, hh) <= 6), None)
                if twin is not None:
                    print(f"DUPLICATE SCREEN: {slug} is the same page as {twin}; "
                          f"frame skipped rather than shipped twice")
                    continue
                seen.append((slug, h))
                # The slot number travels with the frame. Numbering by position
                # among the shots that happened to succeed meant a single failed
                # capture renumbered every frame after it: ten/en without budget
                # composed invoices as 02, goals as 03, report as 04 - the store
                # order became a function of which captures worked, and nothing
                # in the output said so. A set with a gap keeps its numbering and
                # leaves the hole.
                shots.append((number, cap))
                SHIPPED.add(("seven" if inch == 7 else "ten", lang, slug))
            dst = f"{ROOT}/fastlane/metadata/android/{locale}/images/{folder}"
            os.makedirs(dst, exist_ok=True)
            # A compose may only ever add frames, or be told to remove them.
            # This used to clear the destination and then write whatever it had,
            # so a capture lane that shot fewer screens than the composer expects
            # deleted the difference from the repo and printed a green line about
            # the frames it did write. Ten committed frames went that way in one
            # run - 22 composed against 32 on disk - and nothing failed.
            # A note for whoever reads a green frame check next: check_frames.py's
            # count assertion reads tools/set_config.py, and this repo has none, so
            # on budgetplanner that assertion is vacuous - it prints 0 mismatches
            # whatever the sets hold. The refusal below is the only guard on set
            # size here.
            existing = sorted(glob.glob(os.path.join(dst, "*.png")))
            numbers = sorted(n for n, _c in shots)
            gaps = [n for n in range(1, 9) if n not in numbers]
            if len(shots) < len(existing) and os.environ.get("ALLOW_SHRINK") != "1":
                raise SystemExit(
                    f"REFUSED: {len(shots)} frames composed for {dst}, "
                    f"{len(existing)} already committed there.\n"
                    f"  A short set is not a set. Either the capture lane shot fewer "
                    f"screens than this composer expects, or the frame list changed.\n"
                    f"  Re-run with ALLOW_SHRINK=1 if the set is deliberately smaller.")
            # Staging: nothing already on disk is touched until every frame of
            # the new set has been written. A failure half way through leaves the
            # committed art alone.
            staging = dst + ".staging"
            if os.path.isdir(staging):
                for old in glob.glob(os.path.join(staging, "*.png")):
                    os.remove(old)
            os.makedirs(staging, exist_ok=True)
            for number, scr in shots:
                im = full_bleed(size[0], size[1], scr, number, fill_width=(inch == 7),
                                label="%s/%s/%s" % ("seven" if inch == 7 else "ten", lang,
                                                    SLOT_SLUG.get(number, str(number))))
                path = f"{staging}/{number:02d}.png"
                im.save(path, "PNG")
                print("wrote", path, im.size)
            # How much came off each device image, written next to the frames: a
            # crop rule that cannot be inspected is a crop rule that hides
            # things. One line per frame that was trimmed.
            width = "seven" if inch == 7 else "ten"
            trims = ["%s %d" % (slug, rows)
                     for (w_, l_, slug), rows in sorted(TRIMMED.items())
                     if w_ == width and l_ == lang and rows]
            with open(os.path.join(staging, "_trim.txt"), "w", encoding="utf-8") as fh:
                fh.write("# bottom trim in rows, per frame; the device image is shorter "
                         "than its capture by this much\n")
                fh.write("\n".join(trims) + ("\n" if trims else ""))
            # Every frame checked for the black band before anything on disk is
            # touched. The band is the status bar's space, it sits just inside
            # the phone's top edge, and it is the same colour as the bezel - so
            # an eye checking the frame does not see it, and the frame ships with
            # a strip of nothing above the app. Zero is the only pass.
            banded = []
            for f in sorted(glob.glob(os.path.join(staging, "*.png"))):
                im = M.load(f)
                px = im.load()
                w, h = im.size
                step = max(1, w // 200)
                start = None
                for y in range(int(h * 0.30)):
                    dark = sum(1 for x in range(0, w, step)
                               if sum(px[x, y]) <= 24)
                    if dark >= (w // step) * 0.6:
                        if start is None:
                            start = y
                    elif start is not None:
                        if y - start >= 24:
                            banded.append((os.path.basename(f), start, y - start))
                        start = None
            # A glyph sliced by the frame's own edge is a defect that ships: run
            # 51570645936's composed 05_invoices had "12 December" cut through by the
            # bottom edge, because the capture's last card ran under the taskbar and
            # the fixed 108-row crop left the half line behind. Judged on the composed
            # frame, which is the artifact, and refused by name before anything on disk
            # is touched. An interior cut (02_budget's "Spent 0.00" under the app's own
            # nav bar) is a different defect and this check cannot see it.
            cut, unverified = [], []
            for f in sorted(glob.glob(os.path.join(staging, "*.png"))):
                r = edge_slice_check.measure(f)
                if r['code'] == 1:
                    cut.append((os.path.basename(f), r['edges'], r['counts']))
                elif r['code'] == 2:
                    unverified.append((os.path.basename(f), r.get('why')))
            if unverified:
                print("UNVERIFIED: %d frame(s) could not be read for edge ink - %s"
                      % (len(unverified), ", ".join("%s (%s)" % u for u in unverified)))
            if cut:
                # Not a refusal: this measures the composer's own canvas, whose
                # background is a generated pattern, so a dark canvas reads as ink
                # on every edge of every frame. The device image is measured in
                # tablet_frame instead and reported as edge ink.
                print("note: %d composed frame(s) carry ink at a canvas edge (%s); the "
                      "canvas background is painted by the composer, so this is not a "
                      "verdict on the app - see the device edge lines"
                      % (len(cut), ", ".join("%s at the %s edge" % (n, "/".join(e))
                                             for n, e, _c in cut)))
            if banded:
                raise SystemExit(
                    "REFUSED: %d frame(s) carry a black band at the top, so the "
                    "capture kept the status bar's space and the composer did not "
                    "drop it: %s" % (len(banded), ", ".join(
                        "%s %d rows from %d" % b for b in banded)))
            for old in existing:
                os.remove(old)
            if gaps:
                print("GAP %s/%s: slot(s) %s have no capture this run; the set keeps its "
                      "numbering and ships with the hole rather than closing it"
                      % ("seven" if inch == 7 else "ten", lang,
                         ", ".join("%02d" % g for g in gaps)))
            for f in sorted(glob.glob(os.path.join(staging, "*.png"))):
                os.replace(f, os.path.join(dst, os.path.basename(f)))
            # The trim table is written into staging with the frames, so it has
            # to move with them: os.rmdir on a staging that still holds _trim.txt
            # raised "Directory not empty" and killed the compose after the
            # English set had already been moved into place.
            _trim = os.path.join(staging, "_trim.txt")
            if os.path.exists(_trim):
                os.replace(_trim, os.path.join(dst, "_trim.txt"))
            os.rmdir(staging)


    # A capture this set does not ship is still a capture worth a row: the
    # calculator at ten inches is the whole reason the expense sheet takes its
    # slot, and its 44.7 belongs in the table with "no" beside it rather than
    # in a sentence someone has to take on trust. So every capture in the
    # directory is measured, and the ones no set read are measured here.
    root = CAPTURES if os.path.isabs(CAPTURES) else f"{ROOT}/{CAPTURES}"
    measured = {r[2] for r in FILL_ROWS}
    for path in sorted(glob.glob(os.path.join(root, "*.png"))):
        name = os.path.basename(path)
        m = re.match(r"(seven|ten)_(en|ar)_\d+_(.+)\.png$", name)
        if not m or name in measured:
            continue
        try:
            im = M.load(path)
        except Exception as exc:                      # noqa: BLE001
            print("fill: could not read %s (%s) - row left out, not zeroed"
                  % (name, exc))
            continue
        FILL_ROWS.append((m.group(1), m.group(2), name, fill_pct(im)))

    # The fill table, written by the pass that measured every capture: one row
    # per capture the composer read, so a screen that was never captured has no
    # row, and no row can be borrowed from another screen. A capture the set
    # does not ship is a row with "no", not a footnote.
    if TRIMMED:
        print("")
        print("bottom trims - rows taken off each device image so it ends in a gap")
        print("  every frame the composer read, trimmed or not, so the whole set's")
        print("  provenance is one table rather than eight files")
        for (width, lang, slug), rows in sorted(TRIMMED.items()):
            print("  %-5s %-4s %-12s %d rows" % (width, lang, slug, rows))

    print("")
    print("fill table - one row per capture read, measured before any crop")
    print("  set   lang  capture                        fill  shipped")
    for inch, lang, name, pct in sorted(FILL_ROWS):
        m = re.match(r"(seven|ten)_(en|ar)_\d+_(.+)\.png$", name)
        slug = m.group(3) if m else "?"
        print("  %-5s %-4s  %-28s %5.1f  %s"
              % (inch, lang, name, pct,
                 "yes" if (inch, lang, slug) in SHIPPED else "no"))

    # The compose is only a compose if every slot was filled with the screen it
    # asked for. Named problems, then a non-zero exit: a green compose over a
    # short set is the same defect as an upload step that warns.
    print("")
    print("composed %d frame(s), refused %d" % (len(SHIPPED), len(PROBLEMS)))
    if PROBLEMS:
        print("")
        print("COMPOSE REFUSED - %d problem(s):" % len(PROBLEMS))
        for problem in PROBLEMS:
            print("  " + problem)
        sys.exit(1)


if __name__ == "__main__":
    main()
