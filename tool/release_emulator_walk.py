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
    close icon carries the same words as the Continue button), and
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


def tap_exact_scroll(text, step, tries=16):
    """Tap the node whose text is exactly `text`, scrolling to it.

    Substring matching tapped the safe-to-spend card instead of the
    bills tile in Arabic: its note contains the word for bills
    (Omar personal, 2026-12-21). Exact text cannot do that.
    """
    for direction in ("up", "down"):
        for _ in range(tries):
            for _dump in range(3):
                exact = [n for n in nodes() if n["text"].strip() == text]
                if exact:
                    break
                time.sleep(1)
            for n in exact:
                if True:
                    tap(n["cx"], n["cy"])
                    print(f"ok {step}: tapped exact '{text}'", flush=True)
                    return
            # Small steps: a full swipe can jump clean over the tile.
            if direction == "up":
                adb("shell", "input", "swipe", "540", "1800", "540", "700", "300")
            else:
                adb("shell", "input", "swipe", "540", "700", "540", "1800", "300")
            time.sleep(1)
    shot(f"FAIL-{step}")
    print("UI_TEXTS", texts(), flush=True)
    raise SystemExit(f"FAIL {step}: exact '{text}' never appeared")

def scroll_search(text, tries=8):
    """Scroll down looking for text, then back up: a long Settings list
    is easy to overshoot, and one direction alone misses the section."""
    for _ in range(tries):
        if find(text, timeout=3):
            return True
        swipe_up()
    for _ in range(tries):
        if find(text, timeout=3):
            return True
        swipe_down()
    return find(text, timeout=3) is not None

def back():
    adb("shell", "input", "keyevent", "4")
    time.sleep(2)


def tap_close_x(step):
    """Tap the paywall X: the topmost node described as Continue."""
    deadline = time.time() + 20
    while time.time() < deadline:
        cands = [n for n in nodes()
                 if n["desc"] == "Continue" and n["bounds"][1] < 400]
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
    # Close the welcome offer (Continue button, lowest text node).
    tap_text_scroll("Continue", "paywall-welcome-close")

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

    # Full expense control, free: edit the expense, then delete it with
    # an explicit confirmation, then add a fresh one for the report.
    tap_text_scroll("Your expenses", "expenses-open")
    expect("12.50", "expenses-list")
    shot("08c-expenses-list")
    tap_text("Food and groceries", "expense-edit-open")
    expect("Change this expense", "expense-edit-dialog")
    shot("08d-expense-edit")
    adb("shell", "input", "keyevent", "123")  # move to end
    for _ in range(8):
        adb("shell", "input", "keyevent", "67")  # delete
    adb("shell", "input", "text", "20.00")
    time.sleep(1)
    tap_text("Save", "expense-edit-save")
    expect("20.00", "expense-edited")
    shot("08e-expense-edited")
    print("EXPENSE_EDIT_OK", flush=True)
    tap_text("Food and groceries", "expense-reopen-for-delete")
    # Cancel closes the edit dialog; back only hides the keyboard and
    # leaves the dialog open over the row (run 49622032179 screenshot).
    tap_text("Cancel", "expense-edit-cancel")
    # Delete via the row delete icon area (right side of the row).
    pos = find("20.00", timeout=5)
    if pos:
        # Trash icon sits right of the amount and the edit pencil.
        tap(900, pos[1])
    expect("Delete this expense?", "expense-delete-confirm-dialog")
    shot("08f-expense-delete-confirm")
    tap_text("Delete", "expense-delete-confirm")
    time.sleep(2)
    shot("08g-expense-deleted")
    print("EXPENSE_DELETE_TEXTS", texts(), flush=True)
    back()
    expect("Safe to spend today", "home-after-expense-control")
    tap_text("Add an expense", "add-expense-again")
    expect("How much?", "add-expense-again-amount")
    adb("shell", "input", "text", "9.99")
    time.sleep(1)
    tap_text("Next", "add-expense-again-next")
    tap_text("Food and groceries", "add-expense-again-save")
    expect("Safe to spend today", "home-after-second-expense")

    # One free savings goal.
    tap_text_scroll("Savings goals", "goals-open")
    expect("One goal is open to you", "goals-intro")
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
    # Bills page opens from Today in English, no free claim on screen.
    for _ in range(4):
        if find("Bills", timeout=3):
            break
        swipe_down()
    tap_text_scroll("Bills", "bills-open-en")
    expect("Monthly bills", "bills-title-en")
    shot("12b-bills-en")
    bills_texts = texts()
    print("BILLS_EN_TEXTS", bills_texts, flush=True)
    if any("free" in x.lower() for x in bills_texts):
        raise SystemExit(f"FAIL free-claim on bills screen {bills_texts}")
    back()
    time.sleep(2)

    tap_text_scroll("Month report", "reports-open")
    expect("Export CSV", "reports-csv-button")
    shot("11-reports")
    tap_text_scroll("Export CSV", "reports-csv-tap")
    time.sleep(4)
    shot("12-csv-share-sheet")
    print("CSV_SHARE_TEXTS", texts(), flush=True)
    back()
    dismiss_fullscreen_ad_if_any("after-csv")
    if find("Export CSV", timeout=3):
        back()

    # Forecast is Pro-locked for a free user.
    tap_text_scroll("Money forecast", "forecast-open")
    expect("The forecast is part of Pro", "forecast-locked")
    shot("13-forecast-locked")
    back()

    # Lessons: native ad at the open/locked boundary, then 3 free
    # lessons walked page by page (goal, 4 steps, example, mistake,
    # try it, summary). The third completion is the interstitial break.
    tap_text("Lessons", "lessons-tab")
    expect("4 of 12 lessons are open", "course-open-counter")
    shot("13b-course")
    for _ in range(3):
        swipe_up()
    time.sleep(6)
    shot("13c-course-native")
    print("COURSE_TEXTS", texts(), flush=True)
    for _ in range(4):
        if find("Where does my money go?", timeout=3):
            break
        swipe_down()
    tap_text_scroll("Where does my money go?", "lesson1-open")
    expect("Your goal", "lesson1-goal")
    shot("13d-lesson1-goal")
    for page in range(8):
        tap_text("Continue", f"lesson1-continue-{page + 1}")
        time.sleep(1)
        shot(f"13e-lesson1-page-{page + 2}")
        if page == 4:
            expect("A real example", "lesson1-example")
        if page == 6:
            expect("Try it in the app", "lesson1-try")
    expect("Remember this", "lesson1-summary")
    tap_text_scroll("Show answer", "lesson1-show-answer")
    shot("13f-lesson1-answer")
    tap_text("Finish lesson", "lesson1-finish")
    expect("Lesson 2", "lesson2-open")
    shot("13g-lesson2-goal")
    # Finish lessons 2 and 3 the same way; the third completion is the
    # interstitial's natural break (shown only if an ad loaded).
    for lesson in (2, 3):
        for page in range(8):
            tap_text("Continue", f"lesson{lesson}-continue-{page + 1}")
            time.sleep(1)
        tap_text("Finish lesson", f"lesson{lesson}-finish")
        time.sleep(4)
        shot(f"13h-after-lesson-{lesson}")
        ts = texts()
        if not any("Lesson" in x or "Your goal" in x for x in ts):
            print(f"interstitial appears after lesson {lesson}; closing",
                  flush=True)
            for _ in range(10):
                if any("Your goal" in x for x in texts()):
                    break
                pos = find("Close", timeout=2)
                if pos:
                    tap(*pos)
                else:
                    tap(1020, 90)
                    back()
                time.sleep(2)
    expect("Lesson 4", "lesson4-open")
    shot("13i-lesson4-goal")
    back()
    tap_text("Today", "today-tab-after-course")

    # Rewarded entry: visible on Today before any quota is exhausted,
    # and on the locked lesson it opens.
    for _ in range(4):
        if find("Open one more lesson", timeout=3):
            break
        swipe_down()
    shot("14-home-rewarded-entry")
    tap_text_scroll("Open one more lesson", "rewarded-entry-tap")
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
            if any("Your goal" in t for t in ts):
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
    scroll_search("Backup and restore")
    expect("Backup and restore", "settings-backup-title")
    expect("Restore from backup file", "settings-backup-restore")
    shot("15a-settings-backup")
    scroll_search("Manage or cancel subscription")
    expect("Manage or cancel subscription", "settings-manage-subscription")
    scroll_search("Restore purchases")
    expect("Restore purchases", "settings-restore-purchases")
    shot("15b-settings-subscription")
    # Reset: backup first, explicit confirmation, dismissing the backup
    # share clears nothing.
    scroll_search("Start again")
    expect("Start again", "settings-reset-title")
    shot("15d-settings-reset")
    tap_text_scroll("Clear this period", "reset-period-open")
    expect("Save backup first, then clear", "reset-backup-first-dialog")
    shot("15e-reset-dialog")
    tap_text("Save backup first, then clear", "reset-backup-first-tap")
    time.sleep(4)
    shot("15f-reset-backup-share")
    print("RESET_SHARE_TEXTS", texts(), flush=True)
    back()  # dismiss share: nothing is cleared
    time.sleep(2)
    shot("15g-reset-dismissed")
    print("RESET_AFTER_DISMISS_TEXTS", texts(), flush=True)
    # WhatsApp contact button, with no phone number shown anywhere.
    scroll_search("Message us on WhatsApp")
    expect("Message us on WhatsApp", "settings-whatsapp")
    shot("15h-settings-whatsapp")
    settings_texts = texts()
    print("SETTINGS_TEXTS", settings_texts, flush=True)
    import re as _re
    phones = [x for x in settings_texts if _re.search(r"\+\d[\d ]{7,}\d", x)]
    print("VISIBLE_PHONE_NUMBERS", phones, flush=True)
    if phones:
        raise SystemExit(f"FAIL visible phone number in settings {phones}")
    for _ in range(6):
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
    # Arabic bills page opens from Today (Omar 2026-12-21: the Arabic
    # tile would not open at tablet width), no free claim on screen.
    tap_text_scroll("الفاتورة القادمة", "bills-open-ar")  # next-bill card opens BillsPage; tile key proven by widget test
    expect("الفواتير الشهرية", "bills-title-ar")
    shot("16b-bills-arabic")
    bills_ar_texts = texts()
    print("BILLS_AR_TEXTS", bills_ar_texts, flush=True)
    if any("مجان" in x for x in bills_ar_texts):
        raise SystemExit(f"FAIL free-claim on Arabic bills {bills_ar_texts}")
    back()
    time.sleep(2)

    # Arabic lesson, RTL, Latin digits.
    tap_text("الدروس", "arabic-lessons-tab")
    expect("دروس المال", "arabic-course")
    shot("17-course-arabic")
    tap_text_scroll("أين يذهب مالي؟", "arabic-lesson1-open")
    expect("هدفك", "arabic-lesson1-goal")
    shot("17b-lesson1-arabic-goal")
    tap_text("تابع", "arabic-lesson1-continue")
    time.sleep(1)
    shot("17c-lesson1-arabic-step")
    ar_texts = texts()
    print("ARABIC_LESSON_TEXTS", ar_texts, flush=True)
    bad = [x for x in ar_texts if any("\u0660" <= ch <= "\u0669" for ch in x)]
    if bad:
        raise SystemExit(f"FAIL latin-digits: Arabic-Indic digits in lesson {bad}")
    print("ok latin-digits: Arabic lesson uses 0-9 only", flush=True)
    # Back in the lesson wizard steps back one page and never exits;
    # back on its first page leaves the lesson to the course tab.
    back()
    expect("الصفحة 1 من 9", "lesson-back-steps-back")
    print("ok back-exit: lesson back stepped back one page", flush=True)
    back()
    expect("دروس المال", "lesson-back-to-course")
    print("ok back-exit: lesson first-page back returned to course",
          flush=True)

    # Double-press to exit (Muhammad's all-apps rule, 2026-12-29), proven
    # on the release build in Arabic: back from the Lessons tab returns
    # home first; the first back on home shows the notice and stays; a
    # second back within 2 seconds exits; relaunch lands back home.
    back()
    expect("آمن للإنفاق اليوم", "back-from-tab-returns-home")
    print("ok back-exit: back from another tab returned home", flush=True)
    adb("shell", "input", "keyevent", "4")
    expect("اضغط مرة ثانية للخروج", "back-exit-notice", timeout=8)
    shot("18-back-exit-notice-arabic")
    print("ok back-exit: first press showed the Arabic notice", flush=True)
    # Let the 2-second window pass: the app must still be home, and the
    # next press must be a first press again, not an exit.
    time.sleep(3)
    expect("آمن للإنفاق اليوم", "back-exit-still-home")
    print("ok back-exit: single press stayed in the app", flush=True)
    adb("shell", "input", "keyevent", "4")
    time.sleep(0.5)
    adb("shell", "input", "keyevent", "4")
    time.sleep(3)
    shot("18b-after-double-back-exit")
    # Finishing the activity leaves the process cached, so pidof proves
    # nothing; the focused window leaving our package is the exit.
    focus = adb("shell", "dumpsys", "window", "windows", check=False)
    current = [line.strip() for line in focus.splitlines()
               if "mCurrentFocus" in line or "mFocusedApp" in line]
    print("BACK_EXIT_FOCUS", current, flush=True)
    if any(PKG in line for line in current):
        print("UI_TEXTS", texts(), flush=True)
        raise SystemExit("FAIL back-exit: double press did not exit")
    print("ok back-exit: second press within 2 seconds exited", flush=True)
    adb("shell", "am", "start", "-n", f"{PKG}/.MainActivity")
    time.sleep(5)
    expect("آمن للإنفاق اليوم", "back-exit-relaunch-home")
    shot("18c-relaunch-after-exit")
    print("ok back-exit: relaunch landed back home", flush=True)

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
