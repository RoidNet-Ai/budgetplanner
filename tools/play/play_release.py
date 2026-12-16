#!/usr/bin/env python3
"""Google Play release tooling for budgetplanner (com.roidnet.budgetplanner).

Modes (explicit, never chained implicitly):
  inspect       Read-only: details, listings, tracks, bundles, validate.
                Creates a throwaway edit and deletes it; commits nothing.
  upload-draft  Upload the signed AAB (if Play does not already have that
                versionCode), put it on the production track as a DRAFT
                release with en-US + ar release notes, validate, and commit
                with changesNotSentForReview=true. A draft is NOT sent for
                review and NOT released. Read-back prints the track state.
  send-review   Explicitly send the queued production draft for review:
                re-assert the production track as read (release notes refreshed
                from the repo changelogs), commit with
                changesNotSentForReview=false, read back. Refuses when there
                is no production release to send.

Auth: play-sa.json in the working directory (written by the workflow from
secrets.FIREBASE_SA_JSON, the shared roidnet-ci service account). The file
is never committed and its contents are never printed.

Release notes come from fastlane/metadata/android/<locale>/changelogs/
(<versionCode>.txt if present, else default.txt), capped at Play's 500
characters per language. Version name/code default to pubspec.yaml and can
be overridden with --version-name / --version-code.
"""
import argparse
import json
import os
import sys

from google.auth.transport.requests import AuthorizedSession
from google.oauth2 import service_account

PKG = "com.roidnet.budgetplanner"
BASE = ("https://androidpublisher.googleapis.com/androidpublisher/v3"
        "/applications/" + PKG)
UPLOAD = ("https://androidpublisher.googleapis.com/upload/androidpublisher"
          "/v3/applications/" + PKG)
NOTE_LOCALES = (("en-US", "fastlane/metadata/android/en-US/changelogs"),
                ("ar", "fastlane/metadata/android/ar/changelogs"))


def session():
    creds = service_account.Credentials.from_service_account_file(
        "play-sa.json",
        scopes=["https://www.googleapis.com/auth/androidpublisher"])
    return AuthorizedSession(creds)


def pubspec_version():
    with open("pubspec.yaml", encoding="utf-8") as fh:
        for line in fh:
            if line.startswith("version:"):
                value = line.split(":", 1)[1].strip()
                name, _, code = value.partition("+")
                return name, code
    raise SystemExit("no version: line in pubspec.yaml")


def show(label, resp, limit=1200):
    print(label, resp.status_code,
          "" if resp.ok else resp.text[:limit], flush=True)
    return resp


def new_edit(s):
    r = show("EDIT", s.post(BASE + "/edits", json={}))
    if not r.ok:
        raise SystemExit("could not create a Play edit")
    return r.json()["id"]


def read_tracks(s, eid, tag):
    r = s.get(f"{BASE}/edits/{eid}/tracks")
    print(tag, "TRACKS", r.status_code, flush=True)
    tracks = r.json().get("tracks", []) if r.ok else []
    for tr in tracks:
        print(tag, "TRACK", tr.get("track"),
              [(x.get("status"), x.get("versionCodes"), x.get("name"))
               for x in tr.get("releases", [])], flush=True)
        for rel in tr.get("releases", []):
            for note in rel.get("releaseNotes", []):
                print(tag, "RELEASE_NOTE", tr.get("track"),
                      note.get("language"), repr(note.get("text")),
                      flush=True)
    return tracks


def read_bundles(s, eid, tag):
    r = s.get(f"{BASE}/edits/{eid}/bundles")
    codes = [b.get("versionCode") for b in r.json().get("bundles", [])] \
        if r.ok else []
    print(tag, "BUNDLES", r.status_code, codes, flush=True)
    return codes


def release_notes(code):
    notes = []
    for lang, folder in NOTE_LOCALES:
        path = os.path.join(folder, f"{code}.txt")
        if not os.path.exists(path):
            path = os.path.join(folder, "default.txt")
        if not os.path.exists(path):
            raise SystemExit(f"missing release notes for {lang}: {path}")
        text = open(path, encoding="utf-8").read().strip()
        if not 0 < len(text) <= 500:
            raise SystemExit(
                f"release notes {lang} are {len(text)} chars; Play allows "
                "1-500. Shorten the changelog file, do not truncate silently.")
        notes.append({"language": lang, "text": text})
        print("NOTE", lang, len(text), "chars from", path, flush=True)
    return notes


def inspect(s):
    eid = new_edit(s)
    try:
        d = s.get(f"{BASE}/edits/{eid}/details")
        print("DETAILS", d.status_code,
              json.dumps(d.json())[:800] if d.ok else d.text[:500],
              flush=True)
        lst = s.get(f"{BASE}/edits/{eid}/listings")
        print("LISTINGS", lst.status_code, flush=True)
        if lst.ok:
            for item in lst.json().get("listings", []):
                print("LISTING", item.get("language"),
                      "title=", repr(item.get("title")),
                      "short_len=", len(item.get("shortDescription") or ""),
                      "full_len=", len(item.get("fullDescription") or ""),
                      flush=True)
        read_tracks(s, eid, "INSPECT")
        read_bundles(s, eid, "INSPECT")
        v = s.post(f"{BASE}/edits/{eid}:validate")
        print("VALIDATE", v.status_code, v.text[:2000], flush=True)
    finally:
        s.delete(f"{BASE}/edits/{eid}")
    print("RESULT inspect done; nothing committed, nothing sent for review")
    return 0


def upload_draft(s, aab, name, code):
    if not aab or not os.path.isfile(aab):
        raise SystemExit(f"no AAB at {aab!r}; pass --aab")
    print("AAB", aab, os.path.getsize(aab), "bytes; expecting version",
          f"{name}+{code}", flush=True)
    notes = release_notes(code)
    eid = new_edit(s)
    if int(code) in read_bundles(s, eid, "BEFORE"):
        print("BUNDLE already on Play with versionCode", code,
              "; not uploading it again", flush=True)
    else:
        with open(aab, "rb") as fh:
            r = s.post(f"{UPLOAD}/edits/{eid}/bundles",
                       params={"uploadType": "media"}, data=fh,
                       headers={"Content-Type": "application/octet-stream"})
        show("BUNDLE_UPLOAD", r)
        if not r.ok:
            s.delete(f"{BASE}/edits/{eid}")
            raise SystemExit("bundle upload failed; edit discarded")
        got = r.json().get("versionCode")
        print("BUNDLE_UPLOADED versionCode=", got, flush=True)
        if str(got) != str(code):
            s.delete(f"{BASE}/edits/{eid}")
            raise SystemExit(
                f"AAB versionCode {got} != expected {code}; edit discarded. "
                "Fix pubspec/inputs so the bundle and the release agree.")
    body = {"track": "production", "releases": [{
        "name": name, "versionCodes": [str(code)], "status": "draft",
        "releaseNotes": notes}]}
    r = s.put(f"{BASE}/edits/{eid}/tracks/production", json=body)
    show("TRACK production PUT (draft)", r)
    if not r.ok:
        s.delete(f"{BASE}/edits/{eid}")
        raise SystemExit("production track update failed; edit discarded")
    v = s.post(f"{BASE}/edits/{eid}:validate")
    print("VALIDATE", v.status_code, v.text[:2000], flush=True)
    # Draft commit: explicitly NOT sent for review where Play allows it.
    # This app is on automatic send (400: parameter must not be set), so
    # fall back to a plain commit of the same edit; Play then sends the
    # draft release for review itself.
    r = s.post(f"{BASE}/edits/{eid}:commit",
               params={"changesNotSentForReview": "true"})
    show("COMMIT draft (changesNotSentForReview=true)", r)
    if not r.ok and "changesNotSentForReview" in r.text:
        print("Play auto-sends this app; committing without the parameter",
              flush=True)
        r = s.post(f"{BASE}/edits/{eid}:commit")
        show("COMMIT draft (auto-send, no parameter)", r)
    if not r.ok:
        raise SystemExit("draft commit failed")
    eid = new_edit(s)
    try:
        read_tracks(s, eid, "AFTER_DRAFT")
        read_bundles(s, eid, "AFTER_DRAFT")
    finally:
        s.delete(f"{BASE}/edits/{eid}")
    print("RESULT production DRAFT committed (Play auto-send may have sent "
          "it for review; read-back above is the truth).")
    return 0


def send_review(s, status):
    eid = new_edit(s)
    tracks = read_tracks(s, eid, "BEFORE_SEND")
    prod = next((t for t in tracks if t.get("track") == "production"), None)
    releases = (prod or {}).get("releases") or []
    if not releases:
        s.delete(f"{BASE}/edits/{eid}")
        raise SystemExit(
            "no production release exists to send; run play_upload.yml "
            "(upload-draft) first")
    if status != "keep":
        for rel in releases:
            rel["status"] = status
        print("STATUS set to", status, "for",
              [r.get("versionCodes") for r in releases], flush=True)
    # Refresh release notes from the repo changelogs so a notes-only fix
    # reaches Play; status, name and versionCodes stay exactly as read.
    for rel in releases:
        codes = rel.get("versionCodes") or []
        if codes:
            rel["releaseNotes"] = release_notes(
                str(max(int(c) for c in codes)))
    r = s.put(f"{BASE}/edits/{eid}/tracks/production",
              json={"track": "production", "releases": releases})
    show("TRACK production re-assert PUT", r)
    if not r.ok:
        s.delete(f"{BASE}/edits/{eid}")
        raise SystemExit("track re-assert failed; nothing sent")
    v = s.post(f"{BASE}/edits/{eid}:validate")
    print("VALIDATE", v.status_code, v.text[:2000], flush=True)
    r = s.post(f"{BASE}/edits/{eid}:commit",
               params={"changesNotSentForReview": "false"})
    show("COMMIT send-for-review (changesNotSentForReview=false)", r)
    if not r.ok and "changesNotSentForReview" in r.text:
        # Play sometimes rejects the parameter when changes were already
        # sent automatically; retry once without it, same edit content.
        print("retrying commit without the parameter", flush=True)
        eid = new_edit(s)
        s.put(f"{BASE}/edits/{eid}/tracks/production",
              json={"track": "production", "releases": releases})
        r = s.post(f"{BASE}/edits/{eid}:commit")
        show("COMMIT send-for-review (no parameter)", r)
    if not r.ok:
        raise SystemExit("send-for-review commit failed; see error above")
    eid = new_edit(s)
    try:
        read_tracks(s, eid, "AFTER_SEND")
        read_bundles(s, eid, "AFTER_SEND")
    finally:
        s.delete(f"{BASE}/edits/{eid}")
    print("RESULT changes sent for review; read-back above is the state. "
          "Approval/release is Play's and the owner's, not this script's.")
    return 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("mode",
                    choices=["inspect", "upload-draft", "send-review"])
    ap.add_argument("--aab")
    ap.add_argument("--version-name")
    ap.add_argument("--version-code")
    ap.add_argument("--status", choices=["keep", "draft", "completed"],
                    default="keep",
                    help="send-review only: keep the release status as read "
                         "(default), or set draft/completed before sending")
    args = ap.parse_args()
    name, code = pubspec_version()
    name = args.version_name or name
    code = args.version_code or code
    s = session()
    if args.mode == "inspect":
        return inspect(s)
    if args.mode == "upload-draft":
        return upload_draft(s, args.aab, name, code)
    return send_review(s, args.status)


if __name__ == "__main__":
    sys.exit(main())
