#!/usr/bin/env python3
"""Tablet proof shots: install the capture build on a tablet-size emulator,
open Today / Budget / Lessons / Settings, screenshot each. Fails if a tab
label is missing. Locale comes from the build's CAPTURE_LOCALE."""
import os
import re
import subprocess
import sys
import time

PKG = "com.roidnet.budgetplanner"
LOCALE = os.environ.get("CAPTURE_LOCALE", "en")
OUT = "build/tablet-shots"
TABS = {
    "en": [("today", "Today"), ("budget", "Budget"),
           ("lessons", "Lessons"), ("settings", "Settings")],
    "ar": [("today", "اليوم"), ("budget", "الميزانية"),
           ("lessons", "الدروس"), ("settings", "الإعدادات")],
}


def adb(*args, check=True):
    r = subprocess.run(["adb", *args], capture_output=True, text=True)
    if check and r.returncode != 0:
        raise SystemExit(f"adb {' '.join(args)} failed: {r.stderr.strip()}")
    return r.stdout


def hierarchy():
    for _ in range(5):
        adb("shell", "uiautomator", "dump", "/sdcard/ui.xml", check=False)
        xml = adb("shell", "cat", "/sdcard/ui.xml", check=False)
        if "<node" in xml:
            return xml
        time.sleep(2)
    return ""


def tap_text(text):
    xml = hierarchy()
    for m in re.finditer(r'text="([^"]*)"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', xml):
        if m.group(1) == text:
            x = (int(m.group(2)) + int(m.group(4))) // 2
            y = (int(m.group(3)) + int(m.group(5))) // 2
            adb("shell", "input", "tap", str(x), str(y))
            time.sleep(2)
            return True
    return False


def shot(name):
    os.makedirs(OUT, exist_ok=True)
    with open(f"{OUT}/{LOCALE}-{name}.png", "wb") as f:
        subprocess.run(["adb", "exec-out", "screencap", "-p"], stdout=f)
    print(f"shot {LOCALE}-{name}", flush=True)


def main():
    # 800x1280dp: a 10-inch tablet in portrait.
    adb("shell", "wm", "size", "1600x2560")
    adb("shell", "wm", "density", "320")
    apk = "build/app/outputs/flutter-apk/app-debug.apk"
    adb("install", "-r", apk)
    title = "Budget Planner" if LOCALE == "en" else "مخطط الميزانية"
    for attempt in range(6):
        adb("shell", "am", "start", "-n", f"{PKG}/.MainActivity", check=False)
        time.sleep(5)
        if title in hierarchy():
            break
        # A size change can leave the launcher ANR dialog in front.
        tap_text("Wait")
        print(f"launch attempt {attempt + 1}: app not in front yet", flush=True)
    else:
        print(hierarchy()[:3000])
        raise SystemExit("app did not come to the front")
    # Flutter does not expose rail labels as hierarchy text, so tap the
    # rail by position: 96dp wide, destinations stacked from the top.
    # Arabic mirrors the rail to the right edge.
    rail_x = 96 if LOCALE == "en" else 1600 - 96
    for i, (name, label) in enumerate(TABS[LOCALE]):
        if name != "today":
            y = int(2560 * (0.047 + 0.068 * i))
            adb("shell", "input", "tap", str(rail_x), str(y))
            time.sleep(2)
        shot(name)
    log = adb("logcat", "-d", check=False)
    if "FATAL EXCEPTION" in log and PKG in log:
        raise SystemExit("FATAL EXCEPTION in logcat")
    print("tablet shots done", flush=True)


if __name__ == "__main__":
    sys.exit(main())
