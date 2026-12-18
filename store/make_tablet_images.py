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

Two frames of the phone set are left out: the report capture ends with the
export button sliced through its label, and a tablet frame shows the whole
screen, so that slice would sit in the middle of the picture. The lesson list
takes its place. Play takes eight screenshots per device type.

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

# today, budget, goals, calculator, paydays, debts, lessons, settings.
# The bills capture renders the bill names one letter per line, and the report
# capture ends with the export button sliced through its label; neither can go
# in a frame that shows the whole screen.
PICKS = [0, 1, 2, 5, 6, 7, 8, 9]

# The settings frame carries its own copy: the phone set's line there mixes
# Arabic into the English frame ("EN + عربي") and English into the Arabic one,
# and the heading has to be what the screen shows.
OVERRIDE = {
    "10-settings": {
        "en": ("Set it up\nyour way", "Language, currency and backup"),
        "ar": ("اضبطه\nعلى طريقتك", "اللغة والعملة والنسخ الاحتياطي"),
    },
}


def _arabic(line):
    return any("\u0600" <= ch <= "\u06ff" for ch in line)


def device(canvas, screen, cx, top, width):
    """Paste a capture, whole, into a phone bezel of its own aspect."""
    W, H = canvas.size
    bez = max(8, int(width * 0.016))
    inner_w = width - 2 * bez
    inner_h = int(inner_w * screen.height / screen.width)
    outer_h = inner_h + 2 * bez
    rad = int(width * 0.105)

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

    kick = "BUDGET PLANNER" if lang == "en" else "مخطط الميزانية"
    kf = M.font(M.FB, int(40 * s))
    tw = d.textlength(kick, font=kf)
    cx = W // 2
    d.rounded_rectangle([cx - tw / 2 - 34 * s, 64 * s, cx + tw / 2 + 34 * s,
                         140 * s], radius=38 * s, fill=(0, 0, 0, 80),
                        outline=(255, 255, 255, 110), width=max(2, int(2 * s)))
    M.text(d, (cx, 103 * s), kick, kf, M.WHITE, rtl=rtl)

    size = int(118 * s)
    block = headline_block(d, cx, 215 * s, headline.split("\n"), size, lang,
                           M.WHITE)
    sy = 215 * s + block + 26 * s
    M.text(d, (cx, sy), sub, M.font(M.FR, int(50 * s)), M.SOFT, anchor="ma",
           rtl=rtl)
    M.seg_bar(d, int(W * 0.14), int(sy + 92 * s), int(W * 0.72), int(64 * s),
              rtl=rtl, labels=M.LABELS[lang], fs=int(36 * s))

    # The device takes the height the copy leaves, and the whole of it fits.
    top = int(sy + 205 * s)
    avail = H - top - int(46 * s)
    dev_w = int(min(W * 0.62, avail * 0.5))
    dev_h = int(dev_w * screen.height / screen.width
                + 2 * max(8, int(dev_w * 0.016)))
    device(im, screen, cx, top + max(0, (avail - dev_h) // 2), dev_w)
    return im.convert("RGB")


def main():
    for lang, locale in PLAY_LOCALE.items():
        copy = M.EN_COPY if lang == "en" else M.AR_COPY
        # The full capture, not the phone set's 94% crop: a tablet frame shows
        # the whole screen, so the bottom bar keeps its labels.
        shots = []
        for i in PICKS:
            name = M.NAMES[i]
            hl, sub = OVERRIDE.get(name, {}).get(lang, copy[i][:2])
            shots.append((hl, sub, M.frame(lang, name)))
        for size, folder in ((SEVEN, "sevenInchScreenshots"),
                             (TEN, "tenInchScreenshots")):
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
