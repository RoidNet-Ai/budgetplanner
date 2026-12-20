#!/usr/bin/env python3
"""The Play tablet sets (7-inch and 10-inch, en + ar).

The phone sets in store/make_store_images.py let the device run off the bottom
edge. A tablet slot is not a taller phone: the frame is 9:16, the device is
shown whole with all four corners in view, and the type is set against the
tablet canvas so the headings read at tablet size.

The screens are the app's own captures (store/frames/capture/<lang>/), at their
own aspect: nothing is stretched and nothing is cropped. The app has no
separate tablet layout, so a frame shows the phone layout as it really is
rather than a made-up tablet screen.

The frames follow the phone set's order and use its first eight screens: today,
budget, goals, report, bills, calculator, paydays, debts. Play takes eight
screenshots per device type, so the lesson list and the settings screen, which
come last, are not in this set.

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
    size = int(112 * s)
    block = headline_block(d, cx, 96 * s, headline.split("\n"), size, lang,
                           M.WHITE)
    sy = 96 * s + block + 24 * s
    M.text(d, (cx, sy), sub, M.font(M.FR, int(46 * s)), M.SOFT, anchor="ma",
           rtl=rtl)

    # The device takes the height the copy leaves, and the whole of it fits.
    # Its width follows the capture's own aspect, so a tablet capture is drawn
    # as a tablet instead of a phone shape holding a wide screen.
    top = int(sy + 120 * s)
    avail = H - top - int(26 * s)
    aspect = screen.width / screen.height
    dev_w = int(min(W * 0.92, avail * aspect))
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

# The emulator's own navigation bar is not part of this app. policy_control
# immersive is ignored on API 34, so the strip is measured out of the capture:
# 48dp of system bar at each width's density, which is 72 px at 240dpi and
# 86 px at 288dpi.
SYSTEM_BAR = {"seven": 72, "ten": 86}
SLUGS = ["today", "budget", "goals", "report", "invoices", "bills",
         "paydays", "debts"]

# A slot whose own screen never came back takes a different real screen from the
# same app, captioned for what it is. Eight real screens beats seven and a note.
FALLBACK = {
    7: {
        "capture": "09_lessons",
        "en": ("Lessons in plain words", "Short steps, real examples"),
        "ar": ("دروس بكلمات بسيطة", "خطوات قصيرة وأمثلة واقعية"),
    },
}

# Two captions differ from the phone set because two frames differ from it: the
# expense list carries the expense caption (it was wearing the bill caption,
# which was not true of the crop), and the bills list takes the bill caption
# the phone set used. The phone set is untouched.
COPY_OVERRIDE = {
    4: {
        "en": ("Every expense,\none clear list", "Edit and delete on every row"),
        "ar": ("كل مصروف\nفي قائمة واحدة", "تعديل وحذف على كل سطر"),
    },
}


def tablet_frame(lang, name, inch):
    """The capture, shot at that tablet's own width."""
    idx = M.NAMES.index(name)
    width = "seven" if inch == 7 else "ten"
    root = CAPTURES if os.path.isabs(CAPTURES) else f"{ROOT}/{CAPTURES}"
    path = f"{root}/{width}_{lang}_{idx + 1:02d}_{SLUGS[idx]}.png"
    if not os.path.exists(path) or os.path.getsize(path) == 0:
        # A capture the emulator never produced is named and skipped, not
        # replaced by one from another width or another run: the set ships one
        # frame short in that folder rather than one frame untrue.
        print(f"missing capture, frame skipped: {path}")
        return None
    im = M.load(path)
    bar = SYSTEM_BAR[width]
    if im.height > bar * 4:
        im = im.crop((0, 0, im.width, im.height - bar))
    return im


def main():
    for lang, locale in PLAY_LOCALE.items():
        copy = M.EN_COPY if lang == "en" else M.AR_COPY
        # The full capture, not the phone set's 94% crop: a tablet frame shows
        # the whole screen, so the bottom bar keeps its labels.
        for inch, size, folder in ((7, SEVEN, "sevenInchScreenshots"),
                                   (10, TEN, "tenInchScreenshots")):
            width = "seven" if inch == 7 else "ten"
            root = CAPTURES if os.path.isabs(CAPTURES) else f"{ROOT}/{CAPTURES}"
            shots = []
            for i in PICKS:
                name = M.NAMES[i]
                hl, sub = copy[i][:2]
                if i in COPY_OVERRIDE:
                    hl, sub = COPY_OVERRIDE[i][lang]
                if i == 5:
                    # the bills frame keeps the bill caption the phone set used
                    hl, sub = (M.EN_COPY if lang == "en" else M.AR_COPY)[4][:2]
                cap = tablet_frame(lang, name, inch)
                if cap is None and i in FALLBACK:
                    fb = FALLBACK[i]
                    alt = f"{root}/{width}_{lang}_{fb['capture']}.png"
                    if os.path.exists(alt) and os.path.getsize(alt) > 0:
                        print(f"slot {i + 1:02d} takes {fb['capture']}")
                        cap = M.load(alt)
                        bar = SYSTEM_BAR[width]
                        if cap.height > bar * 4:
                            cap = cap.crop((0, 0, cap.width, cap.height - bar))
                        hl, sub = fb[lang]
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
