#!/usr/bin/env python3
"""Google Play products for budgetplanner via the Play Developer API.

Modes: state | products | verify
Products only: listings/images belong to the store-assets lane and are
never touched here. Nothing is sent for review. Auth: service-account
JSON in env (first known name that is set); secrets are never printed.
Prices are one US base price per product; Play converts per region.
Competitor-based best-value pricing (manual offline planner, no bank
linking): weekly $2.99, monthly $4.99, yearly $24.99, lifetime $49.99.
Welcome offer (shown once after the first paywall is closed):
yearly_discount $14.99 (subscription, base plan yearly),
lifetime_discount $29.99 (one-time product, like lifetime).
"""
import base64
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

PKG = "com.roidnet.budgetplanner"
BASE = "https://androidpublisher.googleapis.com/androidpublisher/v3"
PRODUCTS = {
    "budgetplanner_weekly": ("sub", "P1W", "2.99"),
    "budgetplanner_monthly": ("sub", "P1M", "4.99"),
    "budgetplanner_yearly": ("sub", "P1Y", "24.99"),
    "budgetplanner_lifetime": ("otp", None, "49.99"),
    "budgetplanner_yearly_discount": ("sub", "P1Y", "14.99"),
    "budgetplanner_lifetime_discount": ("otp", None, "29.99"),
}
NAMES = {
    "en-US": {
        "budgetplanner_weekly": "Pro Weekly",
        "budgetplanner_monthly": "Pro Monthly",
        "budgetplanner_yearly": "Pro Yearly",
        "budgetplanner_lifetime": "Pro Lifetime",
        "budgetplanner_yearly_discount": "Pro Yearly Welcome",
        "budgetplanner_lifetime_discount": "Pro Lifetime Welcome",
    },
    "ar": {
        "budgetplanner_weekly": "برو أسبوعي",
        "budgetplanner_monthly": "برو شهري",
        "budgetplanner_yearly": "برو سنوي",
        "budgetplanner_lifetime": "برو مدى الحياة",
        "budgetplanner_yearly_discount": "برو سنوي ترحيبي",
        "budgetplanner_lifetime_discount": "برو مدى الحياة ترحيبي",
    },
}
BENEFIT = {
    "en-US": "Unlimited goals, forecast, debt plans, all lessons, no ads.",
    "ar": "أهداف غير محدودة وتوقّع ومخططات سداد وكل الدروس، بلا إعلانات.",
}
BASE_PLAN = {"P1W": "weekly", "P1M": "monthly", "P1Y": "yearly"}


def b64url(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def access_token():
    raw = ""
    for name in ("FIREBASE_SA_JSON", "PLAY_SERVICE_ACCOUNT_JSON",
                 "GOOGLE_PLAY_SERVICE_ACCOUNT_JSON",
                 "PLAY_SA_JSON", "SERVICE_ACCOUNT_JSON"):
        if os.environ.get(name, "").strip():
            raw = os.environ[name].strip()
            break
    if not raw:
        print("RESULT missing_secret PLAY_SERVICE_ACCOUNT_JSON")
        sys.exit(1)
    sa = json.loads(raw)
    now = int(time.time())
    header = b64url(json.dumps({"alg": "RS256", "typ": "JWT"}).encode())
    claim = b64url(json.dumps({
        "iss": sa["client_email"],
        "scope": "https://www.googleapis.com/auth/androidpublisher",
        "aud": "https://oauth2.googleapis.com/token",
        "iat": now, "exp": now + 3600,
    }).encode())
    signing = f"{header}.{claim}".encode()
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import padding
    key = serialization.load_pem_private_key(
        sa["private_key"].encode(), password=None)
    sig = key.sign(signing, padding.PKCS1v15(), hashes.SHA256())
    body = urllib.parse.urlencode({
        "grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer",
        "assertion": f"{header}.{claim}.{b64url(sig)}",
    }).encode()
    req = urllib.request.Request(
        "https://oauth2.googleapis.com/token", data=body, method="POST")
    with urllib.request.urlopen(req, timeout=60) as resp:
        return json.loads(resp.read())["access_token"]


TOKEN = None


def http(method, url, body=None):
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


def money(usd):
    units, _, frac = usd.partition(".")
    return {"currencyCode": "USD", "units": units,
            "nanos": int((frac + "000000000")[:9])}


def money_str(m):
    if not m:
        return "none"
    return (f"{m.get('currencyCode')} {m.get('units')}."
            f"{int(m.get('nanos', 0)) // 10000000:02d}")


def convert(usd):
    # convertRegionPrices is a POST with a Money body; a GET 404s.
    st, data = http(
        "POST", f"{BASE}/applications/{PKG}/pricing:convertRegionPrices",
        {"price": money(usd)})
    if st != 200:
        print("CONVERT_FAILED", st, json.dumps(data)[:300])
        sys.exit(1)
    return data


def fetch_products():
    # The list endpoints answer 204 with no body here; read each known
    # product directly instead (404 = does not exist yet).
    subs, otps = {}, {}
    for pid, (kind, period, usd) in PRODUCTS.items():
        coll = "subscriptions" if kind == "sub" else "oneTimeProducts"
        st, data = http("GET", f"{BASE}/applications/{PKG}/{coll}/{pid}")
        print("FETCH", pid, st)
        if st < 400 and data.get("productId"):
            (subs if kind == "sub" else otps)[pid] = data
    return subs, otps


def describe(subs, otps):
    ok = True
    for pid, (kind, period, usd) in PRODUCTS.items():
        if kind == "sub":
            s = subs.get(pid)
            if not s:
                print("VERIFY", pid, "MISSING")
                ok = False
                continue
            for bp in s.get("basePlans", []):
                us = next((c for c in bp.get("regionalConfigs", [])
                           if c.get("regionCode") == "US"), {})
                print("VERIFY", pid, "basePlan", bp.get("basePlanId"),
                      "state", bp.get("state"),
                      "period", (bp.get("autoRenewingBasePlanType") or {})
                      .get("billingPeriodDuration"),
                      "US", money_str(us.get("price")),
                      "regions", len(bp.get("regionalConfigs", [])),
                      "listings", [l.get("languageCode")
                                   for l in s.get("listings", [])])
                if bp.get("state") != "ACTIVE":
                    ok = False
        else:
            o = otps.get(pid)
            if not o:
                print("VERIFY", pid, "MISSING")
                ok = False
                continue
            for po in o.get("purchaseOptions", []):
                us = next((c for c in
                           po.get("regionalPricingAndAvailabilityConfigs", [])
                           if c.get("regionCode") == "US"), {})
                print("VERIFY", pid, "option", po.get("purchaseOptionId"),
                      "state", po.get("state"),
                      "US", money_str(us.get("price")),
                      "availability", us.get("availability"),
                      "regions", len(po.get(
                          "regionalPricingAndAvailabilityConfigs", [])),
                      "listings", [l.get("languageCode")
                                   for l in o.get("listings", [])])
                if po.get("state") != "ACTIVE":
                    ok = False
    return ok


def state():
    subs, otps = fetch_products()
    describe(subs, otps)
    print("RESULT ok")


def products():
    have_subs, have_otps = fetch_products()
    for pid, (kind, period, usd) in PRODUCTS.items():
        conv = convert(usd)
        regional = conv.get("convertedRegionPrices", {})
        eur = (conv.get("convertedOtherRegionsPrice", {})
               .get("eurPrice", money(usd)))
        if kind == "sub":
            base_plan = {
                "basePlanId": BASE_PLAN[period],
                "state": "ACTIVE",
                "autoRenewingBasePlanType": {"billingPeriodDuration": period},
                "regionalConfigs": [
                    {"regionCode": rc, "price": v["price"],
                     "newSubscriberAvailability": True}
                    for rc, v in regional.items()],
                "otherRegionsConfig": {
                    "usdPrice": money(usd), "eurPrice": eur,
                    "newSubscriberAvailability": True},
            }
            body = {
                "packageName": PKG, "productId": pid,
                "listings": [
                    {"languageCode": lang, "title": NAMES[lang][pid],
                     "benefits": [BENEFIT[lang]]}
                    for lang in ("en-US", "ar")],
                "basePlans": [base_plan],
            }
            if pid in have_subs:
                st, data = http(
                    "PATCH",
                    f"{BASE}/applications/{PKG}/subscriptions/{pid}"
                    "?updateMask=listings,basePlans"
                    "&regionsVersion.version=2026/01", body)
                print("SUB_PATCH", pid, st,
                      json.dumps(data)[:300] if st >= 400 else usd)
            else:
                st, data = http(
                    "POST",
                    f"{BASE}/applications/{PKG}/subscriptions"
                    f"?productId={pid}&regionsVersion.version=2026/01",
                    body)
                print("SUB_CREATE", pid, st,
                      json.dumps(data)[:300] if st >= 400 else usd)
                if st < 400:
                    st2, data2 = http(
                        "POST",
                        f"{BASE}/applications/{PKG}/subscriptions/{pid}"
                        f"/basePlans/{base_plan['basePlanId']}:activate", {})
                    print("SUB_ACTIVATE", pid, st2,
                          json.dumps(data2)[:200] if st2 >= 400 else "ok")
        else:
            body = {
                "packageName": PKG, "productId": pid,
                "listings": [
                    {"languageCode": lang, "title": NAMES[lang][pid],
                     "description": BENEFIT[lang]}
                    for lang in ("en-US", "ar")],
                "purchaseOptions": [{
                    "purchaseOptionId": "buy", "state": "ACTIVE",
                    "buyOption": {"legacyCompatible": True},
                    "regionalPricingAndAvailabilityConfigs": [
                        {"regionCode": rc, "price": v["price"],
                         "availability": "AVAILABLE"}
                        for rc, v in regional.items()],
                    "newRegionsConfig": {
                        "usdPrice": money(usd), "eurPrice": eur,
                        "availability": "AVAILABLE"},
                }],
            }
            # One-time products are created/upserted via batchUpdate
            # with allowMissing; a plain POST 404s.
            st, data = http(
                "POST",
                f"{BASE}/applications/{PKG}/oneTimeProducts:batchUpdate",
                {"requests": [{
                    "oneTimeProduct": body,
                    "updateMask": "listings,purchaseOptions",
                    "regionsVersion": {"version": "2026/01"},
                    "allowMissing": True,
                    "latencyTolerance":
                        "PRODUCT_UPDATE_LATENCY_TOLERANCE_LATENCY_TOLERANT",
                }]})
            print("OTP_UPSERT", pid, st,
                  json.dumps(data)[:300] if st >= 400 else usd)
            if st < 400:
                st2, data2 = http(
                    "POST",
                    f"{BASE}/applications/{PKG}/oneTimeProducts/{pid}"
                    "/purchaseOptions:batchUpdateStates",
                    {"requests": [{"activatePurchaseOptionRequest": {
                        "packageName": PKG, "productId": pid,
                        "purchaseOptionId": "buy"}}]})
                print("OTP_ACTIVATE", pid, st2,
                      json.dumps(data2)[:200] if st2 >= 400 else "ok")
    subs, otps = fetch_products()
    ok = describe(subs, otps)
    print("RESULT", "done" if ok else "incomplete")


def main():
    global TOKEN
    mode = sys.argv[1] if len(sys.argv) > 1 else "state"
    TOKEN = access_token()
    print("TOKEN ok mode", mode)
    {"state": state, "verify": state, "products": products}[mode]()


if __name__ == "__main__":
    main()
