#!/usr/bin/env python3
"""Walk the exact release build on an emulator the way a person would.

Clean install -> cold launch -> onboarding one step per page -> first
paywall (record the real store prices the hierarchy shows, or the honest
unavailable message) -> close X -> welcome discount paywall (record
prices; on Android the Play lifetime_discount product is blocked until a
build is uploaded, so its absence is documented, not hidden) -> close ->
Today home (safe to spend today) -> add expense in two steps -> free
savings goal -> second goal locked (Pro) -> month report + CSV export
share sheet -> forecast locked (Pro) -> rewarded entry visible on Today
and on the locked lesson -> settings -> Arabic RTL home. Screenshots at
each step; fails on FATAL or a missing screen. No capture seed, no debug
build: this is the shipped artefact.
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
    print(f"shot {name}", flush=True)


def hierarchy():
    # uiautomator dump fails transiently while a keyboard or animation
    # is settling ("could not get idle state"); retry before believing
    # an empty tree, or a visible dialog reads as missing.
    for _ in range(4):
        adb("shell", "uiautomator", "dump", "/sdcard/ui.xml", check=False)
        xml = adb("shell", "cat", "/sdcard/ui.xml", check=False)
        if "<node" in xml:
            return xml
        time.sleep(2)
    return ""


def nodes():
    xml = hierarchy()
    try:
        root = ET.fromstring(xml)
    except ET.ParseError:
        return []
    out = []
    for node in root.iter("node"):
        m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", node.get("bounds", ""))
        if not m:
            continue
        x1, y1, x2, y2 = map(int, m.groups())
        out.append({
            "text": node.get("text") or "",
            "desc": node.get("content-desc") or "",
            "bounds": (x1, y1, x2, y2),
            "cx": (x1 + x2) // 2,
            "cy": (y1 + y2) // 2,
        })
    return out


def texts():
    out = []
    for n in nodes():
        value = n["text"] or n["desc"]
        if value and value not in out:
            out.append(value)
    return out


def find(text, timeout=30):
    """Bounds centre of the node whose text contains `text`, or None.

    Prefers a real text node over a tooltip content-desc (the paywall
    close icon carries the same words as the Continue free button), and
    the lower one when both are text.
    """
    deadline = time.time() + timeout
    while time.time() < deadline:
        candidates = []
        for n in nodes():
            in_text = text in n["text"]
            in_desc = text in n["desc"]
            if in_text or in_desc:
                candidates.append((in_text, n["bounds"][3], n["cx"], n["cy"]))
        if candidates:
            candidates.sort()
            return candidates[-1][2], candidates[-1][3]
        time.sleep(2)
    return None


def expect(text, step, timeout=30):
    pos = find(text, timeout)
    if pos is None:
        shot(f"FAIL-{step}")
        print("UI_TEXTS", texts(), flush=True)
        raise SystemExit(f"FAIL {step}: '{text}' never appeared")
    print(f"ok {step}: '{text}' at {pos}", flush=True)
    return pos


def tap(x, y):
    adb("shell", "input", "tap", str(x), str(y))
    time.sleep(2)


def tap_text(text, step, timeout=30):
    x, y = expect(text, step, timeout)
    tap(x, y)


def swipe_up():
    adb("shell", "input", "swipe", "540", "1800", "540", "700", "300")
    time.sleep(1)


def swipe_down():
    adb("shell", "input", "swipe", "540", "700", "540", "1800", "300")
    time.sleep(1)


def tap_text_scroll(text, step, tries=6):
    for _ in range(tries):
        pos = find(text, timeout=3)
        if pos:
            tap(*pos)
            print(f"ok {step}: tapped '{text}'", flush=True)
            return
        swipe_up()
    shot(f"FAIL-{step}")
    print("UI_TEXTS", texts(), flush=True)
    raise SystemExit(f"FAIL {step}: '{text}' never appeared after scrolling")


def back():
    adb("shell", "input", "keyevent", "4")
    time.sleep(2)


def tap_close_x(step):
    """Tap the paywall X: the topmost node described as Continue free."""
    deadline = time.time() + 20
    while time.time() < deadline:
        cands = [n for n in nodes()
                 if "Continue free" in n["desc"] and n["bounds"][1] < 400]
        if cands:
            n = min(cands, key=lambda c: c["bounds"][1])
            tap(n["cx"], n["cy"])
            print(f"ok {step}: tapped close X at {n['cx']},{n['cy']}", flush=True)
            return
        time.sleep(2)
    shot(f"FAIL-{step}")
    raise SystemExit(f"FAIL {step}: close X never appeared")


PRICE_RE = re.compile(r"(\$|€|£|USD|SAR|AED|TRY)\s?\d|\d+[.,]\d{2}\s?(\$|€|£)")


def collect_paywall(label, shot_prefix):
    """Wait for store packages (or the honest unavailable text), scroll
    through the whole paywall collecting every visible text, and print
    the price lines actually shown. Returns the union of texts."""
    seen = []
    deadline = time.time() + 45
    while time.time() < deadline:
        ts = texts()
        if any(PRICE_RE.search(t) for t in ts) or \
                any("Plans are not available" in t for t in ts):
            break
        time.sleep(3)
    shot(f"{shot_prefix}a")
    for i in range(4):
        for t in texts():
            if t not in seen:
                seen.append(t)
        swipe_up()
        shot(f"{shot_prefix}{chr(98 + i)}")
    for t in texts():
        if t not in seen:
            seen.append(t)
    prices = [t for t in seen if PRICE_RE.search(t)]
    plans = [t for t in seen if any(k in t for k in
             ("Weekly", "Monthly", "Yearly", "Lifetime"))]
    print(f"{label}_PLANS {plans}", flush=True)
    print(f"{label}_PRICES {prices}", flush=True)
    print(f"{label}_UNAVAILABLE "
          f"{any('Plans are not available' in t for t in seen)}", flush=True)
    print(f"{label}_TEXTS {seen}", flush=True)
    return seen


def dismiss_fullscreen_ad_if_any(step):
    """An interstitial/app-open may appear after returning from a share
    sheet or ad. Close it if the app's own screens are not visible."""
    ts = texts()
    if any("Safe to spend today" in t or "Settings" in t or
           "Month report" in t or "Locked lesson" in t for t in ts):
        return
    print(f"note {step}: possible fullscreen ad, texts={ts[:12]}", flush=True)
    for _ in range(10):
        pos = find("Close", timeout=2)
        if pos:
            tap(*pos)
        else:
            tap(1020, 90)
            back()
        ts = texts()
        if any("Safe to spend today" in t or "Settings" in t for t in ts):
            print(f"ok {step}: fullscreen ad closed", flush=True)
            return
        time.sleep(2)


def main():
    adb("shell", "settings", "put", "global", "hide_error_dialogs", "1",
        check=False)
    adb("install", "-r", "build/app/outputs/flutter-apk/app-release.apk")
    adb("shell", "pm", "clear", PKG)
    dump = adb("shell", "dumpsys", "package", PKG, check=False)
    for line in dump.splitlines():
        if "versionName" in line or "versionCode" in line:
            print("APK", line.strip(), flush=True)
    adb("logcat", "-c", check=False)
    # Icon proof: the real icon on the emulator launcher drawer.
    adb("shell", "input", "keyevent", "3")  # HOME
    time.sleep(4)
    adb("shell", "input", "swipe", "540", "1800", "540", "600", "300")
    time.sleep(3)
    for _ in range(3):
        if find("Budget Planner", timeout=3):
            break
        swipe_down()
        time.sleep(1)
    shot("00-launcher-drawer")
    print("LAUNCHER_HAS_BUDGET_PLANNER",
          find("Budget Planner", timeout=3) is not None, flush=True)
    print("LAUNCHER_TEXTS", texts()[:40], flush=True)
    adb("shell", "am", "start", "-n", f"{PKG}/.MainActivity")
    time.sleep(5)

    # Onboarding, one step per page.
    shot("01-onboarding-step1")
    expect("Know what you can spend today", "onboarding-step1")
    tap_text("Next", "onboarding-next1")
    shot("02-onboarding-step2")
    expect("Your payday and currency", "onboarding-step2")
    tap_text("Next", "onboarding-next2")
    shot("03-onboarding-step3")
    expect("You are ready", "onboarding-step3")
    tap_text("Start", "onboarding-start")

    # First paywall, then close X -> welcome discount paywall.
    expect("Budget Planner Pro", "paywall-first")
    collect_paywall("PAYWALL_FIRST", "04-paywall-first-")
    tap_close_x("paywall-first-close-x")
    expect("Welcome offer", "paywall-welcome")
    welcome = collect_paywall("PAYWALL_WELCOME", "05-paywall-welcome-")
    print("WELCOME_YEARLY_DISCOUNT_PLAN "
          f"{any('Yearly · welcome price' in t for t in welcome)}",
          flush=True)
    print("WELCOME_LIFETIME_DISCOUNT_PLAN "
          f"{any('Lifetime · welcome price' in t for t in welcome)}",
          flush=True)
    # Close the welcome offer (Continue free button, lowest text node).
    tap_text_scroll("Continue free", "paywall-welcome-close")

    # Today home; give the banner time to load above the nav bar.
    expect("Safe to spend today", "home")
    shot("06-home")
    time.sleep(15)
    shot("06b-home-banner")
    print("HOME_TEXTS", texts(), flush=True)

    # Add an expense in two steps: amount, then category.
    tap_text("Add an expense", "add-expense-open")
    expect("How much?", "add-expense-amount")
    adb("shell", "input", "text", "12.50")
    time.sleep(1)
    shot("07-add-expense-amount")
    tap_text("Next", "add-expense-next")
    expect("Which category?", "add-expense-category")
    shot("08-add-expense-category")
    tap_text("Food and groceries", "add-expense-save")
    expect("Safe to spend today", "home-after-expense")
    shot("08b-home-after-expense")

    # One free savings goal.
    tap_text_scroll("Savings goals", "goals-open")
    expect("One goal is free", "goals-intro")
    shot("09-goals-empty")
    tap_text_scroll("Add a goal", "goal-add-open")
    expect("Add a goal", "goal-dialog")
    adb("shell", "input", "text", "Trip")
    time.sleep(1)
    back()  # hide keyboard only; dialog stays
    pos = find("Target amount", timeout=5)
    if pos:
        tap(*pos)
    else:
        print("goal target label not in hierarchy; tapping field area",
              flush=True)
        tap(540, 1210)
    adb("shell", "input", "text", "500")
    time.sleep(1)
    back()  # hide keyboard only; dialog stays
    shot("09b-goal-dialog")
    pos = find("Save", timeout=5)
    if pos:
        tap(*pos)
    else:
        tap(725, 1560)
    expect("Trip", "goal-created")
    shot("09c-goal-created")

    # A second goal is Pro: locked message + paywall, never silent.
    tap_text_scroll("Add a goal", "goal-second-open")
    expect("Budget Planner Pro", "goal-second-locked-paywall")
    shot("10-goal-second-locked")
    tap_close_x("goal-second-paywall-close")
    expect("Savings goals", "back-to-goals")
    back()

    # Month report and free CSV export (share sheet).
    expect("Safe to spend today", "home-before-reports", timeout=10) \
        if find("Safe to spend today", timeout=3) else swipe_down()
    tap_text_scroll("Month report", "reports-open")
    expect("Export CSV (free)", "reports-csv-button")
    shot("11-reports")
    tap_text_scroll("Export CSV (free)", "reports-csv-tap")
    time.sleep(4)
    shot("12-csv-share-sheet")
    print("CSV_SHARE_TEXTS", texts(), flush=True)
    back()
    dismiss_fullscreen_ad_if_any("after-csv")
    if find("Export CSV (free)", timeout=3):
        back()

    # Forecast is Pro-locked for a free user.
    tap_text_scroll("Cash-flow forecast", "forecast-open")
    expect("The forecast is part of Pro", "forecast-locked")
    shot("13-forecast-locked")
    back()

    # Course: native ad at the free/locked boundary, then three free
    # lessons; the third completion is the interstitial's natural break.
    tap_text("Course", "course-tab")
    expect("4 of 12 lessons are free", "course-free-counter")
    shot("13b-course")
    for _ in range(3):
        swipe_up()
    time.sleep(6)
    shot("13c-course-native")
    print("COURSE_TEXTS", texts(), flush=True)
    for _ in range(4):
        if find("A closed budget example", timeout=3):
            break
        swipe_down()
    tap_text_scroll("A closed budget example", "lesson1-open")
    expect("Show answer", "lesson1")
    for i in range(3):
        tap_text("Next lesson", f"lesson-next-{i + 1}")
        time.sleep(3)
        shot(f"13d-after-lesson-{i + 1}")
        ts = texts()
        if not any("Show answer" in t or "Lesson" in t for t in ts):
            print(f"interstitial appears after lesson {i + 1}; closing",
                  flush=True)
            for _ in range(10):
                if any("Show answer" in t for t in texts()):
                    break
                pos = find("Close", timeout=2)
                if pos:
                    tap(*pos)
                else:
                    tap(1020, 90)
                    back()
                time.sleep(2)
    back()
    tap_text("Today", "today-tab-after-course")

    # Rewarded entry: visible on Today before any quota is exhausted,
    # and on the locked lesson it opens.
    for _ in range(4):
        if find("Open one more lesson free", timeout=3):
            break
        swipe_down()
    shot("14-home-rewarded-entry")
    tap_text_scroll("Open one more lesson free", "rewarded-entry-tap")
    expect("Locked lesson", "locked-lesson")
    expect("Watch an ad to open this lesson", "rewarded-button")
    shot("14b-locked-lesson-rewarded")
    tap_text("Watch an ad to open this lesson", "rewarded-tap")
    time.sleep(12)
    shot("14c-rewarded")
    xml_texts = texts()
    if any("No rewarded ad is available" in t for t in xml_texts):
        print("ok rewarded: honest unavailable message, lesson locked",
              flush=True)
    elif any("Locked lesson" in t for t in xml_texts):
        print("ok rewarded: still on the locked lesson", flush=True)
    else:
        print("rewarded ad appears open; closing it", flush=True)
        closed = False
        for _ in range(30):
            ts = texts()
            if any("Locked lesson" in t for t in ts):
                closed = True
                break
            if any("Show answer" in t for t in ts):
                print("ok rewarded: reward earned, lesson opened", flush=True)
                closed = True
                break
            pos = find("Close", timeout=2)
            if pos:
                tap(*pos)
            else:
                tap(1020, 90)
                back()
            time.sleep(3)
        shot("14d-after-rewarded-close")
        if not closed:
            raise SystemExit("FAIL rewarded-close: ad never closed")
    # Back to the tab shell.
    for _ in range(3):
        if find("Settings", timeout=3) and find("Today", timeout=3):
            break
        back()
        dismiss_fullscreen_ad_if_any("after-rewarded")

    # Settings, then Arabic RTL.
    tap_text("Settings", "settings-tab")
    expect("Language", "settings")
    shot("15-settings")
    # Free backup/restore and store subscription management are visible
    # in Settings (competitor-gap fixes), not buried or paywalled.
    tap_text_scroll("Export backup file", "settings-backup-visible") \
        if False else None
    for _ in range(4):
        if find("Export backup file", timeout=3):
            break
        swipe_up()
    expect("Backup and restore (free)", "settings-backup-title")
    expect("Restore from backup file", "settings-backup-restore")
    shot("15a-settings-backup")
    for _ in range(4):
        if find("Manage or cancel subscription", timeout=3):
            break
        swipe_up()
    expect("Manage or cancel subscription", "settings-manage-subscription")
    expect("Restore purchases", "settings-restore-purchases")
    shot("15b-settings-subscription")
    for _ in range(4):
        if find("العربية", timeout=3):
            break
        swipe_down()
    tap_text("العربية", "settings-arabic")
    time.sleep(2)
    shot("15c-settings-arabic")
    print("ARABIC_SETTINGS_TEXTS", texts(), flush=True)
    tap_text("اليوم", "arabic-today-tab")
    expect("آمن للإنفاق اليوم", "arabic-home")
    time.sleep(8)
    shot("16-home-arabic")
    arabic_texts = texts()
    print("ARABIC_HOME_TEXTS", arabic_texts, flush=True)
    bad = [t for t in arabic_texts if any("\u0660" <= ch <= "\u0669" for ch in t)]
    print("ARABIC_INDIC_DIGITS_ON_HOME", bad, flush=True)
    if bad:
        raise SystemExit(f"FAIL latin-digits: Arabic-Indic digits on home {bad}")
    print("ok latin-digits: Arabic home uses 0-9 only", flush=True)

    finish()


def finish():
    pid = adb("shell", "pidof", PKG, check=False).strip()
    if not pid:
        raise SystemExit("FAIL: app process is gone")
    print(f"app running pid={pid}", flush=True)
    log = adb("logcat", "-d", check=False)
    with open(f"{OUT}/logcat.txt", "w") as f:
        f.write(log)
    if "FATAL EXCEPTION" in log or "Fatal signal" in log:
        raise SystemExit("FAIL: FATAL in logcat")
    print("no FATAL in logcat", flush=True)
    for line in log.splitlines():
        if "Billing:" in line or "AdsInit:" in line:
            print(line.strip()[-200:], flush=True)
    print("RELEASE WALK PASS", flush=True)


if __name__ == "__main__":
    main()
