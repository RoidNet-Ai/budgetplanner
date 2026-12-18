#!/usr/bin/env python3
"""RevenueCat align for budgetplanner via REST API v2.

Modes: state | align | credentials | sdk-keys
Project projabd73575, iOS app app14f5d28e79, Android app app9440d3f2b9,
entitlement pro (entla8cb015658). Products budgetplanner_weekly/monthly/
yearly/yearly_discount (subscriptions) + budgetplanner_lifetime/
lifetime_discount (non-consumable) on both store apps. Offerings:
default = weekly/monthly/yearly/lifetime; welcome (shown once after the
first paywall closes) = weekly/monthly/yearly_discount/
lifetime_discount, with the regular yearly/lifetime detached from it.
Entitlement attach and store-credential push from CI secrets. sdk-keys fetches the
public SDK keys and writes them masked into $GITHUB_ENV for the build's
--dart-define; key values are never printed. Nothing is submitted for
review anywhere.
"""
import json
import os
import sys
import urllib.error
import urllib.request

BASE = "https://api.revenuecat.com/v2"
PROJECT = "projabd73575"
IOS_APP = "app14f5d28e79"
ANDROID_APP = "app9440d3f2b9"
ENTITLEMENT = "entla8cb015658"
PKG = "com.roidnet.budgetplanner"
PRODUCTS = ["budgetplanner_weekly", "budgetplanner_monthly",
            "budgetplanner_yearly", "budgetplanner_lifetime",
            "budgetplanner_yearly_discount",
            "budgetplanner_lifetime_discount"]
PKG_KEYS = {"budgetplanner_weekly": "$rc_weekly",
            "budgetplanner_monthly": "$rc_monthly",
            "budgetplanner_yearly": "$rc_annual",
            "budgetplanner_lifetime": "$rc_lifetime",
            # Discount products reuse the standard package keys inside the
            # welcome offering ($rc_annual/$rc_lifetime there sell the
            # discount products, never the regular ones). Custom keys left
            # the standard packages empty after the regular products were
            # detached from welcome (audit 2026-12-18).
            "budgetplanner_yearly_discount": "$rc_annual",
            "budgetplanner_lifetime_discount": "$rc_lifetime"}
# Offering -> products it may sell, in paywall order. Welcome never
# carries the regular yearly/lifetime: the discount must be real.
OFFERINGS = {
    "default": ["budgetplanner_weekly", "budgetplanner_monthly",
                "budgetplanner_yearly", "budgetplanner_lifetime"],
    "welcome": ["budgetplanner_weekly", "budgetplanner_monthly",
                "budgetplanner_yearly_discount",
                "budgetplanner_lifetime_discount"],
}
# Play base plan per subscription product.
BASE_PLANS = {"budgetplanner_weekly": "weekly",
              "budgetplanner_monthly": "monthly",
              "budgetplanner_yearly": "yearly",
              "budgetplanner_yearly_discount": "yearly"}
# Non-consumables. lifetime_discount does not end in "lifetime", so
# classification by suffix would misfile it as a subscription.
NON_CONSUMABLE = {"budgetplanner_lifetime",
                  "budgetplanner_lifetime_discount"}
KEY = os.environ.get("REVENUECAT_DEV_KEY", "").strip()


def http(method, path, body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(BASE + path, data=data, method=method,
                                 headers={
                                     "Authorization": f"Bearer {KEY}",
                                     "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=60) as resp:
            return resp.status, json.loads(resp.read().decode() or "{}")
    except urllib.error.HTTPError as e:
        payload = e.read().decode(errors="replace")
        try:
            return e.code, json.loads(payload or "{}")
        except json.JSONDecodeError:
            return e.code, {"raw": payload[:400]}


def credential_flags(app):
    det = app.get("app_store") or app.get("play_store") or {}
    flags = {k: v for k, v in det.items()
             if isinstance(v, bool) or v is None}
    if "app_store_connect_vendor_number" in det:
        flags["vendor_number_configured"] = bool(
            det["app_store_connect_vendor_number"])
    return flags


def apps():
    st, data = http("GET", f"/projects/{PROJECT}/apps?limit=100")
    items = data.get("items", [])
    for a in items:
        print("APP", a["id"], a.get("type"), a.get("name"),
              "flags", json.dumps(credential_flags(a)))
    return items


def public_keys(app_id):
    st, data = http(
        "GET", f"/projects/{PROJECT}/apps/{app_id}/public_api_keys")
    found = []

    def walk(obj):
        if isinstance(obj, str):
            if obj.startswith(("goog_", "appl_", "amzn_", "rcb_")):
                found.append(obj)
        elif isinstance(obj, dict):
            for v in obj.values():
                walk(v)
        elif isinstance(obj, list):
            for v in obj:
                walk(v)

    walk(data)
    print("PUBLIC_KEYS", app_id, st, "count", len(found),
          [(k.split("_")[0] + "_", len(k)) for k in found])
    return found


def state():
    st, data = http("GET", f"/projects/{PROJECT}")
    print("PROJECT", st, data.get("id"), data.get("name"))
    apps()
    st, data = http("GET", f"/projects/{PROJECT}/products?limit=100")
    for prod in data.get("items", []):
        print("PRODUCT", prod.get("app_id"),
              prod.get("store_identifier"), prod.get("type"), prod["id"])
    st, data = http("GET", f"/projects/{PROJECT}/entitlements?limit=100")
    for e in data.get("items", []):
        print("ENTITLEMENT", e.get("lookup_key"), e["id"])
        st2, attached = http(
            "GET", f"/projects/{PROJECT}/entitlements/{e['id']}"
            "/products?limit=100")
        print("ENTITLEMENT_PRODUCTS", st2,
              [(p.get("app_id"), p.get("store_identifier"))
               for p in attached.get("items", [])])
    st, data = http("GET", f"/projects/{PROJECT}/offerings?limit=100")
    for o in data.get("items", []):
        print("OFFERING", o.get("lookup_key"), o["id"],
              "current" if o.get("is_current") else "")
        st2, pkgs = http(
            "GET", f"/projects/{PROJECT}/offerings/{o['id']}"
            "/packages?limit=100")
        for pk in pkgs.get("items", []):
            st3, attached = http(
                "GET", f"/projects/{PROJECT}/packages/{pk['id']}"
                "/products?limit=100")
            print("PACKAGE", o.get("lookup_key"), pk.get("lookup_key"),
                  pk["id"], "products",
                  [((p.get("product") or {}).get("app_id"),
                    (p.get("product") or {}).get("store_identifier"))
                   for p in attached.get("items", [])])
    public_keys(ANDROID_APP)
    public_keys(IOS_APP)
    print("RESULT ok")


def align():
    app_items = apps()
    store_apps = [a for a in app_items
                  if a.get("type") in ("play_store", "app_store")]
    st, data = http("GET", f"/projects/{PROJECT}/products?limit=100")
    have = {(prod.get("app_id"), prod.get("store_identifier")): prod
            for prod in data.get("items", [])}
    product_ids = []
    base_plans = BASE_PLANS
    for app in store_apps:
        for sid in PRODUCTS:
            # Play subscription products are subscriptionId:basePlanId.
            store_id = sid
            if app.get("type") == "play_store" and sid in base_plans:
                store_id = f"{sid}:{base_plans[sid]}"
            prod = have.get((app["id"], store_id)) or have.get((app["id"], sid))
            if prod is None:
                st, data = http("POST", f"/projects/{PROJECT}/products", {
                    "store_identifier": store_id, "app_id": app["id"],
                    "type": "non_consumable"
                    if sid in NON_CONSUMABLE else "subscription",
                    "display_name": sid})
                print("PRODUCT_CREATE", app.get("type"), sid, st,
                      json.dumps(data)[:300] if st >= 400
                      else data.get("id"))
                if st >= 400:
                    continue
                prod = data
                have[(app["id"], store_id)] = prod
            else:
                print("PRODUCT_EXISTS", app.get("type"), sid)
            product_ids.append(prod["id"])
    st, data = http(
        "POST",
        f"/projects/{PROJECT}/entitlements/{ENTITLEMENT}"
        "/actions/attach_products",
        {"product_ids": product_ids})
    print("ENTITLEMENT_ATTACH", st, len(product_ids),
          json.dumps(data)[:300] if st >= 400 else "ok")
    st, data = http("GET", f"/projects/{PROJECT}/offerings?limit=100")
    offerings = {o.get("lookup_key"): o for o in data.get("items", [])}
    for lookup, is_current in [("default", True), ("welcome", False)]:
        off = offerings.get(lookup)
        if off is None:
            st, data = http("POST", f"/projects/{PROJECT}/offerings", {
                "lookup_key": lookup, "display_name": lookup.title(),
                "is_current": is_current})
            print("OFFERING_CREATE", lookup, st,
                  json.dumps(data)[:300] if st >= 400 else data.get("id"))
            if st >= 400:
                continue
            off = data
        st, pkgs = http(
            "GET", f"/projects/{PROJECT}/offerings/{off['id']}"
            "/packages?limit=100")
        have_pkg = {pk.get("lookup_key"): pk
                    for pk in pkgs.get("items", [])}
        wanted = OFFERINGS[lookup]
        wanted_keys = {PKG_KEYS[sid] for sid in wanted}
        # Remove anything this offering may not sell (the regular
        # yearly/lifetime in welcome, from before the discount existed,
        # and the old custom yearly_discount/lifetime_discount packages).
        # Detach its products, then delete the package itself: leaving an
        # empty package behind is the defect the 2026-12-18 audit found.
        # Products are never deleted here.
        for pk in pkgs.get("items", []):
            if pk.get("lookup_key") in wanted_keys:
                continue
            st, attached = http(
                "GET", f"/projects/{PROJECT}/packages/{pk['id']}"
                "/products?limit=100")
            ids = [(x.get("product") or {}).get("id") or x.get("product_id")
                   or x.get("id") for x in attached.get("items", [])]
            ids = [i for i in ids if i]
            if ids:
                st, data = http(
                    "POST",
                    f"/projects/{PROJECT}/packages/{pk['id']}"
                    "/actions/detach_products",
                    {"product_ids": ids})
                print("PACKAGE_DETACH", lookup, pk.get("lookup_key"), st,
                      json.dumps(data)[:300] if st >= 400 else "ok")
            st, data = http(
                "DELETE", f"/projects/{PROJECT}/packages/{pk['id']}")
            print("PACKAGE_DELETE", lookup, pk.get("lookup_key"), st,
                  json.dumps(data)[:300] if st >= 400 else "ok")
        for position, sid in enumerate(wanted):
            key = PKG_KEYS[sid]
            pk = have_pkg.get(key)
            if pk is None:
                st, data = http(
                    "POST",
                    f"/projects/{PROJECT}/offerings/{off['id']}/packages",
                    {"lookup_key": key, "display_name": sid,
                     "position": position + 1})
                print("PACKAGE_CREATE", lookup, key, st,
                      json.dumps(data)[:300] if st >= 400
                      else data.get("id"))
                if st >= 400:
                    continue
                pk = data
            ids = []
            for a in store_apps:
                for cand in (sid, f"{sid}:{base_plans[sid]}"
                             if sid in base_plans else sid):
                    if (a["id"], cand) in have:
                        ids.append(have[(a["id"], cand)]["id"])
                        break
            if ids:
                st, data = http(
                    "POST",
                    f"/projects/{PROJECT}/packages/{pk['id']}"
                    "/actions/attach_products",
                    {"products": [{"product_id": i,
                                   "eligibility_criteria": "all"}
                                  for i in ids]})
                print("PACKAGE_ATTACH", lookup, key, st,
                      json.dumps(data)[:300] if st >= 400 else "ok")
    state()
    print("RESULT done")


def credentials():
    print("FLAGS_BEFORE")
    app_items = apps()
    for app in app_items:
        if app.get("type") == "app_store":
            body = {"app_store": {
                "bundle_id": PKG,
                "app_store_connect_api_key":
                    os.environ.get("ASC_KEY_P8", "").strip(),
                "app_store_connect_api_key_id":
                    os.environ.get("ASC_KEY_ID", "").strip(),
                "app_store_connect_api_key_issuer":
                    os.environ.get("ASC_ISSUER_ID", "").strip(),
                "subscription_private_key":
                    os.environ.get("ASC_SUBSCRIPTION_KEY_P8", "").strip(),
                "subscription_key_id":
                    os.environ.get("ASC_SUBSCRIPTION_KEY_ID", "").strip(),
                "subscription_key_issuer":
                    os.environ.get("ASC_SUBSCRIPTION_ISSUER_ID", "").strip(),
                "app_store_connect_vendor_number": "91129713",
            }}
            body["app_store"] = {k: v for k, v in body["app_store"].items()
                                 if v}
            print("IOS_CREDENTIAL_FIELDS", sorted(body["app_store"]))
            st, data = http(
                "POST", f"/projects/{PROJECT}/apps/{app['id']}", body)
            print("RC_CREDENTIALS_IOS", st,
                  json.dumps(data)[:300] if st >= 400 else "ok")
        if app.get("type") == "play_store":
            sa = ""
            for name in ("FIREBASE_SA_JSON",
                         "PLAY_SERVICE_ACCOUNT_JSON",
                         "GOOGLE_PLAY_SERVICE_ACCOUNT_JSON",
                         "PLAY_SA_JSON", "SERVICE_ACCOUNT_JSON"):
                if os.environ.get(name, "").strip():
                    sa = os.environ[name].strip()
                    print("PLAY_SA_FROM", name)
                    break
            if sa:
                st, data = http(
                    "POST", f"/projects/{PROJECT}/apps/{app['id']}",
                    {"play_store": {
                        "package_name": PKG,
                        "play_service_account_credentials_json": sa}})
                print("RC_CREDENTIALS_PLAY", st,
                      json.dumps(data)[:300] if st >= 400 else "ok")
            else:
                print("RC_CREDENTIALS_PLAY missing_secret")
    print("FLAGS_AFTER")
    apps()
    print("RESULT done")


def sdk_keys():
    """Write the public SDK keys into $GITHUB_ENV, masked, never printed."""
    pairs = [("REVENUECAT_ANDROID_KEY", ANDROID_APP, "goog_"),
             ("REVENUECAT_IOS_KEY", IOS_APP, "appl_")]
    env_path = os.environ.get("GITHUB_ENV", "")
    ok = True
    for env_name, app_id, prefix in pairs:
        keys = [k for k in public_keys(app_id) if k.startswith(prefix)]
        if not keys:
            print("SDK_KEY_MISSING", env_name)
            ok = False
            continue
        value = keys[0]
        print(f"::add-mask::{value}")
        if env_path:
            with open(env_path, "a", encoding="utf-8") as f:
                f.write(f"{env_name}={value}\n")
        print("SDK_KEY_SET", env_name, "prefix", prefix, "len", len(value))
    print("RESULT", "done" if ok else "incomplete")
    return 0 if ok else 1


def main():
    if not KEY:
        print("RESULT missing_secret REVENUECAT_DEV_KEY")
        sys.exit(1)
    mode = sys.argv[1] if len(sys.argv) > 1 else "state"
    print("MODE", mode)
    if mode == "sdk-keys":
        sys.exit(sdk_keys())
    {"state": state, "verify": state, "align": align,
     "credentials": credentials}[mode]()


if __name__ == "__main__":
    main()
