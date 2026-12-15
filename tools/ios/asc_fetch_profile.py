#!/usr/bin/env python3
"""Fetch (or create) the App Store provisioning profile for this app.

budgetplanner has no per-repo PROFILE_B64 secret (that secret in sibling
repos holds a profile for their bundle id, so copying it would sign the
wrong app). Instead the profile is read from App Store Connect with the
same ASC API key every asc_* workflow uses: find the bundleId resource,
reuse an ACTIVE IOS_APP_STORE profile for it, or create one bound to the
account's distribution certificate. The .mobileprovision is written to the
path argument (runner temp, never the workspace) and only its name/uuid
are printed.

Env: ASC_KEY_P8, ASC_KEY_ID, ASC_ISSUER_ID, BUNDLE_ID.
Usage: asc_fetch_profile.py <output.mobileprovision>
"""
import base64
import json
import os
import sys
import time

import jwt
import requests

API = "https://api.appstoreconnect.apple.com"


def say(kind, msg):
    print("%-9s %s" % (kind, msg), flush=True)


class Client:
    def __init__(self):
        self.key = os.environ["ASC_KEY_P8"]
        self.kid = os.environ["ASC_KEY_ID"]
        self.iss = os.environ["ASC_ISSUER_ID"]
        self._tok = None
        self._exp = 0

    def token(self):
        now = int(time.time())
        if self._tok and now < self._exp - 60:
            return self._tok
        self._exp = now + 780
        self._tok = jwt.encode(
            {"iss": self.iss, "iat": now, "exp": self._exp,
             "aud": "appstoreconnect-v1"}, self.key, algorithm="ES256",
            headers={"kid": self.kid, "typ": "JWT"})
        return self._tok

    def call(self, method, path, body=None, **params):
        headers = {"Authorization": "Bearer " + self.token()}
        if body is not None:
            headers["Content-Type"] = "application/json"
        r = requests.request(method, API + path, headers=headers,
                             params=params or None,
                             data=None if body is None else json.dumps(body),
                             timeout=120)
        if r.status_code >= 300:
            raise RuntimeError("%s %s -> %s %s" %
                               (method, path, r.status_code, r.text[:600]))
        return r.json() if r.content else {}

    def all(self, path, **params):
        out, url, first = [], path, True
        while url:
            if first:
                body = self.call("GET", url, **params)
                first = False
            else:
                body = requests.get(
                    url, headers={"Authorization": "Bearer " + self.token()},
                    timeout=120).json()
            out += body.get("data", [])
            url = (body.get("links") or {}).get("next")
        return out


def main():
    if len(sys.argv) != 2:
        raise SystemExit("usage: asc_fetch_profile.py <output path>")
    out_path = sys.argv[1]
    bundle = os.environ["BUNDLE_ID"]
    c = Client()
    bundles = [b for b in c.all("/v1/bundleIds", limit=200)
               if b["attributes"].get("identifier") == bundle]
    if not bundles:
        raise SystemExit("no bundleId resource for %s in ASC" % bundle)
    bundle_res = bundles[0]
    say("bundleId", "%s -> %s" % (bundle, bundle_res["id"]))

    profiles = c.all("/v1/bundleIds/%s/profiles" % bundle_res["id"],
                     limit=100)
    usable = [p for p in profiles
              if p["attributes"].get("profileType") == "IOS_APP_STORE"
              and p["attributes"].get("profileState") == "ACTIVE"]
    for p in profiles:
        say("profile", "%s %s %s" % (p["attributes"].get("name"),
            p["attributes"].get("profileType"),
            p["attributes"].get("profileState")))
    if usable:
        profile = usable[0]
    else:
        certs = [x for x in c.all("/v1/certificates", limit=100)
                 if x["attributes"].get("certificateType")
                 in ("DISTRIBUTION", "IOS_DISTRIBUTION")]
        if not certs:
            raise SystemExit("no distribution certificate in ASC to bind "
                             "a new profile to")
        say("cert", "binding new profile to certificate %s (%s)" %
            (certs[0]["id"],
             certs[0]["attributes"].get("certificateType")))
        body = {"data": {
            "type": "profiles",
            "attributes": {"name": "%s appstore" % bundle,
                           "profileType": "IOS_APP_STORE"},
            "relationships": {
                "bundleId": {"data": {"type": "bundleIds",
                                      "id": bundle_res["id"]}},
                "certificates": {"data": [{"type": "certificates",
                                           "id": certs[0]["id"]}]}}}}
        profile = c.call("POST", "/v1/profiles", body)["data"]
        say("created", "profile %s" % profile["attributes"].get("name"))
    content = profile["attributes"].get("profileContent")
    if not content:
        profile = c.call("GET", "/v1/profiles/%s" % profile["id"])["data"]
        content = profile["attributes"].get("profileContent")
    if not content:
        raise SystemExit("profile %s has no profileContent" % profile["id"])
    with open(out_path, "wb") as fh:
        fh.write(base64.b64decode(content))
    # The workflow reads the real profile name back out of the file and uses
    # it for signing settings, so a reused profile with another name works.
    say("written", "%s (profile name %r, uuid %s)" %
        (out_path, profile["attributes"].get("name"),
         profile["attributes"].get("uuid")))
    return 0


if __name__ == "__main__":
    sys.exit(main())
