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

# The system bars are not the app. The status bar is 24dp at each width's
# density: 36px at the 7-inch slot's 240dpi and 44px at the 10-inch slot's
# 288dpi. This used to be 72/86px, which is 30-38dp: it cut into the app bar and
# sliced the page title in half on the 7-inch set. The navigation bar is
# measured out of the capture, because its height moves with the device profile
# and with the gesture pill.
STATUS_BAR = {"seven": 36, "ten": 44}

# What each frame shows, in order: the capture's own number and slug, and the
# line of copy that belongs to that screen. The goals screen is not in this set:
# one goal on a tablet leaves most of the page empty, which is the defect the
# review named twice. The lessons list is a real screen that fills its page.
SLOTS = [
    (1, "today", 0),
    (2, "budget", 1),
    (4, "report", 3),
    (5, "invoices", 4),
    (6, "bills", 4),
    (7, "paydays", 6),
    (8, "debts", 7),
    (9, "lessons", 8),
]

# The expense list carries the expense caption and the bills list keeps the bill
# caption the phone set uses, because those two frames are not the screens the
# phone set's order names.
COPY_OVERRIDE = {
    4: {
        "en": ("Every expense,\none clear list", "Edit and delete on every row"),
        "ar": ("كل مصروف\nفي قائمة واحدة", "تعديل وحذف على كل سطر"),
    },
}


def nav_bar_height(im):
    """The strip at the bottom of a capture that belongs to the system."""
    w, h = im.size
    px = im.load()

    def modal(y):
        counts = {}
        for x in range(0, w, 7):
            c = px[x, y]
            counts[c] = counts.get(c, 0) + 1
        return max(counts, key=counts.get)

    app_bg = modal(int(h * 0.5))
    y = h - 1
    while y > int(h * 0.8) and modal(y) != app_bg:
        y -= 1
    return h - 1 - y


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
    nav = nav_bar_height(im)
    top = STATUS_BAR[width]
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
