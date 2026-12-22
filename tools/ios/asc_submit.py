#!/usr/bin/env python3
"""Inspect or submit the combined Apple review submission for budgetplanner.

Ported from RoidNet-Ai/ekpssprep. One reviewSubmission carrying, together:
the appStoreVersion (default 1.0), every subscriptionVersion, the
subscriptionGroupVersion, and every inAppPurchaseVersion that is
READY_TO_SUBMIT / PREPARE_FOR_SUBMISSION (here: 4 subscriptions + 2
one-time IAPs + the group, when all are ready).

Modes:
  inspect  read-only. Prints version state + releaseType, attached build,
           screenshot sets per locale, privacy URLs, product states, the
           exact item list a submit would send, existing review
           submissions, and a BLOCKERS list. Exits 0: inspect succeeding
           is not the same as the app being submittable, and the blockers
           are printed either way.
  submit   refuses while blockers exist (no VALID build attached, privacy
           URL mismatch, screenshot set under 10 or not COMPLETE). Then
           keeps releaseType MANUAL, ensures content-rights declaration
           and a free price schedule, creates/reuses a READY_FOR_REVIEW
           reviewSubmission, adds the items, PATCHes submitted=true, and
           reads the final state back.

Env (set by the workflow): ASC_KEY_P8, ASC_KEY_ID, ASC_ISSUER_ID, BUNDLE_ID.
Usage: asc_submit.py [inspect|submit] [version]
"""
import json
import os
import sys
import time

import jwt
import requests

API = "https://api.appstoreconnect.apple.com"
PRIVACY_URL = "https://roidnet.com/links/app-privacy.html"
MODE = sys.argv[1] if len(sys.argv) > 1 else "inspect"
VERSION = sys.argv[2] if len(sys.argv) > 2 else "1.0"
BUNDLE = os.environ.get("BUNDLE_ID", "com.roidnet.budgetplanner")

_tok = None
_exp = 0


def token():
    global _tok, _exp
    now = int(time.time())
    if _tok and now < _exp - 60:
        return _tok
    _exp = now + 780
    _tok = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now,
                       "exp": _exp, "aud": "appstoreconnect-v1"},
                      os.environ["ASC_KEY_P8"], algorithm="ES256",
                      headers={"kid": os.environ["ASC_KEY_ID"],
                               "typ": "JWT"})
    return _tok


def call(method, path, body=None, **params):
    h = {"Authorization": "Bearer " + token()}
    if body is not None:
        h["Content-Type"] = "application/json"
    r = requests.request(method, API + path, headers=h,
                         params=params or None, json=body, timeout=120)
    d = r.json() if r.content else {}
    print(method, path, "->", r.status_code, flush=True)
    if r.status_code >= 300:
        print(json.dumps(d)[:6000], flush=True)
    return r.status_code, d


def getall(path, **params):
    out, url, first = [], path, True
    while url:
        if first:
            _, d = call("GET", url, **params)
            first = False
        else:
            d = requests.get(
                url, headers={"Authorization": "Bearer " + token()},
                timeout=120).json()
        out += d.get("data", [])
        url = (d.get("links") or {}).get("next")
    return out


def main():
    blockers = []
    apps = getall("/v1/apps", **{"filter[bundleId]": BUNDLE, "limit": 5})
    if not apps:
        print("BLOCKER no app for", BUNDLE)
        return 1
    app = apps[0]["id"]
    print("APP", app, BUNDLE)

    for info in getall(f"/v1/apps/{app}/appInfos"):
        for loc in getall(f"/v1/appInfos/{info['id']}/appInfoLocalizations",
                          limit=50):
            a = loc["attributes"]
            print("PRIVACY", a.get("locale"), repr(a.get("privacyPolicyUrl")))
            if a.get("privacyPolicyUrl") != PRIVACY_URL:
                blockers.append(
                    f"{a.get('locale')} privacyPolicyUrl is "
                    f"{a.get('privacyPolicyUrl')!r}, want {PRIVACY_URL!r} "
                    "(asc_metadata.yml apply fixes it)")

    versions = getall(f"/v1/apps/{app}/appStoreVersions",
                      **{"filter[platform]": "IOS", "limit": 20})
    ver = None
    for v in versions:
        a = v["attributes"]
        print("VERSION", a.get("versionString"), a.get("appStoreState"),
              "releaseType=", a.get("releaseType"), v["id"])
        if a.get("versionString") == VERSION:
            ver = v
    if not ver:
        print("BLOCKER version", VERSION, "not found")
        return 1
    if ver["attributes"].get("releaseType") != "MANUAL":
        blockers.append("releaseType is %s, want MANUAL"
                        % ver["attributes"].get("releaseType"))

    _, bd = call("GET", f"/v1/appStoreVersions/{ver['id']}/build")
    bdata = bd.get("data") or {}
    battrs = bdata.get("attributes") or {}
    print("BUILD attached", bdata.get("id"), battrs.get("version"),
          battrs.get("processingState"))
    if not bdata.get("id"):
        blockers.append("no build attached to version " + VERSION +
                        " (ios-build.yml then ios_publish.yml)")
    elif battrs.get("processingState") != "VALID":
        blockers.append("attached build processingState is %s, want VALID"
                        % battrs.get("processingState"))

    for loc in getall(
            f"/v1/appStoreVersions/{ver['id']}/appStoreVersionLocalizations",
            limit=50):
        locale = loc["attributes"].get("locale")
        sets = getall(
            f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets",
            limit=50)
        if not sets:
            print("SCREENSHOTS", locale, "NO_SETS")
            blockers.append(f"{locale}: no screenshot sets")
        for sset in sets:
            dtype = sset["attributes"].get("screenshotDisplayType")
            shots = getall(f"/v1/appScreenshotSets/{sset['id']}/appScreenshots",
                           limit=50)
            complete = sum(
                1 for sh in shots
                if (sh["attributes"].get("assetDeliveryState") or {})
                .get("state") == "COMPLETE")
            print("SCREENSHOT_SET", locale, dtype, "count=", len(shots),
                  "complete=", complete)
            if dtype in ("APP_IPHONE_67", "APP_IPHONE_61",
                         "APP_IPAD_PRO_3GEN_129") and (
                    len(shots) < 10 or complete < len(shots)):
                blockers.append(
                    f"{locale} {dtype}: {complete}/{len(shots)} complete, "
                    "need 10/10 (store_art.yml)")
        for need in ("APP_IPHONE_67", "APP_IPAD_PRO_3GEN_129"):
            if not any(x["attributes"].get("screenshotDisplayType") == need
                       for x in sets):
                blockers.append(f"{locale}: {need} set missing")

    items = [("appStoreVersion", "appStoreVersions", ver["id"], VERSION)]
    for iap in getall(f"/v1/apps/{app}/inAppPurchasesV2", limit=50):
        pid = iap["attributes"]["productId"]
        print("IAP", pid, iap["attributes"].get("state"))
        for iv in getall(f"/v2/inAppPurchases/{iap['id']}/versions",
                         limit=50):
            print(" IAPVERSION", iv["id"], iv["attributes"].get("state"),
                  iv["attributes"].get("version"))
            if iv["attributes"].get("state") in (
                    "READY_TO_SUBMIT", "PREPARE_FOR_SUBMISSION"):
                items.append(("inAppPurchaseVersion",
                              "inAppPurchaseVersions", iv["id"], pid))
    for g in getall(f"/v1/apps/{app}/subscriptionGroups", limit=50):
        for gv in getall(f"/v1/subscriptionGroups/{g['id']}/versions",
                         limit=50):
            print("GROUPVERSION", gv["id"], gv["attributes"].get("state"),
                  gv["attributes"].get("version"))
            if gv["attributes"].get("state") in (
                    "READY_TO_SUBMIT", "PREPARE_FOR_SUBMISSION"):
                items.append(("subscriptionGroupVersion",
                              "subscriptionGroupVersions", gv["id"], "group"))
        for sub in getall(f"/v1/subscriptionGroups/{g['id']}/subscriptions",
                          limit=50):
            pid = sub["attributes"]["productId"]
            print("SUB", pid, sub["attributes"].get("state"))
            for sv in getall(f"/v1/subscriptions/{sub['id']}/versions",
                             limit=50):
                print(" SUBVERSION", sv["id"],
                      sv["attributes"].get("state"),
                      sv["attributes"].get("version"))
                if sv["attributes"].get("state") in (
                        "READY_TO_SUBMIT", "PREPARE_FOR_SUBMISSION"):
                    items.append(("subscriptionVersion",
                                  "subscriptionVersions", sv["id"], pid))
    print("ITEMS", [(i[0], i[3]) for i in items])

    subs = getall(f"/v1/apps/{app}/reviewSubmissions",
                  **{"filter[platform]": "IOS", "limit": 20})
    for rs in subs:
        print("REVIEW_SUBMISSION", rs["id"], rs["attributes"])

    print("BLOCKERS", blockers if blockers else "none")
    if MODE != "submit":
        print("RESULT inspect done; nothing submitted")
        return 0
    if blockers:
        print("RESULT refused: fix the blockers above, then submit")
        return 1

    st, _ = call("PATCH", f"/v1/appStoreVersions/{ver['id']}", {"data": {
        "type": "appStoreVersions", "id": ver["id"],
        "attributes": {"releaseType": "AFTER_APPROVAL"}}})
    print("RELEASE_TYPE MANUAL", st)
    st, _ = call("PATCH", f"/v1/apps/{app}", {"data": {
        "type": "apps", "id": app,
        "attributes": {"contentRightsDeclaration":
                       "DOES_NOT_USE_THIRD_PARTY_CONTENT"}}})
    print("CONTENT_RIGHTS", st)

    st, d = call("GET", f"/v1/apps/{app}/appPriceSchedule",
                 **{"include": "manualPrices,automaticPrices,baseTerritory"})
    sched = d.get("data") or {}
    incl = d.get("included") or []
    print("APP_PRICE_SCHEDULE", st, sched.get("id"),
          "included", [(i["type"], i["id"]) for i in incl])
    if not sched.get("id") or not any(i["type"] == "appPrices" for i in incl):
        free_pp = None
        for pp in getall(f"/v1/apps/{app}/appPricePoints",
                         **{"filter[territory]": "USA", "limit": 200}):
            if str(pp["attributes"].get("customerPrice")) in (
                    "0", "0.0", "0.00"):
                free_pp = pp["id"]
                break
        print("FREE_PRICE_POINT", free_pp)
        if free_pp:
            price = {"type": "appPrices", "id": "${price1}",
                     "attributes": {"startDate": None},
                     "relationships": {"appPricePoint": {"data": {
                         "type": "appPricePoints", "id": free_pp}}}}
            body = {"data": {"type": "appPriceSchedules", "relationships": {
                "app": {"data": {"type": "apps", "id": app}},
                "baseTerritory": {"data": {"type": "territories",
                                           "id": "USA"}},
                "manualPrices": {"data": [{"type": "appPrices",
                                           "id": "${price1}"}]}}},
                "included": [price]}
            st, _ = call("POST", "/v1/appPriceSchedules", body)
            print("APP_PRICE_SCHEDULE_SET", st)

    rs_id = None
    for rs in subs:
        if rs["attributes"].get("state") == "READY_FOR_REVIEW":
            rs_id = rs["id"]
            print("REUSE reviewSubmission", rs_id)
            break
    if not rs_id:
        st, d = call("POST", "/v1/reviewSubmissions", {"data": {
            "type": "reviewSubmissions",
            "attributes": {"platform": "IOS"},
            "relationships": {"app": {"data": {"type": "apps",
                                               "id": app}}}}})
        if st >= 300:
            return 1
        rs_id = d["data"]["id"]
        print("CREATED reviewSubmission", rs_id, d["data"]["attributes"])
    existing = set()
    for it in getall(f"/v1/reviewSubmissions/{rs_id}/items", limit=50):
        for rel, rv in (it.get("relationships") or {}).items():
            dd = rv.get("data") or {}
            if dd.get("id"):
                existing.add(dd["id"])
    print("EXISTING ITEM IDS", existing)
    failed = 0
    for rel, typ, rid, label in items:
        if rid in existing:
            print("ADD ITEM (already)", rel, label)
            continue
        st, _ = call("POST", "/v1/reviewSubmissionItems", {"data": {
            "type": "reviewSubmissionItems",
            "relationships": {
                "reviewSubmission": {"data": {"type": "reviewSubmissions",
                                              "id": rs_id}},
                rel: {"data": {"type": typ, "id": rid}}}}})
        print("ADD ITEM", rel, label, st)
        failed += 1 if st >= 300 else 0
    if failed:
        print("RESULT item adds failed; not submitting a partial set")
        return 1
    st, d = call("PATCH", f"/v1/reviewSubmissions/{rs_id}", {"data": {
        "type": "reviewSubmissions", "id": rs_id,
        "attributes": {"submitted": True}}})
    print("SUBMITTED", st, (d.get("data") or {}).get("attributes"))
    st, d = call("GET", f"/v1/reviewSubmissions/{rs_id}")
    print("FINAL reviewSubmission", (d.get("data") or {}).get("attributes"))
    for v in getall(f"/v1/apps/{app}/appStoreVersions",
                    **{"filter[platform]": "IOS", "limit": 20}):
        print("VERSION AFTER", v["attributes"].get("versionString"),
              v["attributes"].get("appStoreState"),
              "releaseType=", v["attributes"].get("releaseType"))
    return 0 if st < 300 else 1


if __name__ == "__main__":
    sys.exit(main())
