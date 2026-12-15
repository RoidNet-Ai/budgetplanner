#!/usr/bin/env python3
"""Probe App Privacy / compliance API surface for budgetplanner (read-only)."""
import json, os, time
import jwt, requests
API="https://api.appstoreconnect.apple.com"
BUNDLE=os.environ.get("BUNDLE_ID","com.roidnet.budgetplanner")
def token():
    return jwt.encode({"iss":os.environ["ASC_ISSUER_ID"],"iat":int(time.time()),
        "exp":int(time.time())+780,"aud":"appstoreconnect-v1"},
        os.environ["ASC_KEY_P8"],algorithm="ES256",
        headers={"kid":os.environ["ASC_KEY_ID"],"typ":"JWT"})
def get(path,**params):
    r=requests.get(API+path,headers={"Authorization":"Bearer "+token()},params=params)
    print("GET",path,params,r.status_code,flush=True)
    print(r.text[:1500],flush=True)
    return r
apps=get("/v1/apps",**{"filter[bundleId]":BUNDLE}).json()["data"]
app=apps[0]["id"]; print("APP",app)
get("/v1/appDataUsages",**{"filter[app]":app,"limit":50})
get(f"/v1/apps/{app}/appDataUsages",**{"limit":50})
get("/v1/appDataUsageCategories",**{"limit":50})
get("/v1/appDataUsagePurposes",**{"limit":50})
get("/v1/appDataUsageDataProtections",**{"limit":50})
get(f"/v1/apps/{app}/appComplianceForms",**{"limit":50})
get("/v1/appComplianceForms",**{"filter[app]":app,"limit":50})
