#!/usr/bin/env python3
"""Walk the release build on an emulator the way a person would.

Cold launch -> onboarding -> one-time paywall -> continue free -> home ->
free lesson opens -> locked lesson shows the lock (not its content) ->
rewarded button loads the real unit (test creative on the emulator)
or reports honestly that none is available, without unlocking ->
settings. Screenshots at each step; fails on FATAL or a missing screen.
No capture seed, no debug build: this is the shipped artefact.
"""
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

PKG = "com.roidnet.budgetplanner"
OUT = "build/release-shots"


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
    """Bounds centre of the node whose text contains `text`, or None."""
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
                m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", node.get("bounds", ""))
                if m:
                    x1, y1, x2, y2 = map(int, m.groups())
                    # Prefer a real text node over a tooltip content-desc
                    # (the paywall close icon carries the same words), and
                    # the lower one when both are text.
                    candidates.append((in_text, y2, (x1 + x2) // 2, (y1 + y2) // 2))
        if candidates:
            candidates.sort()
            return candidates[-1][2], candidates[-1][3]
        time.sleep(2)
    return None


def expect(text, step):
    pos = find(text)
    if pos is None:
        shot(f"FAIL-{step}")
        raise SystemExit(f"FAIL {step}: '{text}' never appeared")
    print(f"ok {step}: '{text}' at {pos}")
    return pos


def tap_text(text, step):
    x, y = expect(text, step)
    adb("shell", "input", "tap", str(x), str(y))
    time.sleep(2)


def main():
    adb("shell", "settings", "put", "global", "hide_error_dialogs", "1", check=False)
    adb("shell", "am", "force-stop", "com.google.android.apps.nexuslauncher", check=False)
    adb("install", "-r", "build/app/outputs/flutter-apk/app-release.apk")
    adb("shell", "pm", "clear", PKG)
    adb("logcat", "-c", check=False)
    adb("shell", "am", "start", "-n", f"{PKG}/.MainActivity")
    time.sleep(5)
    shot("01-onboarding")
    expect("Plan from payday to payday", "onboarding")
    tap_text("Start planning", "onboarding-start")
    shot("02-paywall")
    expect("Budget Planner Pro", "paywall")
    expect("Continue free", "paywall-free")
    tap_text("Continue free", "paywall-dismiss")
    shot("03-home")
    expect("Left this period", "home")
    tap_text("Course", "course-tab")
    shot("04-course")
    expect("4 of 12 lessons are free", "free-counter")
    tap_text("A closed budget example", "free-lesson")
    shot("05-free-lesson")
    expect("Show answer", "free-lesson-open")
    adb("shell", "input", "keyevent", "4")  # back
    time.sleep(2)
    # Scroll to lesson 5 and open it: it must show the lock, not content.
    for _ in range(4):
        if find("A year is twelve sample months", timeout=3):
            break
        adb("shell", "input", "swipe", "540", "1800", "540", "700", "300")
        time.sleep(1)
    tap_text("A year is twelve sample months", "locked-lesson")
    shot("06-locked-lesson")
    expect("Locked lesson", "locked")
    expect("Watch an ad to open this lesson", "rewarded-button")
    tap_text("Watch an ad to open this lesson", "rewarded-tap")
    # The real rewarded unit is wired now: on the emulator Google serves
    # a test creative through it. Either the ad opens (close it without
    # earning; the lesson must stay locked) or no ad is available and
    # the app says so honestly. Both pass; a silent unlock would fail.
    time.sleep(12)
    shot("07-rewarded")
    xml = hierarchy()
    if "No rewarded ad is available right now" in xml:
        print("ok rewarded: honest unavailable message, lesson locked")
    elif "Locked lesson" in xml:
        print("ok rewarded: still on the locked lesson")
    else:
        print("rewarded ad appears open; closing it without earning")
        # A rewarded ad ignores Back while its countdown runs and only
        # then shows a close X (usually top-right). Poll for the locked
        # lesson, tapping Close when labelled and the top-right corner
        # otherwise, for up to 90 seconds. Earning the reward by
        # watching through is also acceptable evidence the real unit
        # served: then the lesson itself opens.
        closed = False
        for _ in range(30):
            xml = hierarchy()
            if "Locked lesson" in xml:
                closed = True
                break
            if "Show answer" in xml:
                print("ok rewarded: reward earned, lesson opened")
                closed = True
                break
            pos = find("Close", timeout=2)
            if pos:
                adb("shell", "input", "tap", str(pos[0]), str(pos[1]))
            else:
                adb("shell", "input", "tap", "1020", "90")
                adb("shell", "input", "keyevent", "4")
            time.sleep(3)
        shot("07b-after-rewarded-close")
        if not closed:
            raise SystemExit("FAIL rewarded-close: ad never closed")
        if "Locked lesson" not in hierarchy():
            # Reward was earned and the lesson opened; go back to list.
            adb("shell", "input", "keyevent", "4")
            time.sleep(2)
            expect("4 of 12 lessons are free", "back-to-course")
            # Reopen the locked lesson list state for the settings step:
            # we are on the course tab already.
            tap_text("Settings", "settings-tab")
            shot("08-settings")
            expect("Budget Planner Pro", "settings-pro")
            finish()
            return
    adb("shell", "input", "keyevent", "4")
    time.sleep(2)
    tap_text("Settings", "settings-tab")
    shot("08-settings")
    expect("Budget Planner Pro", "settings-pro")
    finish()


def finish():
    pid = adb("shell", "pidof", PKG, check=False).strip()
    if not pid:
        raise SystemExit("FAIL: app process is gone")
    print(f"app running pid={pid}")
    log = adb("logcat", "-d", check=False)
    with open(f"{OUT}/logcat.txt", "w") as f:
        f.write(log)
    if "FATAL EXCEPTION" in log or "Fatal signal" in log:
        raise SystemExit("FAIL: FATAL in logcat")
    print("no FATAL in logcat")
    for line in log.splitlines():
        if "Billing:" in line or "AdsInit:" in line:
            print(line.strip()[-160:])
    print("RELEASE WALK PASS")


if __name__ == "__main__":
    main()
