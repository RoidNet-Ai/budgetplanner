#!/usr/bin/env python3
"""Store text audit/apply: Play + Apple, live vs repo fastlane metadata.
Modes: inspect (read-only) | apply (push repo texts, commit Play with
changesNotSentForReview=false, patch Apple, then read back).
Never prints secrets. Apple 429 stops. Release notes are plain per-locale
text; literal <en-US>/<ar> language tags are flagged as errors.
Env: PACKAGE_NAME, BUNDLE_ID, ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8,
PLAY_SA_JSON (written to play-sa.json by workflow)."""
import hashlib, json, os, re, sys, time
import requests, jwt
from google.oauth2 import service_account
from google.auth.transport.requests import AuthorizedSession

MODE = sys.argv[1] if len(sys.argv) > 1 else "inspect"
PKG = os.environ["PACKAGE_NAME"]; BUNDLE = os.environ["BUNDLE_ID"]
CONTACT = {"contactEmail": "info@roidnet.com", "contactPhone": "+905510185488",
           "contactWebsite": "https://roidnet.com/", "defaultLanguage": "en-US"}
# live locale -> repo folder
if PKG.endswith("securityplusprep"):
    PLAY = {"en-US": "en-US", "ar": "ar", "es-ES": "es-US"}
    IOS = {"en-US": "en-US", "ar-SA": "ar-SA", "es-ES": "es-MX"}
    NOTES_FILE = "docs/store/review_notes.txt"; WHATS = "release_notes.txt"
else:
    PLAY = {"en-US": "en-US", "ar": "ar"}
    IOS = {"en-US": "en-US", "ar-SA": "ar-SA"}
    NOTES_FILE = "docs/store/app-review-notes.txt"; WHATS = "whats_new.txt"
ISSUES = []
def issue(msg): ISSUES.append(msg); print("ISSUE", msg)
def rd(path):
    return open(path, encoding="utf-8").read().strip() if os.path.exists(path) else None
def h(t): return hashlib.sha256((t or "").encode()).hexdigest()[:12]
def check_text(label, t):
    if t is None: issue(f"{label}: missing"); return
    if re.search(r"</?(en-US|ar|ar-SA|es-ES|es-MX)>", t): issue(f"{label}: LANGUAGE_TAG inside text")
    if re.search(r"[٠-٩۰-۹]", t): issue(f"{label}: Arabic-Indic digits")
    if re.search(r"\+\d{9,}", t): issue(f"{label}: phone number as text")
    if re.search(r"lorem ipsum|__[A-Z_]+__|\bTODO\b|\bTBD\b", t): issue(f"{label}: placeholder")
    if re.search(r"the best|#1|number one|guaranteed|ad-free|no ads|الأفضل|مضمون|بدون إعلانات", t, re.I):
        issue(f"{label}: banned claim")
def diff(label, live, repo):
    check_text(label, live)
    same = (live or "").strip() == (repo or "").strip()
    print(f"FIELD {label} live_len={len(live or '')} repo_len={len(repo or '')} "
          f"live_hash={h(live)} repo_hash={h(repo)} match={same}")
    if not same: issue(f"{label}: live != repo")
    return same

# ---------- Play ----------
def play_session():
    c = service_account.Credentials.from_service_account_file(
        "play-sa.json", scopes=["https://www.googleapis.com/auth/androidpublisher"])
    return AuthorizedSession(c)
PB = f"https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{PKG}"
def play_inspect(s, tag):
    e = s.post(PB + "/edits", json={}); print(tag, "PLAY_EDIT", e.status_code)
    eid = e.json()["id"]
    try:
        d = s.get(f"{PB}/edits/{eid}/details"); det = d.json() if d.ok else {}
        print(tag, "PLAY_DETAILS", d.status_code, json.dumps(det, ensure_ascii=False))
        for k, v in CONTACT.items():
            if det.get(k) != v: issue(f"play details {k}={det.get(k)!r} != {v!r}")
        lst = s.get(f"{PB}/edits/{eid}/listings")
        seen = set()
        for item in lst.json().get("listings", []) if lst.ok else []:
            loc = item.get("language"); seen.add(loc); folder = PLAY.get(loc)
            if not folder: issue(f"play listing unexpected locale {loc}"); continue
            M = f"fastlane/metadata/android/{folder}"
            diff(f"play {loc} title", item.get("title"), rd(f"{M}/title.txt"))
            diff(f"play {loc} short", item.get("shortDescription"), rd(f"{M}/short_description.txt"))
            diff(f"play {loc} full", item.get("fullDescription"), rd(f"{M}/full_description.txt"))
            for t in ("icon", "featureGraphic", "phoneScreenshots",
                      "sevenInchScreenshots", "tenInchScreenshots"):
                r = s.get(f"{PB}/edits/{eid}/listings/{loc}/{t}")
                n = len(r.json().get("images", [])) if r.ok else -1
                print(tag, "PLAY_IMAGE", loc, t, r.status_code, "count=", n)
                need = {"icon": 1, "featureGraphic": 1, "phoneScreenshots": 8}.get(t)
                if need and n != need: issue(f"play {loc} {t} count {n} != {need}")
        for loc in PLAY:
            if loc not in seen: issue(f"play listing missing locale {loc}")
        t = s.get(f"{PB}/edits/{eid}/tracks")
        for tr in t.json().get("tracks", []) if t.ok else []:
            for rel in tr.get("releases", []):
                print(tag, "PLAY_TRACK", tr.get("track"), rel.get("status"),
                      rel.get("versionCodes"), rel.get("name"))
                if tr.get("track") == "production":
                    notes = {n.get("language"): n.get("text") for n in rel.get("releaseNotes", [])}
                    for loc, folder in PLAY.items():
                        repo = rd(f"fastlane/metadata/android/{folder}/changelogs/default.txt")
                        diff(f"play {loc} releaseNotes", notes.get(loc), repo)
                        if notes.get(loc) and len(notes[loc]) > 500:
                            issue(f"play {loc} releaseNotes >500")
        v = s.post(f"{PB}/edits/{eid}:validate"); print(tag, "PLAY_VALIDATE", v.status_code, v.text[:500])
    finally:
        s.delete(f"{PB}/edits/{eid}")
def play_apply(s):
    e = s.post(PB + "/edits", json={}); eid = e.json()["id"]
    d = s.get(f"{PB}/edits/{eid}/details"); det = d.json() if d.ok else {}
    det.update(CONTACT)
    r = s.put(f"{PB}/edits/{eid}/details", json=det); print("PLAY_DETAILS_PUT", r.status_code, r.text[:300])
    for loc, folder in PLAY.items():
        M = f"fastlane/metadata/android/{folder}"
        body = {"language": loc, "title": rd(f"{M}/title.txt"),
                "shortDescription": rd(f"{M}/short_description.txt"),
                "fullDescription": rd(f"{M}/full_description.txt")}
        r = s.put(f"{PB}/edits/{eid}/listings/{loc}", json=body)
        print("PLAY_LISTING_PUT", loc, r.status_code, r.text[:300] if not r.ok else "")
        if not r.ok: raise SystemExit(f"play listing {loc} failed")
    t = s.get(f"{PB}/edits/{eid}/tracks/production"); prod = t.json() if t.ok else {}
    releases = prod.get("releases") or []
    if not releases: raise SystemExit("no production release")
    notes = [{"language": loc, "text": rd(f"fastlane/metadata/android/{folder}/changelogs/default.txt")}
             for loc, folder in PLAY.items()]
    for rel in releases: rel["releaseNotes"] = notes
    r = s.put(f"{PB}/edits/{eid}/tracks/production",
              json={"track": "production", "releases": releases})
    print("PLAY_TRACK_PUT", r.status_code, r.text[:500] if not r.ok else "")
    if not r.ok: raise SystemExit("play track put failed")
    v = s.post(f"{PB}/edits/{eid}:validate"); print("PLAY_VALIDATE", v.status_code, v.text[:800])
    r = s.post(f"{PB}/edits/{eid}:commit", params={"changesNotSentForReview": "false"})
    print("PLAY_COMMIT_SEND", r.status_code, r.text[:800])
    if not r.ok and "changesNotSentForReview" in r.text:
        # App is on automatic send; same edit content, commit without param.
        e2 = s.post(PB + "/edits", json={}); eid2 = e2.json()["id"]
        s.put(f"{PB}/edits/{eid2}/details", json=det)
        for loc, folder in PLAY.items():
            M = f"fastlane/metadata/android/{folder}"
            s.put(f"{PB}/edits/{eid2}/listings/{loc}", json={
                "language": loc, "title": rd(f"{M}/title.txt"),
                "shortDescription": rd(f"{M}/short_description.txt"),
                "fullDescription": rd(f"{M}/full_description.txt")})
        s.put(f"{PB}/edits/{eid2}/tracks/production",
              json={"track": "production", "releases": releases})
        r = s.post(f"{PB}/edits/{eid2}:commit")
        print("PLAY_COMMIT_AUTO_SEND_FALLBACK", r.status_code, r.text[:800])
    if not r.ok: raise SystemExit("play commit failed")

# ---------- Apple ----------
API = "https://api.appstoreconnect.apple.com"
def token():
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900,
                       "aud": "appstoreconnect-v1"}, os.environ["ASC_KEY_P8"],
                      algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
def acall(method, path, body=None, **params):
    hdrs = {"Authorization": "Bearer " + token()}
    if body is not None: hdrs["Content-Type"] = "application/json"
    r = requests.request(method, API + path, headers=hdrs, params=params or None,
                         data=None if body is None else json.dumps(body), timeout=120)
    if r.status_code == 429:
        print("APPLE_RATE_LIMIT_429 STOP", method, path); sys.exit(3)
    print("ASC", method, path, "->", r.status_code)
    if r.status_code >= 300: print(" ASC_ERR", r.text[:700])
    return r.status_code, (r.json() if r.content else {})
def agetall(path, **params):
    out, url, first = [], path, True
    while url:
        if first: _, d = acall("GET", url, **params); first = False
        else:
            r = requests.get(url, headers={"Authorization": "Bearer " + token()}, timeout=120)
            if r.status_code == 429: print("APPLE_RATE_LIMIT_429 STOP"); sys.exit(3)
            d = r.json()
        out += d.get("data", []); url = (d.get("links") or {}).get("next")
    return out
def apple_state():
    apps = agetall("/v1/apps", **{"filter[bundleId]": BUNDLE, "limit": 5})
    app = apps[0]; print("APPLE_APP", app["id"], app["attributes"].get("name"),
                          "sku=", app["attributes"].get("sku"),
                          "contentRights=", app["attributes"].get("contentRightsDeclaration"))
    vers = agetall(f"/v1/apps/{app['id']}/appStoreVersions",
                   **{"filter[platform]": "IOS", "limit": 20})
    ver = vers[0]; a = ver["attributes"]
    print("APPLE_VERSION", a.get("versionString"), a.get("appStoreState"),
          "releaseType=", a.get("releaseType"), "copyright=", repr(a.get("copyright")))
    if a.get("releaseType") != "MANUAL": issue("apple releaseType != MANUAL")
    if not a.get("copyright"): issue("apple copyright missing")
    return app, ver
def apple_inspect(tag):
    app, ver = apple_state()
    for info in agetall(f"/v1/apps/{app['id']}/appInfos", limit=10, include='primaryCategory,secondaryCategory'):
        rel = info.get("relationships") or {}
        print(tag, "APPLE_APPINFO", info["attributes"].get("state"),
              "primaryCat=", (rel.get("primaryCategory", {}).get("data") or {}).get("id"),
              "secondaryCat=", (rel.get("secondaryCategory", {}).get("data") or {}).get("id"))
        for loc in agetall(f"/v1/appInfos/{info['id']}/appInfoLocalizations", limit=50):
            la = loc["attributes"]; folder = IOS.get(la.get("locale"))
            print(tag, "APPLE_APPINFO_LOC", la)
            if folder:
                M = f"fastlane/metadata/ios/{folder}"
                diff(f"apple {la['locale']} name", la.get("name"), rd(f"{M}/name.txt"))
                diff(f"apple {la['locale']} subtitle", la.get("subtitle"), rd(f"{M}/subtitle.txt"))
                if la.get("privacyPolicyUrl") != "https://roidnet.com/links/app-privacy.html":
                    issue(f"apple {la['locale']} privacyPolicyUrl wrong")
    st, rd_ = acall("GET", f"/v1/appStoreVersions/{ver['id']}/appStoreReviewDetail")
    ra = (rd_.get("data") or {}).get("attributes") or {}
    print(tag, "APPLE_REVIEW", st, {k: ra.get(k) for k in
          ("contactFirstName", "contactLastName", "contactEmail", "contactPhone", "demoAccountRequired")},
          "notes_len=", len(ra.get("notes") or ""))
    diff("apple review notes", ra.get("notes"), rd(NOTES_FILE))
    for loc in agetall(f"/v1/appStoreVersions/{ver['id']}/appStoreVersionLocalizations", limit=50):
        la = loc["attributes"]; folder = IOS.get(la.get("locale"))
        print(tag, "APPLE_VER_LOC", la.get("locale"), "promo=", repr(la.get("promotionalText")),
              "keywords=", repr(la.get("keywords")), "kw_len=", len(la.get("keywords") or ""),
              "support=", la.get("supportUrl"), "marketing=", la.get("marketingUrl"),
              "whatsNew_len=", len(la.get("whatsNew") or ""))
        if folder:
            M = f"fastlane/metadata/ios/{folder}"
            diff(f"apple {la['locale']} description", la.get("description"), rd(f"{M}/description.txt"))
            diff(f"apple {la['locale']} keywords", la.get("keywords"), rd(f"{M}/keywords.txt"))
            diff(f"apple {la['locale']} promo", la.get("promotionalText"), rd(f"{M}/promotional_text.txt"))
            wn=la.get("whatsNew"); print(tag,"APPLE_WHATSNEW",la.get("locale"),"live_len=",len(wn or ""),"repo_len=",len(rd(f"{M}/{WHATS}") or ""),"(first version: not editable, 409)")
        desc = la.get("description") or ""
        if "Terms of Use (EULA): https://roidnet.com/links/app-terms.html" not in desc and \
           "app-terms.html" not in desc: issue(f"apple {la['locale']} desc missing Terms link")
        if "app-privacy.html" not in desc: issue(f"apple {la['locale']} desc missing Privacy link")
        if len(la.get("keywords") or "") != 100: issue(f"apple {la['locale']} keywords len != 100")
        for sset in agetall(f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets", limit=50):
            shots = agetall(f"/v1/appScreenshotSets/{sset['id']}/appScreenshots", limit=50)
            states = {}
            for sh in shots:
                stt = (sh["attributes"].get("assetDeliveryState") or {}).get("state")
                states[stt] = states.get(stt, 0) + 1
            print(tag, "APPLE_SHOTS", la.get("locale"),
                  sset["attributes"].get("screenshotDisplayType"), len(shots), states)
            if len(shots) != 10: issue(f"apple {la['locale']} {sset['attributes'].get('screenshotDisplayType')} shots != 10")
        pls = agetall(f"/v1/appStoreVersionLocalizations/{loc['id']}/placements", limit=50)
        types = sorted({p["attributes"].get("placementType") for p in pls})
        print(tag, "APPLE_PLACEMENTS", la.get("locale"), types, "count=", len(pls))
        for need in ("PRODUCT_PAGE_HEADER_ASSET", "APP_STORE_SEARCH_RESULTS_ASSET"):
            if need not in types: issue(f"apple {la['locale']} placement missing {need}")
    st, d = acall("GET", f"/v2/appAvailabilities/{app['id']}")
    print(tag, "APPLE_AVAILABILITY", st, (d.get("data") or {}).get("attributes"))
    if (d.get("data") or {}).get("id"):
        tas = agetall(f"/v2/appAvailabilities/{d['data']['id']}/territoryAvailabilities", limit=200)
        av = sum(1 for t in tas if t["attributes"].get("available"))
        print(tag, "APPLE_TERRITORIES", av, "/", len(tas))
        if av != len(tas): issue("apple territories not all available")

def apple_apply():
    app, ver = apple_state(); a = ver["attributes"]
    attrs = {}
    if a.get("releaseType") != "MANUAL": attrs["releaseType"] = "MANUAL"
    if not a.get("copyright"): attrs["copyright"] = "2026 RoidNet"
    if attrs:
        acall("PATCH", f"/v1/appStoreVersions/{ver['id']}",
              {"data": {"type": "appStoreVersions", "id": ver["id"], "attributes": attrs}})
    for info in agetall(f"/v1/apps/{app['id']}/appInfos", limit=10, include='primaryCategory,secondaryCategory'):
        rel = info.get("relationships") or {}
        prim = (rel.get("primaryCategory", {}).get("data") or {}).get("id")
        sec = (rel.get("secondaryCategory", {}).get("data") or {}).get("id")
        want_sec = "REFERENCE" if PKG.endswith("securityplusprep") else "EDUCATION"
        if not sec:
            body = {"data": {"type": "appInfos", "id": info["id"], "relationships": {
                "secondaryCategory": {"data": {"type": "appCategories", "id": want_sec}}}}}
            st, _ = acall("PATCH", f"/v1/appInfos/{info['id']}", body)
            print("APPLE_SECONDARY_CATEGORY_PATCH", prim, "->", want_sec, st)
        for loc in agetall(f"/v1/appInfos/{info['id']}/appInfoLocalizations", limit=50):
            la = loc["attributes"]; folder = IOS.get(la.get("locale"))
            if not folder: continue
            M = f"fastlane/metadata/ios/{folder}"
            attrs = {"name": rd(f"{M}/name.txt"), "subtitle": rd(f"{M}/subtitle.txt"),
                     "privacyPolicyUrl": "https://roidnet.com/links/app-privacy.html"}
            st, _ = acall("PATCH", f"/v1/appInfoLocalizations/{loc['id']}",
                          {"data": {"type": "appInfoLocalizations", "id": loc["id"], "attributes": attrs}})
            print("APPLE_APPINFO_LOC_PATCH", la["locale"], st)
    for loc in agetall(f"/v1/appStoreVersions/{ver['id']}/appStoreVersionLocalizations", limit=50):
        la = loc["attributes"]; folder = IOS.get(la.get("locale"))
        if not folder: continue
        M = f"fastlane/metadata/ios/{folder}"
        attrs = {"description": rd(f"{M}/description.txt"), "keywords": rd(f"{M}/keywords.txt"),
                 "promotionalText": rd(f"{M}/promotional_text.txt"),
                 "supportUrl": "https://roidnet.com/", "marketingUrl": "https://roidnet.com/"}
        st, _ = acall("PATCH", f"/v1/appStoreVersionLocalizations/{loc['id']}",
                      {"data": {"type": "appStoreVersionLocalizations", "id": loc["id"], "attributes": attrs}})
        print("APPLE_VER_LOC_PATCH", la["locale"], st)
        if st >= 300: issue(f"apple verLoc patch {la['locale']} -> {st}")
        # whatsNew separately: first versions reject it (409); report, don't fail.
        st, _ = acall("PATCH", f"/v1/appStoreVersionLocalizations/{loc['id']}",
                      {"data": {"type": "appStoreVersionLocalizations", "id": loc["id"],
                                "attributes": {"whatsNew": rd(f"{M}/{WHATS}")}}})
        print("APPLE_WHATSNEW_PATCH", la["locale"], st)
        if st >= 300: issue(f"apple whatsNew patch {la['locale']} -> {st} (repo text kept)")
    st, d = acall("GET", f"/v1/appStoreVersions/{ver['id']}/appStoreReviewDetail")
    ra = (d.get("data") or {}); rid = ra.get("id")
    if rid:
        cur = ra.get("attributes") or {}
        attrs = {k: cur.get(k) for k in ("contactFirstName", "contactLastName",
                 "contactEmail", "contactPhone", "demoAccountRequired") if cur.get(k) is not None}
        attrs["notes"] = rd(NOTES_FILE)
        attrs["contactPhone"] = "+905510185488"
        attrs["contactEmail"] = "info@roidnet.com"
        st, _ = acall("PATCH", f"/v1/appStoreReviewDetails/{rid}",
                      {"data": {"type": "appStoreReviewDetails", "id": rid, "attributes": attrs}})
        print("APPLE_REVIEW_NOTES_PATCH", st)
        if st >= 300: issue(f"apple review notes patch -> {st}")

def main():
    s = play_session()
    if MODE == "apply":
        play_apply(s); apple_apply()
        print("=== READBACK ==="); ISSUES.clear()
        play_inspect(s, "AFTER"); apple_inspect("AFTER")
    else:
        play_inspect(s, "LIVE"); apple_inspect("LIVE")
    print("ISSUES_TOTAL", len(ISSUES))
    for i in ISSUES: print(" -", i)
    return 0
if __name__ == "__main__":
    sys.exit(main())
