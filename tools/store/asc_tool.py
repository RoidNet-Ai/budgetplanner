#!/usr/bin/env python3
"""App Store Connect products for budgetplanner via the ASC API.

Modes: state | products | verify
Products only: listings/screenshots belong to the store-assets lane and
are never touched here, and nothing is submitted for review. Auth:
ASC_KEY_P8 + ASC_KEY_ID + ASC_ISSUER_ID from env, never printed. One US
base price per product; Apple equalises the other territories.
Pricing: weekly $2.99, monthly $4.99, yearly $24.99, lifetime $49.99.
Welcome offer: yearly_discount $14.99 (subscription, same Pro group),
lifetime_discount $29.99 (non-consumable IAP, like lifetime).
"""
import base64
import hashlib
import json
import os
import sys
import time
import urllib.error
import urllib.request

BUNDLE = "com.roidnet.budgetplanner"
BASE = "https://api.appstoreconnect.apple.com"
SUBS = {
    "budgetplanner_weekly": ("ONE_WEEK", "2.99", "Pro Weekly", "برو أسبوعي"),
    "budgetplanner_monthly": ("ONE_MONTH", "4.99", "Pro Monthly",
                              "برو شهري"),
    "budgetplanner_yearly": ("ONE_YEAR", "24.99", "Pro Yearly",
                             "برو سنوي"),
    "budgetplanner_yearly_discount": ("ONE_YEAR", "14.99",
                                      "Pro Yearly Welcome",
                                      "برو سنوي ترحيبي"),
}
IAPS = {
    "budgetplanner_lifetime": ("49.99", "Pro Lifetime", "برو مدى الحياة"),
    "budgetplanner_lifetime_discount": ("29.99", "Pro Lifetime Welcome",
                                        "برو مدى الحياة ترحيبي"),
}
BENEFIT = {"en-US": "Unlimited goals, forecast, no ads.",
           "ar-SA": "أهداف غير محدودة وتوقّع، بلا إعلانات."}
GROUP_NAME = "Pro"
REVIEW_NOTE = (
    "Unlocks the same Pro entitlement as the other budgetplanner "
    "products: unlimited savings goals, cash-flow forecast, debt payoff "
    "plans, all 12 budgeting lessons open (4 are free) and every ad "
    "removed. One goal, bills, reports and CSV export are free. No "
    "account needed; the paywall is in Settings and on any "
    "locked lesson. RevenueCat validates purchases.")


def b64url(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def token():
    key = os.environ.get("ASC_KEY_P8", "").strip()
    kid = os.environ.get("ASC_KEY_ID", "").strip()
    iss = os.environ.get("ASC_ISSUER_ID", "").strip()
    if not (key and kid and iss):
        print("RESULT missing_secrets",
              [n for n, v in [("ASC_KEY_P8", key), ("ASC_KEY_ID", kid),
                              ("ASC_ISSUER_ID", iss)] if not v])
        sys.exit(1)
    if "BEGIN" not in key:
        key = ("-----BEGIN PRIVATE KEY-----\n" + key +
               "\n-----END PRIVATE KEY-----\n")
    now = int(time.time())
    header = b64url(json.dumps({"alg": "ES256", "kid": kid,
                                "typ": "JWT"}).encode())
    claim = b64url(json.dumps({
        "iss": iss, "iat": now, "exp": now + 1200,
        "aud": "appstoreconnect-v1"}).encode())
    signing = f"{header}.{claim}".encode()
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import ec, utils
    priv = serialization.load_pem_private_key(key.encode(), password=None)
    der = priv.sign(signing, ec.ECDSA(hashes.SHA256()))
    r, s = utils.decode_dss_signature(der)
    sig = r.to_bytes(32, "big") + s.to_bytes(32, "big")
    return f"{header}.{claim}.{b64url(sig)}"


TOKEN = None


def http(method, path, body=None):
    url = path if path.startswith("http") else BASE + path
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method, headers={
        "Authorization": f"Bearer {TOKEN}",
        "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=120) as resp:
            payload = resp.read().decode()
            return resp.status, json.loads(payload or "{}")
    except urllib.error.HTTPError as e:
        payload = e.read().decode(errors="replace")
        try:
            return e.code, json.loads(payload or "{}")
        except json.JSONDecodeError:
            return e.code, {"raw": payload[:400]}


def app_id():
    st, data = http("GET", f"/v1/apps?filter[bundleId]={BUNDLE}")
    apps = data.get("data", [])
    print("APP_LOOKUP", st, [(a["id"], a["attributes"].get("name"))
                             for a in apps])
    if not apps:
        print("RESULT app_not_found")
        sys.exit(1)
    return apps[0]["id"]


def describe(aid):
    st, versions = http("GET", f"/v1/apps/{aid}/appStoreVersions?limit=10")
    for v in versions.get("data", []):
        a = v["attributes"]
        print("VERSION", a.get("versionString"), a.get("appStoreState"),
              a.get("releaseType"))
    st, groups = http("GET", f"/v1/apps/{aid}/subscriptionGroups")
    for g in groups.get("data", []):
        print("GROUP", g["id"], g["attributes"].get("referenceName"))
        st, glocs = http(
            "GET",
            f"/v1/subscriptionGroups/{g['id']}"
            "/subscriptionGroupLocalizations")
        print("GROUP_LOCS", [l["attributes"].get("locale")
                             for l in glocs.get("data", [])])
        st, subs = http(
            "GET", f"/v1/subscriptionGroups/{g['id']}/subscriptions")
        for s in subs.get("data", []):
            a = s["attributes"]
            st, locs = http(
                "GET", f"/v1/subscriptions/{s['id']}"
                "/subscriptionLocalizations")
            st, prices = http(
                "GET", f"/v1/subscriptions/{s['id']}/prices"
                "?include=subscriptionPricePoint,territory&limit=200")
            usa = None
            points = {i["id"]: i for i in prices.get("included", [])
                      if i["type"] == "subscriptionPricePoints"}
            for pr in prices.get("data", []):
                rel = pr.get("relationships", {})
                terr = (rel.get("territory", {}).get("data") or {}).get("id")
                if terr == "USA":
                    pp = points.get(
                        (rel.get("subscriptionPricePoint", {})
                         .get("data") or {}).get("id"), {})
                    usa = pp.get("attributes", {}).get("customerPrice")
            print("VERIFY_SUB", a.get("productId"), a.get("state"),
                  a.get("subscriptionPeriod"), "level",
                  a.get("groupLevel"), "USA", usa,
                  "price_rows", len(prices.get("data", [])),
                  "locs", [l["attributes"].get("locale")
                           for l in locs.get("data", [])],
                  "reviewNote", bool(a.get("reviewNote")))
    st, iaps = http("GET", f"/v1/apps/{aid}/inAppPurchasesV2?limit=50")
    for i in iaps.get("data", []):
        a = i["attributes"]
        st, locs = http(
            "GET", f"/v2/inAppPurchases/{i['id']}"
            "/inAppPurchaseLocalizations")
        st, sched = http(
            "GET", f"/v2/inAppPurchases/{i['id']}/iapPriceSchedule")
        usa = None
        rows = 0
        if sched.get("data"):
            sid = sched["data"]["id"]
            st, manual = http(
                "GET",
                f"/v1/inAppPurchasePriceSchedules/{sid}/manualPrices"
                "?include=inAppPurchasePricePoint,territory&limit=200")
            inc = {x["id"]: x for x in manual.get("included", [])}
            for mp in manual.get("data", []):
                rows += 1
                rel = mp.get("relationships", {})
                pp = inc.get((rel.get("inAppPurchasePricePoint", {})
                              .get("data") or {}).get("id"), {})
                terr = (pp.get("attributes", {}).get("territory")
                        or (rel.get("territory", {}).get("data") or {})
                        .get("id") or territory_of(pp))
                if terr == "USA":
                    usa = pp.get("attributes", {}).get("customerPrice")
        print("VERIFY_IAP", a.get("productId"), a.get("state"),
              a.get("inAppPurchaseType"), "USA", usa,
              "manual_price_rows", rows,
              "locs", [l["attributes"].get("locale")
                       for l in locs.get("data", [])],
              "reviewNote", bool(a.get("reviewNote")))


def state():
    describe(app_id())
    print("RESULT ok")


def getall(path):
    out, url = [], path
    while url:
        st, data = http("GET", url)
        if st >= 400:
            print("GETALL_FAIL", url, st, json.dumps(data)[:200])
            break
        out.extend(data.get("data", []))
        url = (data.get("links") or {}).get("next")
    return out


def price_point(path, usd):
    # Price points paginate from the cheapest; $24.99/$49.99 are pages in.
    for p in getall(f"{path}?filter[territory]=USA&limit=200"):
        if p["attributes"].get("customerPrice") == usd:
            return p["id"]
    print("PRICE_POINT_NOT_FOUND", path, usd)
    return None


def territory_of(point):
    terr = (point.get("attributes", {}).get("territory")
            or (point.get("relationships", {}).get("territory", {})
                .get("data") or {}).get("id"))
    if not terr:
        try:
            pad = "=" * (-len(point["id"]) % 4)
            terr = json.loads(
                base64.urlsafe_b64decode(point["id"] + pad)).get("t")
        except Exception:
            terr = None
    return terr


REVIEW_SHOT = ("fastlane/screenshots/en-US/designed-1179x2556/01.png")


def ensure_review_screenshot(kind, pid, rid):
    """A product stays MISSING_METADATA without a review screenshot.
    Reuse the existing store screenshot file read-only."""
    if kind == "sub":
        get_path = f"/v1/subscriptions/{rid}/appStoreReviewScreenshot"
        post_path = "/v1/subscriptionAppStoreReviewScreenshots"
        type_name = "subscriptionAppStoreReviewScreenshots"
        rel = {"subscription": {"data": {"type": "subscriptions",
                                         "id": rid}}}
    else:
        get_path = f"/v2/inAppPurchases/{rid}/appStoreReviewScreenshot"
        post_path = "/v1/inAppPurchaseAppStoreReviewScreenshots"
        type_name = "inAppPurchaseAppStoreReviewScreenshots"
        rel = {"inAppPurchaseV2": {"data": {"type": "inAppPurchases",
                                            "id": rid}}}
    st, data = http("GET", get_path)
    if st < 400 and data.get("data"):
        print("REVIEW_SHOT_EXISTS", pid)
        return
    root = os.path.dirname(os.path.dirname(os.path.dirname(
        os.path.abspath(__file__))))
    path = os.path.join(root, REVIEW_SHOT)
    if not os.path.exists(path):
        print("REVIEW_SHOT_FILE_MISSING", pid, REVIEW_SHOT)
        return
    raw = open(path, "rb").read()
    st, data = http("POST", post_path, {"data": {
        "type": type_name,
        "attributes": {"fileName": "01.png", "fileSize": len(raw)},
        "relationships": rel}})
    if st >= 400:
        print("REVIEW_SHOT_RESERVE_FAIL", pid, st,
              json.dumps(data)[:200])
        return
    shot = data["data"]
    for op in shot["attributes"].get("uploadOperations", []):
        headers = {h["name"]: h["value"]
                   for h in op.get("requestHeaders", [])}
        chunk = raw[op["offset"]:op["offset"] + op["length"]]
        req = urllib.request.Request(op["url"], data=chunk,
                                     method=op["method"],
                                     headers=headers)
        with urllib.request.urlopen(req, timeout=180) as resp:
            resp.read()
    st, data = http("PATCH", f"{post_path}/{shot['id']}", {"data": {
        "type": type_name, "id": shot["id"],
        "attributes": {"uploaded": True,
                       "sourceFileChecksum": hashlib.md5(raw).hexdigest()}}})
    print("REVIEW_SHOT", pid, st,
          json.dumps(data)[:200] if st >= 400 else "ok")


def territories():
    st, data = http("GET", "/v1/territories?limit=200")
    return [x["id"] for x in data.get("data", [])]


def ensure_availability(kind, pid, rid):
    """Subscriptions/IAPs price nothing until availability is set for
    the territory: USA price POSTs 409 UNSUPPORTED_TERRITORY without it."""
    if kind == "sub":
        get_path = f"/v1/subscriptions/{rid}/subscriptionAvailability"
        post_path = "/v1/subscriptionAvailabilities"
        rel_key, rel_type = "subscription", "subscriptions"
        type_name = "subscriptionAvailabilities"
    else:
        get_path = f"/v2/inAppPurchases/{rid}/inAppPurchaseAvailability"
        post_path = "/v1/inAppPurchaseAvailabilities"
        rel_key, rel_type = "inAppPurchase", "inAppPurchases"
        type_name = "inAppPurchaseAvailabilities"
    st, data = http("GET", get_path)
    if st < 400 and data.get("data"):
        print("AVAILABILITY_EXISTS", pid)
        return
    terr = territories()
    st, data = http("POST", post_path, {"data": {
        "type": type_name,
        "attributes": {"availableInNewTerritories": True},
        "relationships": {
            rel_key: {"data": {"type": rel_type, "id": rid}},
            "availableTerritories": {"data": [
                {"type": "territories", "id": x} for x in terr]},
        }}})
    print("AVAILABILITY_CREATE", pid, len(terr), st,
          json.dumps(data)[:300] if st >= 400 else "ok")


def products():
    aid = app_id()
    st, groups = http("GET", f"/v1/apps/{aid}/subscriptionGroups")
    group = next((g for g in groups.get("data", [])
                  if g["attributes"].get("referenceName") == GROUP_NAME),
                 None)
    if group is None and groups.get("data"):
        group = groups["data"][0]
        print("GROUP_REUSE", group["id"],
              group["attributes"].get("referenceName"))
    if group is None:
        st, data = http("POST", "/v1/subscriptionGroups", {"data": {
            "type": "subscriptionGroups",
            "attributes": {"referenceName": GROUP_NAME},
            "relationships": {"app": {"data": {"type": "apps",
                                               "id": aid}}},
        }})
        print("GROUP_CREATE", st,
              json.dumps(data)[:300] if st >= 400 else "ok")
        if st >= 400:
            return
        group = data["data"]
    gid = group["id"]
    st, glocs = http(
        "GET", f"/v1/subscriptionGroups/{gid}"
        "/subscriptionGroupLocalizations")
    have = {l["attributes"]["locale"] for l in glocs.get("data", [])}
    for locale, name in [("en-US", "Budget Planner Pro"),
                         ("ar-SA", "مخطط الميزانية برو")]:
        if locale not in have:
            st, data = http(
                "POST", "/v1/subscriptionGroupLocalizations",
                {"data": {"type": "subscriptionGroupLocalizations",
                          "attributes": {"locale": locale, "name": name},
                          "relationships": {"subscriptionGroup": {
                              "data": {"type": "subscriptionGroups",
                                       "id": gid}}}}})
            print("GROUP_LOC", locale, st,
                  json.dumps(data)[:200] if st >= 400 else "ok")
    st, subs = http("GET", f"/v1/subscriptionGroups/{gid}/subscriptions")
    have_subs = {s["attributes"]["productId"]: s
                 for s in subs.get("data", [])}
    for pid, (period, usd, en, ar) in SUBS.items():
        sub = have_subs.get(pid)
        if sub is None:
            st, data = http("POST", "/v1/subscriptions", {"data": {
                "type": "subscriptions",
                "attributes": {"name": en, "productId": pid,
                               "subscriptionPeriod": period,
                               "familySharable": False,
                               "reviewNote": REVIEW_NOTE},
                "relationships": {"group": {"data": {
                    "type": "subscriptionGroups", "id": gid}}},
            }})
            print("SUB_CREATE", pid, st,
                  json.dumps(data)[:300] if st >= 400 else "ok")
            if st >= 400:
                continue
            sub = data["data"]
        sid = sub["id"]
        if pid == "budgetplanner_yearly_discount":
            yearly = have_subs.get("budgetplanner_yearly") or {}
            want = (yearly.get("attributes") or {}).get("groupLevel")
            have_level = sub["attributes"].get("groupLevel")
            print("GROUP_LEVEL", pid, "have", have_level, "yearly", want)
            if want is not None and have_level != want:
                st, data = http("PATCH", f"/v1/subscriptions/{sid}",
                                {"data": {"type": "subscriptions",
                                          "id": sid, "attributes": {
                                              "groupLevel": want}}})
                print("GROUP_LEVEL_PATCH", pid, st,
                      json.dumps(data)[:200] if st >= 400 else "ok")
        if not sub["attributes"].get("reviewNote"):
            st, data = http("PATCH", f"/v1/subscriptions/{sid}", {"data": {
                "type": "subscriptions", "id": sid,
                "attributes": {"reviewNote": REVIEW_NOTE}}})
            print("SUB_REVIEW_NOTE", pid, st,
                  json.dumps(data)[:200] if st >= 400 else "ok")
        st, locs = http(
            "GET", f"/v1/subscriptions/{sid}/subscriptionLocalizations")
        have_loc = {l["attributes"]["locale"] for l in locs.get("data", [])}
        for locale, name in [("en-US", en), ("ar-SA", ar)]:
            if locale not in have_loc:
                st, data = http(
                    "POST", "/v1/subscriptionLocalizations",
                    {"data": {"type": "subscriptionLocalizations",
                              "attributes": {
                                  "locale": locale, "name": name,
                                  "description": BENEFIT[locale]},
                              "relationships": {"subscription": {
                                  "data": {"type": "subscriptions",
                                           "id": sid}}}}})
                print("SUB_LOC", pid, locale, st,
                      json.dumps(data)[:200] if st >= 400 else "ok")
        ensure_availability("sub", pid, sid)
        ensure_review_screenshot("sub", pid, sid)
        # Prices: USA base + Apple equalizations for every territory
        # that has no price row yet.
        st, prices = http(
            "GET", f"/v1/subscriptions/{sid}/prices"
            "?include=territory&limit=200")
        have_ter = {(pr.get("relationships", {}).get("territory", {})
                     .get("data") or {}).get("id")
                    for pr in prices.get("data", [])}
        pp = price_point(f"/v1/subscriptions/{sid}/pricePoints", usd)
        if not pp:
            continue
        eq = getall(f"/v1/subscriptionPricePoints/{pp}"
                    "/equalizations?limit=200")
        targets = [(pp, "USA")] + [(e["id"], territory_of(e)) for e in eq]
        created = failed = 0
        for point_id, terr in targets:
            if not terr or terr in have_ter:
                continue
            st2, d2 = http("POST", "/v1/subscriptionPrices", {"data": {
                "type": "subscriptionPrices",
                "attributes": {"startDate": None,
                               "preserveCurrentPrice": False},
                "relationships": {
                    "subscription": {"data": {"type": "subscriptions",
                                              "id": sid}},
                    "subscriptionPricePoint": {"data": {
                        "type": "subscriptionPricePoints",
                        "id": point_id}},
                    "territory": {"data": {"type": "territories",
                                           "id": terr}},
                }}})
            if st2 < 400:
                created += 1
            else:
                failed += 1
                if failed <= 2:
                    print("SUB_PRICE_FAIL", pid, terr, st2,
                          json.dumps(d2)[:200])
        print("SUB_PRICES", pid, "usd", usd, "existing", len(have_ter),
              "created", created, "failed", failed)
    st, iaps = http("GET", f"/v1/apps/{aid}/inAppPurchasesV2?limit=50")
    have_iaps = {i["attributes"]["productId"]: i
                 for i in iaps.get("data", [])}
    for pid, (usd, en, ar) in IAPS.items():
        iap = have_iaps.get(pid)
        if iap is None:
            st, data = http("POST", "/v2/inAppPurchases", {"data": {
                "type": "inAppPurchases",
                "attributes": {"name": en, "productId": pid,
                               "inAppPurchaseType": "NON_CONSUMABLE",
                               "familySharable": False,
                               "reviewNote": REVIEW_NOTE},
                "relationships": {"app": {"data": {"type": "apps",
                                                   "id": aid}}},
            }})
            print("IAP_CREATE", pid, st,
                  json.dumps(data)[:300] if st >= 400 else "ok")
            if st >= 400:
                continue
            iap = data["data"]
        iid = iap["id"]
        if not iap["attributes"].get("reviewNote"):
            st, data = http("PATCH", f"/v2/inAppPurchases/{iid}", {"data": {
                "type": "inAppPurchases", "id": iid,
                "attributes": {"reviewNote": REVIEW_NOTE}}})
            print("IAP_REVIEW_NOTE", pid, st,
                  json.dumps(data)[:200] if st >= 400 else "ok")
        st, locs = http(
            "GET", f"/v2/inAppPurchases/{iid}"
            "/inAppPurchaseLocalizations")
        have_loc = {l["attributes"]["locale"] for l in locs.get("data", [])}
        for locale, name in [("en-US", en), ("ar-SA", ar)]:
            if locale not in have_loc:
                st, data = http(
                    "POST", "/v1/inAppPurchaseLocalizations",
                    {"data": {"type": "inAppPurchaseLocalizations",
                              "attributes": {
                                  "locale": locale, "name": name,
                                  "description": BENEFIT[locale]},
                              "relationships": {"inAppPurchaseV2": {
                                  "data": {"type": "inAppPurchases",
                                           "id": iid}}}}})
                print("IAP_LOC", pid, locale, st,
                      json.dumps(data)[:200] if st >= 400 else "ok")
        ensure_availability("iap", pid, iid)
        ensure_review_screenshot("iap", pid, iid)
        st, sched = http(
            "GET", f"/v2/inAppPurchases/{iid}/iapPriceSchedule"
            "?include=manualPrices")
        manual = [i for i in sched.get("included", [])
                  if i["type"] == "inAppPurchasePrices"]
        if manual:
            print("IAP_PRICE_EXISTS", pid, len(manual))
            continue
        pp = price_point(f"/v2/inAppPurchases/{iid}/pricePoints", usd)
        if pp:
            st, data = http(
                "POST", "/v1/inAppPurchasePriceSchedules",
                {"data": {
                    "type": "inAppPurchasePriceSchedules",
                    "relationships": {
                        "inAppPurchase": {"data": {
                            "type": "inAppPurchases", "id": iid}},
                        "baseTerritory": {"data": {
                            "type": "territories", "id": "USA"}},
                        "manualPrices": {"data": [{
                            "type": "inAppPurchasePrices",
                            "id": "${price1}"}]},
                    }},
                 "included": [{
                     "type": "inAppPurchasePrices",
                     "id": "${price1}",
                     "attributes": {"startDate": None},
                     "relationships": {
                         "inAppPurchasePricePoint": {"data": {
                             "type": "inAppPurchasePricePoints",
                             "id": pp}}}}]})
            print("IAP_PRICE_SCHEDULE", pid, usd, st,
                  json.dumps(data)[:300] if st >= 400 else "ok")
    describe(aid)
    print("RESULT done")


def main():
    global TOKEN
    mode = sys.argv[1] if len(sys.argv) > 1 else "state"
    TOKEN = token()
    print("TOKEN ok mode", mode)
    {"state": state, "verify": state, "products": products}[mode]()


if __name__ == "__main__":
    main()
