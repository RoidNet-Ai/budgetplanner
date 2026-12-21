#!/usr/bin/env python3
"""Build the pinned QA font face from the Flutter SDK and stock Noto fonts.

The frame harness must not silently fall back to whichever fonts a host happens
 to provide. These exact source files and fontTools version are checked before
 any face is generated. Output lives under build/ and is not committed.
"""
from __future__ import annotations

import fcntl
import hashlib
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import NoReturn

PINNED_FONTTOOLS = "4.65.0"
PINNED_FLUTTER = "3.50.3"
PINNED_SOURCES = {
    "Roboto-Regular.ttf": "79e851404657dac2106b3d22ad256d47824a9a5765458edb72c9102a45816d95",
    "Roboto-Bold.ttf": "7d0b991ee3e0be7af01ad7ea8cd2beea6c00a25e679a0226b6737f079aafff86",
    "NotoNaskhArabic-Regular.ttf": "8c67eaa2f0086872628fc3f7f760386f83c8be5c5e9a1ba3a38891237b2ac7cb",
    "NotoNaskhArabic-Bold.ttf": "b5cbcb561b4b540ff11d7b6934577dbbbbb9e1d152d47f6f31f19176d58ff39c",
    "NotoSansDevanagari-Regular.ttf": "79a470365ccb210fa3c7d8d8ff2e005ef9d983cfd067f735a0caf7e15070ca9f",
    "NotoSansDevanagari-Bold.ttf": "77ad688cfe1dc55185bf4edb4db3c614202c65dd23a1463ad0e23fc52bcc9a5c",
}


def stop(message: str) -> NoReturn:
    sys.exit(f"QA fonts: {message}")


try:
    import fontTools
except ImportError:
    stop("fontTools is missing. Install the pinned dependency with:\n"
         "  python3 -m pip install -r tool/qa_fonts_requirements.txt")

if fontTools.version != PINNED_FONTTOOLS:
    stop(f"fontTools {fontTools.version} is installed, but {PINNED_FONTTOOLS} "
         "is pinned. Install the pinned dependency with:\n"
         "  python3 -m pip install -r tool/qa_fonts_requirements.txt")

from fontTools.merge import Merger
from fontTools.ttLib import TTFont
from fontTools.ttLib.scaleUpem import scale_upem

ROOT = Path(__file__).resolve().parents[1]


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as source:
        for chunk in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def verified_sdk() -> Path:
    raw = os.environ.get("FLUTTER_ROOT")
    if not raw:
        stop("FLUTTER_ROOT is unset. Run this with the pinned Flutter "
             f"{PINNED_FLUTTER} SDK and set FLUTTER_ROOT.")
    sdk = Path(raw).resolve()
    flutter = sdk / "bin" / "flutter"
    if not flutter.is_file():
        stop(f"FLUTTER_ROOT does not contain bin/flutter: {sdk}")
    version = subprocess.run(
        ["git", "-C", str(sdk), "describe", "--tags", "--exact-match"],
        check=False,
        capture_output=True,
        text=True,
    )
    if version.returncode != 0 or version.stdout.strip() != PINNED_FLUTTER:
        stop(f"expected Flutter tag {PINNED_FLUTTER} at {sdk}; "
             f"got {version.stdout.strip() or version.stderr.strip()}")
    return sdk


def font_sources(sdk: Path) -> dict[str, Path]:
    material = sdk / "bin" / "cache" / "artifacts" / "material_fonts"
    noto = Path(os.environ.get("NOTO_FONT_DIR", "/usr/share/fonts/truetype/noto"))
    return {
        "Roboto-Regular.ttf": material / "Roboto-Regular.ttf",
        "Roboto-Bold.ttf": material / "Roboto-Bold.ttf",
        "NotoNaskhArabic-Regular.ttf": noto / "NotoNaskhArabic-Regular.ttf",
        "NotoNaskhArabic-Bold.ttf": noto / "NotoNaskhArabic-Bold.ttf",
        "NotoSansDevanagari-Regular.ttf": noto / "NotoSansDevanagari-Regular.ttf",
        "NotoSansDevanagari-Bold.ttf": noto / "NotoSansDevanagari-Bold.ttf",
    }


def verify_sources(sources: dict[str, Path]) -> dict[str, str]:
    actual: dict[str, str] = {}
    for name, path in sources.items():
        if not path.is_file():
            stop(f"missing source face {path}. Install the pinned Flutter SDK "
                 f"and Noto core fonts; no system fallback will be used.")
        digest = sha256(path)
        expected = PINNED_SOURCES[name]
        if digest != expected:
            stop(f"{path} has SHA-256 {digest}, expected {expected}. "
                 "The QA font inputs changed; update them only after reviewing "
                 "the rendered frames.")
        actual[name] = digest
    return actual


def has_shaping_tables(path: Path) -> bool:
    face = TTFont(path)
    try:
        return "GSUB" in face and "GPOS" in face
    finally:
        face.close()


def merge_weight(weight: str, sources: dict[str, Path], work: Path) -> Path:
    input_paths = [
        sources[f"Roboto-{weight}.ttf"],
        sources[f"NotoNaskhArabic-{weight}.ttf"],
        sources[f"NotoSansDevanagari-{weight}.ttf"],
    ]
    base = TTFont(input_paths[0])
    try:
        upem = base["head"].unitsPerEm
    finally:
        base.close()

    prepared = [input_paths[0]]
    for path in input_paths[1:]:
        face = TTFont(path)
        try:
            if face["head"].unitsPerEm != upem:
                scale_upem(face, upem)
            scaled = work / path.name
            face.save(scaled)
            prepared.append(scaled)
        finally:
            face.close()

    merged = Merger().merge([str(path) for path in prepared])
    for table in ("GSUB", "GPOS"):
        if table not in merged:
            stop(f"merged {weight} face lost {table}; Arabic shaping would be "
                 "unreliable, so the harness will not use it.")
    dest = work / f"NotoMerged-{weight}.ttf"
    merged.save(dest)
    if not dest.is_file() or dest.stat().st_size < 10000:
        stop(f"merge produced no usable {dest}")
    if not has_shaping_tables(dest):
        stop(f"generated {dest} does not retain both GSUB and GPOS")
    return dest


def main() -> None:
    sdk = verified_sdk()
    sources = font_sources(sdk)
    input_hashes = verify_sources(sources)
    output = ROOT / "build" / "qa_fonts"
    output.mkdir(parents=True, exist_ok=True)
    script_hash = sha256(Path(__file__).resolve())
    manifest = {
        "flutter": PINNED_FLUTTER,
        "fontTools": PINNED_FONTTOOLS,
        "script_sha256": script_hash,
        "sources": input_hashes,
    }
    manifest_path = output / "manifest.json"
    destinations = [output / "NotoMerged-Regular.ttf", output / "NotoMerged-Bold.ttf"]

    with (output / ".merge.lock").open("w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if manifest_path.is_file() and all(path.is_file() and path.stat().st_size > 10000 for path in destinations):
            try:
                cached = json.loads(manifest_path.read_text(encoding="utf-8"))
            except (OSError, json.JSONDecodeError):
                cached = None
            if cached == manifest and all(has_shaping_tables(path) for path in destinations):
                print("QA fonts: reusing the verified, pinned generated faces")
                return

        with tempfile.TemporaryDirectory(prefix="merge-", dir=output) as temp_name:
            work = Path(temp_name)
            generated = [merge_weight(weight, sources, work) for weight in ("Regular", "Bold")]
            for source, dest in zip(generated, destinations):
                os.replace(source, dest)
            manifest_tmp = work / "manifest.json"
            manifest_tmp.write_text(json.dumps(manifest, sort_keys=True, indent=2) + "\n", encoding="utf-8")
            os.replace(manifest_tmp, manifest_path)
        print("QA fonts: generated pinned regular and bold faces with GSUB/GPOS")
        for path in destinations:
            print(f"  {path.relative_to(ROOT)} ({path.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
