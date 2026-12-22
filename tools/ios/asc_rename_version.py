#!/usr/bin/env python3
"""Rename the editable ASC version string (explicit dispatch only).

Usage: asc_rename_version.py <from> <to>
Reads back and prints the version list after the change.
"""
import json, os, sys, time
import jwt, requests
API = "https://api.appstoreconnect.apple.com"
BUNDLE = os.environ.get("BUNDLE_ID", "com.roidnet.budgetplanner")
def token():
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()),
                       "exp": int(time.time()) + 780, "aud": "appstoreconnect-v1"},
                      os.environ["ASC_KEY_P8"], algorithm="ES256",
                      headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
def call(method, path, body=None, **params):
    h = {"Authorization": "Bearer " + token()}
    if body is not None: h["Content-Type"] = "application/json"
    r = requests.request(method, API + path, headers=h, params=params,
                         data=None if body is None else json.dumps(body))
    print(method, path, r.status_code, flush=True)
    if r.status_code >= 300: raise SystemExit(r.text[:800])
    return r.json() if r.content else {}
frm, to = sys.argv[1], sys.argv[2]
apps = call("GET", "/v1/apps", **{"filter[bundleId]": BUNDLE})["data"]
app = apps[0]["id"]
vers = call("GET", f"/v1/apps/{app}/appStoreVersions", **{"filter[platform]": "IOS", "limit": 50})["data"]
for v in vers:
    print("VERSION", v["attributes"]["versionString"], v["attributes"].get("appStoreState"), v["id"])
target = [v for v in vers if v["attributes"]["versionString"] == frm]
if not target: raise SystemExit(f"no version {frm}")
v = target[0]
if v["attributes"].get("appStoreState") not in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"):
    raise SystemExit("version not editable: " + str(v["attributes"].get("appStoreState")))
call("PATCH", f"/v1/appStoreVersions/{v['id']}",
     {"data": {"type": "appStoreVersions", "id": v["id"],
               "attributes": {"versionString": to, "releaseType": "AFTER_APPROVAL"}}})
vers = call("GET", f"/v1/apps/{app}/appStoreVersions", **{"filter[platform]": "IOS", "limit": 50})["data"]
for v in vers:
    print("AFTER", v["attributes"]["versionString"], v["attributes"].get("appStoreState"),
          v["attributes"].get("releaseType"))
print("RESULT renamed", frm, "->", to)
