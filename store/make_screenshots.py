#!/usr/bin/env python3
"""Compose the Play phone screenshots (1080x1920) from the app's own renders.

The captures come from test/store_frames_test.dart (STORE_FRAMES=1, FRAME_LANG).
Play accepts a screenshot whose longer side is at most twice the shorter, and the
raw capture is 1290x2796 (2.17:1), so each frame is scaled to the full height of
a 16:9 canvas and set on the app's own surface colour rather than stretched.
"""
import glob
import os

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FRAMES = os.path.join(ROOT, "store", "frames")
PLAY_LOCALE = {"en": "en-US", "ar": "ar"}
OUT = "fastlane/metadata/android/{locale}/images/phoneScreenshots"
SURFACE = {"en": (255, 251, 246), "ar": (255, 251, 246)}

W, H = 1080, 1920

for lang, locale in PLAY_LOCALE.items():
    src_dir = os.path.join(FRAMES, lang)
    files = sorted(glob.glob(os.path.join(src_dir, "*.png")))
    if not files:
        raise SystemExit(f"no frames in {src_dir}; run the capture test first")
    dst_dir = os.path.join(ROOT, OUT.format(locale=locale))
    os.makedirs(dst_dir, exist_ok=True)
    for old in glob.glob(os.path.join(dst_dir, "*.png")):
        os.remove(old)
    for i, path in enumerate(files, start=1):
        shot = Image.open(path).convert("RGB")
        scale = H / shot.height
        shot = shot.resize((int(shot.width * scale), H), Image.LANCZOS)
        canvas = Image.new("RGB", (W, H), SURFACE[lang])
        canvas.paste(shot, ((W - shot.width) // 2, 0))
        name = f"{i:02d}-{os.path.splitext(os.path.basename(path))[0]}.png"
        canvas.save(os.path.join(dst_dir, name), "PNG")
        print("wrote", os.path.join(dst_dir, name), canvas.size)
