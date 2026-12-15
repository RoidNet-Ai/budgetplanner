#!/usr/bin/env python3
"""Prove an ad is actually served on a device.

Cold launch -> onboarding -> one-time paywall -> continue free -> home,
where the banner lives. The first version of this check waited for the
banner on the onboarding screen, where no banner exists, and timed out
while interstitial and app-open had already loaded. Waits for the SDK
ready line and the banner-loaded line in logcat, screenshots before and
after, and fails if either never arrives.
"""
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

PKG = "com.roidnet.budgetplanner"
OUT = "build/ads-shots"


def adb(*args, check=True):
    r = subprocess.run(["adb", *args], capture_output=True, text=True)
    if check and r.returncode != 0:
        raise SystemExit(f"adb {' '.join(args)} failed: {r.stderr.strip()}")
    return r.stdout


def shot(name):
    subprocess.run(f"mkdir -p {OUT}", shell=True)
    with open(f"{OUT}/{name}.png", "wb") as f:
        subprocess.run(["adb", "exec-out", "screencap", "-p"], stdout=f)
    print(f"shot {name}")


def hierarchy():
    adb("shell", "uiautomator", "dump", "/sdcard/ui.xml", check=False)
    return adb("shell", "cat", "/sdcard/ui.xml", check=False)


def find(text, timeout=30):
    deadline = time.time() + timeout
    while time.time() < deadline:
        xml = hierarchy()
        try:
            root = ET.fromstring(xml)
        except ET.ParseError:
            time.sleep(2)
            continue
        candidates = []
        for node in root.iter("node"):
            in_text = text in (node.get("text") or "")
            in_desc = text in (node.get("content-desc") or "")
            if in_text or in_desc:
                m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]",
                             node.get("bounds", ""))
                if m:
                    x1, y1, x2, y2 = map(int, m.groups())
                    candidates.append(
                        (in_text, y2, (x1 + x2) // 2, (y1 + y2) // 2))
        if candidates:
            candidates.sort()
            return candidates[-1][2], candidates[-1][3]
        time.sleep(2)
    return None


def tap_text(text, step):
    pos = find(text)
    if pos is None:
        shot(f"FAIL-{step}")
        raise SystemExit(f"FAIL {step}: '{text}' never appeared")
    print(f"ok {step}: '{text}' at {pos}")
    adb("shell", "input", "tap", str(pos[0]), str(pos[1]))
    time.sleep(2)


def wait_log(needle, timeout, step):
    deadline = time.time() + timeout
    while time.time() < deadline:
        if needle in adb("logcat", "-d", check=False):
            print(f"ok {step}: '{needle}' in logcat")
            return
        time.sleep(3)
    log = adb("logcat", "-d", check=False)
    for line in log.splitlines():
        if "AdsInit" in line:
            print(line.strip()[-200:])
    raise SystemExit(f"FAIL {step}: '{needle}' never appeared in logcat")


def main():
    adb("shell", "settings", "put", "global", "hide_error_dialogs", "1",
        check=False)
    adb("shell", "am", "force-stop",
        "com.google.android.apps.nexuslauncher", check=False)
    adb("install", "-r", "build/app/outputs/flutter-apk/app-debug.apk")
    adb("shell", "pm", "clear", PKG)
    adb("logcat", "-c", check=False)
    adb("shell", "am", "start", "-n", f"{PKG}/.MainActivity")
    time.sleep(5)
    shot("00_before")
    tap_text("Start planning", "onboarding-start")
    tap_text("Continue free", "paywall-dismiss")
    wait_log("AdsInit: ready", 150, "ads-ready")
    wait_log("AdsInit: banner loaded", 150, "banner-loaded")
    time.sleep(3)
    shot("01_home_with_ad")
    log = adb("logcat", "-d", check=False)
    for line in log.splitlines():
        if "AdsInit:" in line:
            print(line.strip()[-200:])
    if "FATAL EXCEPTION" in log:
        raise SystemExit("FAIL: FATAL in logcat")
    print("ADS SERVE PASS")


if __name__ == "__main__":
    main()
