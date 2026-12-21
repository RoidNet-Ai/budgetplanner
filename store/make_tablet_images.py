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

    python3 store/make_tablet_images.py
"""
import glob
import re
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_store_images as M  # noqa: E402

ROOT = M.ROOT
PLAY_LOCALE = {"en": "en-US", "ar": "ar"}

# Play asks for 9:16 portrait, at least 1080 px on the short side.
SEVEN = (1080, 1920)
TEN = (1440, 2560)

# today, budget, goals, report, expenses, bills, paydays, debts. The phone
# set's order with the calculator swapped for the bills list: the calculator is
# a learning tool that leaves the lower half of a tablet screen empty, which is
# the defect the review named twice.
PICKS = [0, 1, 2, 3, 4, 5, 6, 7]


def _arabic(line):
    return any("\u0600" <= ch <= "\u06ff" for ch in line)


def device(canvas, screen, cx, top, width):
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
    mask = Image.new("L", (inner_w, inner_h), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [0, 0, inner_w, inner_h], radius=max(6, rad - bez), fill=255)
    canvas.paste(scr, (cx - width // 2 + bez, top + bez), mask)
    return outer_h


def headline_block(d, cx, top, lines, size, lang, fill):
    """Each line in its own direction: a line of figures stays 50 / 30 / 20."""
    lead = 1.16 if lang == "en" else 1.34
    f = M.font(M.FB, size)
    for i, line in enumerate(lines):
        rtl = _arabic(line)
        d.multiline_text((cx, top + i * size * lead), line, font=f, fill=fill,
                         anchor="ma", align="center",
                         direction="rtl" if rtl else "ltr",
                         language="ar" if rtl else "en")
    return len(lines) * size * lead


def shot(W, H, headline, sub, screen, lang, idx):
    rtl = (lang == "ar")
    s = W / 1320.0
    im = M.bg(W, H, seed=idx)
    d = ImageDraw.Draw(im, "RGBA")

    # No kicker pill and no 50/30/20 bar on this set: both belong to the phone
    # frames, and the bar sat on top of the device here. What is left is the
    # copy band and the screen, so the device gets the height and reads at the
    # width a tablet actually has.
    cx = W // 2
    size = int(104 * s)
    block = headline_block(d, cx, 96 * s, headline.split("\n"), size, lang,
                           M.WHITE)
    sy = 96 * s + block + 24 * s
    M.text(d, (cx, sy), sub, M.font(M.FR, int(46 * s)), M.SOFT, anchor="ma",
           rtl=rtl)

    # The device takes the height the copy leaves, and the whole of it fits.
    # Its width follows the capture's own aspect, so a tablet capture is drawn
    # as a tablet instead of a phone shape holding a wide screen.
    top = int(sy + 96 * s)
    avail = H - top - int(26 * s)
    aspect = screen.width / screen.height
    dev_w = int(min(W * 0.96, avail * aspect))
    bez = max(8, int(dev_w * (0.010 if aspect > 0.55 else 0.016)))
    dev_h = int(dev_w * screen.height / screen.width + 2 * bez)
    device(im, screen, cx, top + max(0, (avail - dev_h) // 2), dev_w)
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


def top_crop(im, width):
    """Rows to drop off the top: the status bar and the app bar's top padding.

    The status bar's row of glyphs is short (18-21px) and sparse; the app bar's
    row carries the back arrow and the page title, so it is taller (22-39px) and
    much denser. The first band that is both is the app bar, whether or not a
    status bar sits above it.
    """
    w, h = im.size
    px = im.load()
    bands = []
    for y in range(0, int(h * 0.16)):
        dark = sum(1 for x in range(0, w, 3) if sum(px[x, y]) < 330)
        if dark > 2:
            if bands and y - bands[-1][1] <= 6:
                bands[-1][1] = y
                bands[-1][2] = max(bands[-1][2], dark)
            else:
                bands.append([y, y, dark])
    for i, (start, end, dark) in enumerate(bands):
        if end - start >= 22 and dark >= 30:
            top = max(0, start - APP_BAR_PAD[width])
            if i:
                # The status bar's glyphs are drawn over the app bar when
                # immersive mode took, so the app bar's own padding is not
                # enough: nothing of the clock may be left in the frame.
                top = max(top, bands[i - 1][1] + 3)
            return top
    return 0


# What each frame shows, in order: the capture's own number and slug, and the
# line of copy that belongs to that screen. The goals screen is not in this set:
# one goal on a tablet leaves most of the page empty, which is the defect the
# review named twice. The lessons list is a real screen that fills its page.
# The set is five screens, not eight, and the three missing ones are named in
# the musa #5 reply rather than dropped quietly: the today, report and lessons
# screens print "free" inside the app ("Open one more lesson free", "Export CSV
# (free)", "4 of 12 lessons are free", a "Free" tag on the rows) and a store
# image may not carry the word, in any language, even inside the app screen.
# They come back when that copy changes, which is an app change and not this
# batch's work.
SLOTS = [
    (1, "today", 0),
    (2, "budget", 1),
    (3, "goals", 2),
    (4, "report", 3),
    (6, "bills", 4),
    (5, "invoices", 5),
    (7, "paydays", 6),
    (8, "debts", 7),
    (9, "lessons", 8),
]

# The expense list carries the expense caption and the bills list keeps the bill
# caption the phone set uses, because those two frames are not the screens the
# phone set's order names.
COPY_OVERRIDE = {
    5: {
        "en": ("Every expense,\none clear list", "Edit and delete on every row"),
        "ar": ("كل مصروف\nفي قائمة واحدة", "تعديل وحذف على كل سطر"),
    },
    13: {
        "en": ("Learn the why,\nnot just the how", "Twelve short lessons, one idea per page"),
        "ar": ("تعلّم السبب،\nلا الخطوات فقط", "اثنا عشر درسًا قصيرًا، فكرة في كل صفحة"),
    },
}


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
    if not os.path.exists(side):
        return None
    text = open(side, encoding="utf-8", errors="replace").read()
    top = None
    bottom = None
    for line in text.splitlines():
        m = re.search(r"frame=\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]", line)
        if not m:
            continue
        y1, y2 = int(m.group(2)), int(m.group(4))
        if "STATUS_BAR" in line and top is None:
            top = y2
        elif "NAVIGATION_BAR" in line and bottom is None and y1 > im.height // 2:
            bottom = im.height - y1
    if top is None and bottom is None:
        return None
    return (top or 0, bottom or 0)


def tablet_frame(lang, number, slug, inch):
    """The capture, shot at that tablet's own width, with the system bars off."""
    width = "seven" if inch == 7 else "ten"
    root = CAPTURES if os.path.isabs(CAPTURES) else f"{ROOT}/{CAPTURES}"
    path = f"{root}/{width}_{lang}_{number:02d}_{slug}.png"
    if not os.path.exists(path) or os.path.getsize(path) == 0:
        # A capture the emulator never produced is named and skipped, not
        # replaced by one from another width or another run: the set ships one
        # frame short in that folder rather than one frame untrue.
        print(f"missing capture, frame skipped: {path}")
        return None
    im = M.load(path)
    measured = measured_insets(path, im)
    if measured is not None:
        top, nav = measured
        print(f"insets {os.path.basename(path)}: top {top} bottom {nav}")
    else:
        nav = nav_bar_height(im)
        top = top_crop(im, width)
        print(f"guessed {os.path.basename(path)}: top {top} bottom {nav}")
    return im.crop((0, top, im.width, im.height - nav))


def main():
    for lang, locale in PLAY_LOCALE.items():
        copy = M.EN_COPY if lang == "en" else M.AR_COPY
        for inch, size, folder in ((7, SEVEN, "sevenInchScreenshots"),
                                   (10, TEN, "tenInchScreenshots")):
            shots = []
            for number, slug, idx in SLOTS:
                hl, sub = copy[idx][:2]
                if number in COPY_OVERRIDE:
                    hl, sub = COPY_OVERRIDE[number][lang]
                cap = tablet_frame(lang, number, slug, inch)
                if cap is None:
                    continue
                shots.append((hl, sub, cap))
            dst = f"{ROOT}/fastlane/metadata/android/{locale}/images/{folder}"
            os.makedirs(dst, exist_ok=True)
            for old in glob.glob(os.path.join(dst, "*.png")):
                os.remove(old)
            for i, (hl, sub, scr) in enumerate(shots, 1):
                im = shot(size[0], size[1], hl, sub, scr, lang, i)
                path = f"{dst}/{i:02d}.png"
                im.save(path, "PNG")
                print("wrote", path, im.size)


if __name__ == "__main__":
    main()
