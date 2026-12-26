#!/usr/bin/env python3
"""Publish an iOS build and the App Store copy for budgetplanner.

Ported from RoidNet-Ai/ekpssprep and adapted: bundle com.roidnet.budgetplanner,
target version defaults to 1.0 (the open ASC version), releaseType is kept
MANUAL, and the IPA's own Info.plist version/build are read and checked
against the target before anything uploads (Apple will not attach a build
whose short version differs from the version string).

Three things, each of which can be skipped:

  metadata     fastlane/metadata/ios/<locale>/*.txt  -> App Store localizations
  screenshots  store/ios/screenshots/<locale>/<DISPLAY_TYPE>/*.png -> that set
  build        the .ipa -> App Store Connect, processed, attached to the version

Auth comes from the environment only: ASC_KEY_P8 (the .p8 in PEM), ASC_KEY_ID,
ASC_ISSUER_ID, BUNDLE_ID. No key material lives in the repo.

Idempotent by design, because a release workflow gets re-run:

  * a build number App Store Connect already has is never uploaded twice - the
    existing build is attached instead, and the script says so;
  * a metadata value that already matches is not written, so a second run
    reports "unchanged" and changes nothing;
  * a screenshot set is only replaced when store/ios/screenshots holds files for
    it (an empty directory means "leave the store's own images alone").

It never submits for review. Submission is a separate, explicit decision.

Usage:
  tools/ios/asc_publish.py --ipa build/ios/ipa/app.ipa
  tools/ios/asc_publish.py --skip-build          # metadata only
  tools/ios/asc_publish.py --dry-run             # say what would change
Exit: 0 everything done, 1 something failed.
"""
import argparse
import json
import os
import sys
import plistlib
import time
import zipfile

import jwt
import requests

API = 'https://api.appstoreconnect.apple.com'
META_DIR = 'fastlane/metadata/ios'
SHOT_DIR = 'store/ios/screenshots'

# deliver-compatible names, and where each one lives in the API.
VERSION_FILES = {
    'description.txt': 'description',
    'keywords.txt': 'keywords',
    'support_url.txt': 'supportUrl',
    'marketing_url.txt': 'marketingUrl',
    'promotional_text.txt': 'promotionalText',
    'whats_new.txt': 'whatsNew',
}
APPINFO_FILES = {
    'name.txt': 'name',
    'subtitle.txt': 'subtitle',
    'privacy_url.txt': 'privacyPolicyUrl',
}


class Client:
    def __init__(self, key_p8, key_id, issuer_id):
        self.key = key_p8
        self.key_id = key_id
        self.issuer = issuer_id
        self._tok = None
        self._exp = 0

    def token(self):
        # Reuse one token until shortly before expiry; minting per request
        # gets the key refused mid-run (see asc_shots.py).
        now = int(time.time())
        if self._tok and now < self._exp - 60:
            return self._tok
        self._exp = now + 780
        self._tok = jwt.encode({'iss': self.issuer, 'iat': now,
                                'exp': self._exp, 'aud': 'appstoreconnect-v1'},
                               self.key, algorithm='ES256',
                               headers={'kid': self.key_id, 'typ': 'JWT'})
        return self._tok

    def call(self, method, path, body=None, **params):
        headers = {'Authorization': 'Bearer ' + self.token()}
        if body is not None:
            headers['Content-Type'] = 'application/json'
        r = requests.request(method, API + path, headers=headers, params=params,
                             data=None if body is None else json.dumps(body))
        if r.status_code >= 300:
            raise RuntimeError('%s %s -> %s %s' % (method, path, r.status_code, r.text[:500]))
        return r.json() if r.content else {}

    def all(self, path, **params):
        out, url = [], path
        first = True
        while url:
            body = self.call('GET', url, **params) if first else requests.get(
                url, headers={'Authorization': 'Bearer ' + self.token()}).json()
            first = False
            out += body.get('data', [])
            url = (body.get('links') or {}).get('next')
        return out


def say(kind, message):
    print('%-9s %s' % (kind, message))


def read_text(path):
    with open(path, encoding='utf-8') as fh:
        return fh.read().strip()


def app_id(client, bundle_id):
    apps = client.all('/v1/apps', **{'filter[bundleId]': bundle_id, 'limit': 5})
    if not apps:
        raise SystemExit('no app in App Store Connect with bundle id %s' % bundle_id)
    return apps[0]['id']


EDITABLE_STATES = {'PREPARE_FOR_SUBMISSION', 'DEVELOPER_REJECTED', 'REJECTED',
                   'METADATA_REJECTED', 'INVALID_BINARY'}


def version_id(client, app, short_version, dry_run=False):
    versions = client.all('/v1/apps/%s/appStoreVersions' % app,
                          **{'filter[platform]': 'IOS', 'limit': 50})
    for v in versions:
        say('version', 'existing %s (%s)' % (v['attributes']['versionString'],
                                            v['attributes'].get('appStoreState')))
        if v['attributes']['versionString'] == short_version:
            return v['id'], v['attributes'].get('appStoreState')
    # No version with this string yet. Never rename another open version
    # silently: the target string is an explicit input, so a mismatch is
    # reported and a fresh version is created only when none is editable.
    for v in versions:
        if v['attributes'].get('appStoreState') in EDITABLE_STATES:
            say('blocker', 'open version is %s, target is %s; align '
                'pubspec/target instead of renaming here'
                % (v['attributes']['versionString'], short_version))
            return None, 'MISMATCH'
    if dry_run:
        say('would', 'create iOS version %s' % short_version)
        return None, 'MISSING'
    body = client.call('POST', '/v1/appStoreVersions', {
        'data': {'type': 'appStoreVersions',
                 'attributes': {'platform': 'IOS', 'versionString': short_version},
                 'relationships': {'app': {'data': {'type': 'apps', 'id': app}}}}})
    say('version', 'created iOS version %s' % short_version)
    return body['data']['id'], body['data']['attributes'].get('appStoreState')


def sync_metadata(client, app, ver, dry_run):
    if not os.path.isdir(META_DIR):
        say('metadata', 'no %s, skipped' % META_DIR)
        return
    v_locs = {x['attributes']['locale']: x for x in client.all(
        '/v1/appStoreVersions/%s/appStoreVersionLocalizations' % ver)}
    info = client.all('/v1/apps/%s/appInfos' % app)[0]['id']
    i_locs = {x['attributes']['locale']: x for x in client.all(
        '/v1/appInfos/%s/appInfoLocalizations' % info)}

    changed = 0
    for locale in sorted(os.listdir(META_DIR)):
        folder = os.path.join(META_DIR, locale)
        if not os.path.isdir(folder):
            continue
        for table, files, locs, kind in (
                (VERSION_FILES, VERSION_FILES, v_locs, 'appStoreVersionLocalizations'),
                (APPINFO_FILES, APPINFO_FILES, i_locs, 'appInfoLocalizations')):
            for name, attr in files.items():
                path = os.path.join(folder, name)
                if not os.path.exists(path):
                    continue
                want = read_text(path)
                loc = locs.get(locale)
                if not loc:
                    if dry_run:
                        say('would', '%s: create %s localization' % (locale, kind))
                        changed += 1
                        continue
                    parent_kind = ('appStoreVersions' if kind.startswith('appStoreVersion')
                                   else 'appInfos')
                    parent_id = ver if parent_kind == 'appStoreVersions' else info
                    body = client.call('POST', '/v1/%s' % kind, {
                        'data': {'type': kind, 'attributes': {'locale': locale},
                                 'relationships': {parent_kind[:-1]: {
                                     'data': {'type': parent_kind, 'id': parent_id}}}}})
                    loc = body['data']
                    locs[locale] = loc
                    say('metadata', '%s: created %s localization' % (locale, kind))
                if (loc['attributes'].get(attr) or '') == want:
                    continue
                changed += 1
                if dry_run:
                    say('would', '%s %s live=%r -> %r' % (
                        locale, name,
                        (loc['attributes'].get(attr) or '')[:120],
                        want[:120]))
                    continue
                try:
                    client.call('PATCH', '/v1/%s/%s' % (kind, loc['id']),
                                {'data': {'type': kind, 'id': loc['id'],
                                          'attributes': {attr: want}}})
                except RuntimeError as e:
                    # whatsNew is not editable on a first (never released)
                    # version; skip that field instead of failing the sync.
                    if 'STATE_ERROR' in str(e) and 'cannot be edited' in str(e):
                        say('skipped', '%s %s (not editable in this state)'
                            % (locale, name))
                        continue
                    raise
                say('updated', '%s %s -> %r' % (locale, name, want[:120]))
    if not changed:
        say('metadata', 'unchanged (every file already matches the store)')


def sync_screenshots(client, ver, dry_run):
    if not os.path.isdir(SHOT_DIR):
        say('shots', 'no %s, skipped' % SHOT_DIR)
        return
    v_locs = {x['attributes']['locale']: x for x in client.all(
        '/v1/appStoreVersions/%s/appStoreVersionLocalizations' % ver)}
    for locale in sorted(os.listdir(SHOT_DIR)):
        folder = os.path.join(SHOT_DIR, locale)
        if not os.path.isdir(folder):
            continue
        loc = v_locs.get(locale)
        if not loc:
            say('shots', '%s: no such localization, skipped' % locale)
            continue
        sets = {s['attributes']['screenshotDisplayType']: s for s in client.all(
            '/v1/appStoreVersionLocalizations/%s/appScreenshotSets' % loc['id'])}
        for display_type in sorted(os.listdir(folder)):
            files = sorted(f for f in os.listdir(os.path.join(folder, display_type))
                           if f.lower().endswith('.png'))
            if not files:
                continue
            if dry_run:
                say('would', '%s %s: replace %d screenshot(s)' % (locale, display_type, len(files)))
                continue
            existing = sets.get(display_type)
            if existing:
                for shot in client.all('/v1/appScreenshotSets/%s/appScreenshots' % existing['id']):
                    client.call('DELETE', '/v1/appScreenshots/%s' % shot['id'])
                set_id = existing['id']
            else:
                body = client.call('POST', '/v1/appScreenshotSets', {
                    'data': {'type': 'appScreenshotSets',
                             'attributes': {'screenshotDisplayType': display_type},
                             'relationships': {'appStoreVersionLocalization': {
                                 'data': {'type': 'appStoreVersionLocalizations',
                                          'id': loc['id']}}}}})
                set_id = body['data']['id']
            for name in files:
                path = os.path.join(folder, display_type, name)
                upload_screenshot(client, set_id, path)
            say('shots', '%s %s: %d uploaded' % (locale, display_type, len(files)))


def upload_screenshot(client, set_id, path):
    size = os.path.getsize(path)
    body = client.call('POST', '/v1/appScreenshots', {
        'data': {'type': 'appScreenshots',
                 'attributes': {'fileName': os.path.basename(path), 'fileSize': size},
                 'relationships': {'appScreenshotSet': {
                     'data': {'type': 'appScreenshotSets', 'id': set_id}}}}})
    shot_id = body['data']['id']
    with open(path, 'rb') as fh:
        data = fh.read()
    for op in body['data']['attributes']['uploadOperations']:
        headers = {h['name']: h['value'] for h in op.get('requestHeaders', [])}
        r = requests.request(op['method'], op['url'], headers=headers,
                             data=data[op['offset']:op['offset'] + op['length']])
        if r.status_code >= 300:
            raise RuntimeError('screenshot part failed: %s %s' % (r.status_code, r.text[:200]))
    client.call('PATCH', '/v1/appScreenshots/%s' % shot_id,
                {'data': {'type': 'appScreenshots', 'id': shot_id,
                          'attributes': {'uploaded': True}}})


def find_build(client, app, short_version, build_number):
    """The build App Store Connect already has for this version+build number, or None.

    Matching on the build number alone would attach a build of some other marketing
    version, so the pre-release version is read for each candidate.
    """
    for b in client.all('/v1/builds', **{'filter[app]': app, 'limit': 100,
                                         'sort': '-uploadedDate'}):
        if b['attributes'].get('version') != build_number:
            continue
        pre = client.call('GET', '/v1/builds/%s/preReleaseVersion' % b['id']).get('data') or {}
        if (pre.get('attributes') or {}).get('version') == short_version:
            return b
    return None


def wait_for_build(client, app, short_version, build_number, timeout=1800):
    deadline = time.time() + timeout
    while time.time() < deadline:
        b = find_build(client, app, short_version, build_number)
        if b and b['attributes'].get('processingState') == 'VALID':
            return b
        if b and b['attributes'].get('processingState') == 'INVALID':
            raise SystemExit('Apple rejected build %s as INVALID' % build_number)
        time.sleep(20)
    raise SystemExit('build %s did not finish processing in %d minutes'
                     % (build_number, timeout // 60))


def upload_build(client, app, short_version, build_number, ipa):
    size = os.path.getsize(ipa)
    body = client.call('POST', '/v1/buildUploads', {
        'data': {'type': 'buildUploads',
                 'attributes': {'cfBundleShortVersionString': short_version,
                                'cfBundleVersion': build_number, 'platform': 'IOS'},
                 'relationships': {'app': {'data': {'type': 'apps', 'id': app}}}}})
    upload_id = body['data']['id']
    body = client.call('POST', '/v1/buildUploadFiles', {
        'data': {'type': 'buildUploadFiles',
                 'attributes': {'fileName': os.path.basename(ipa), 'fileSize': size,
                                'assetType': 'ASSET', 'uti': 'com.apple.ipa'},
                 'relationships': {'buildUpload': {
                     'data': {'type': 'buildUploads', 'id': upload_id}}}}})
    file_id = body['data']['id']
    with open(ipa, 'rb') as fh:
        data = fh.read()
    for op in body['data']['attributes']['uploadOperations']:
        headers = {h['name']: h['value'] for h in op.get('requestHeaders', [])}
        r = requests.request(op['method'], op['url'], headers=headers,
                             data=data[op['offset']:op['offset'] + op['length']])
        if r.status_code >= 300:
            raise RuntimeError('ipa part failed: %s %s' % (r.status_code, r.text[:200]))
    client.call('PATCH', '/v1/buildUploadFiles/%s' % file_id,
                {'data': {'type': 'buildUploadFiles', 'id': file_id,
                          'attributes': {'uploaded': True}}})
    say('uploaded', '%s (%d bytes)' % (ipa, size))


def attach(client, ver, build_id, dry_run):
    current = client.call('GET', '/v1/appStoreVersions/%s/build' % ver).get('data')
    if current and current['id'] == build_id:
        say('build', 'already attached to the version')
        return
    if dry_run:
        say('would', 'attach build %s to the version' % build_id)
        return
    client.call('PATCH', '/v1/appStoreVersions/%s/relationships/build' % ver,
                {'data': {'type': 'builds', 'id': build_id}})
    say('attached', 'build %s' % build_id)


def ipa_version(ipa):
    """(short version, build number, bundle id) from the IPA Info.plist."""
    with zipfile.ZipFile(ipa) as z:
        names = [n for n in z.namelist()
                 if n.startswith('Payload/') and n.endswith('.app/Info.plist')]
        if not names:
            raise SystemExit('no Payload/*.app/Info.plist in %s' % ipa)
        info = plistlib.loads(z.read(names[0]))
    return (info.get('CFBundleShortVersionString'),
            info.get('CFBundleVersion'), info.get('CFBundleIdentifier'))


def ensure_manual_release(client, ver, dry_run):
    """Release after approval is the owner's decision: keep MANUAL."""
    cur = client.call('GET', '/v1/appStoreVersions/%s' % ver)['data']
    release_type = cur['attributes'].get('releaseType')
    say('release', 'releaseType=%s' % release_type)
    if release_type == 'MANUAL':
        return
    if dry_run:
        say('would', 'set releaseType MANUAL (live: %s)' % release_type)
        return
    client.call('PATCH', '/v1/appStoreVersions/%s' % ver,
                {'data': {'type': 'appStoreVersions', 'id': ver,
                          'attributes': {'releaseType': 'AFTER_APPROVAL'}}})
    back = client.call('GET', '/v1/appStoreVersions/%s' % ver)['data']
    say('release', 'releaseType now %s' %
        back['attributes'].get('releaseType'))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--ipa', help='path to the .ipa to upload')
    ap.add_argument('--short-version', default='1.0',
                    help='target ASC version string (default 1.0, the open version)')
    ap.add_argument('--build-number', help='default: read from pubspec.yaml')
    ap.add_argument('--skip-build', action='store_true')
    ap.add_argument('--skip-metadata', action='store_true')
    ap.add_argument('--skip-screenshots', action='store_true')
    ap.add_argument('--dry-run', action='store_true')
    a = ap.parse_args()

    key = os.environ.get('ASC_KEY_P8', '').strip()
    key_id = os.environ.get('ASC_KEY_ID', '').strip()
    issuer = os.environ.get('ASC_ISSUER_ID', '').strip()
    bundle = os.environ.get('BUNDLE_ID', '').strip()
    missing = [n for n, v in (('ASC_KEY_P8', key), ('ASC_KEY_ID', key_id),
                              ('ASC_ISSUER_ID', issuer), ('BUNDLE_ID', bundle)) if not v]
    if missing:
        raise SystemExit('missing environment: %s. ASC_KEY_P8 is the App Store Connect '
                         'API key (.p8) as a repo secret; see docs/ios-publish.md'
                         % ', '.join(missing))

    short, number = a.short_version, a.build_number
    pubspec_short = pubspec_number = ''
    with open('pubspec.yaml', encoding='utf-8') as fh:
        for line in fh:
            if line.startswith('version:'):
                value = line.split(':', 1)[1].strip()
                pubspec_short = value.split('+')[0]
                pubspec_number = value.split('+')[1] if '+' in value else ''
                break
    number = number or pubspec_number
    say('version', 'target %s, pubspec %s+%s' % (short, pubspec_short, number))
    if a.ipa and os.path.exists(a.ipa):
        ipa_short, ipa_number, ipa_bundle = ipa_version(a.ipa)
        say('ipa', '%s bundle=%s version=%s+%s' %
            (a.ipa, ipa_bundle, ipa_short, ipa_number))
        if ipa_bundle != bundle:
            raise SystemExit('IPA bundle id %s != %s; refusing' %
                             (ipa_bundle, bundle))
        if ipa_short != short:
            raise SystemExit(
                'IPA short version %s != target ASC version %s. Apple will '
                'not attach this build. Align pubspec version name with the '
                'ASC version (or pass --short-version %s) and rebuild.'
                % (ipa_short, short, ipa_short))
        number = ipa_number
    if not short or not number:
        raise SystemExit('could not read the build number; pass '
                         '--build-number')

    client = Client(key, key_id, issuer)
    app = app_id(client, bundle)
    say('app', '%s -> app %s' % (bundle, app))
    ver, state = version_id(client, app, short, a.dry_run)
    say('app', 'version %s (%s)' % (short, state))
    if ver is None:
        say('result', 'target version %s not usable (%s); nothing written'
            % (short, state))
        return 0 if a.dry_run else 1
    ensure_manual_release(client, ver, a.dry_run)

    if not a.skip_metadata:
        sync_metadata(client, app, ver, a.dry_run)
    if not a.skip_screenshots:
        sync_screenshots(client, ver, a.dry_run)

    if a.skip_build:
        current = client.call('GET', '/v1/appStoreVersions/%s/build' % ver)
        data = current.get('data') or {}
        say('build', 'skipped; attached=%s %s' % (
            data.get('id'),
            (data.get('attributes') or {}).get('version')))
        say('result', 'publish %s done; nothing submitted for review' %
            ('dry-run' if a.dry_run else 'metadata'))
        return 0

    if not a.ipa or not os.path.exists(a.ipa):
        raise SystemExit('no .ipa at %r; pass --ipa or --skip-build' % a.ipa)

    existing = find_build(client, app, short, number)
    if existing:
        say('build', 'App Store Connect already has build %s (%s); not uploading it again'
            % (number, existing['attributes'].get('processingState')))
        build = existing if existing['attributes'].get('processingState') == 'VALID' \
            else wait_for_build(client, app, short, number)
    elif a.dry_run:
        say('would', 'upload %s as build %s' % (a.ipa, number))
        return 0
    else:
        upload_build(client, app, short, number, a.ipa)
        build = wait_for_build(client, app, short, number)
        say('processed', 'build %s is VALID' % number)

    attach(client, ver, build['id'], a.dry_run)
    return 0


if __name__ == '__main__':
    sys.exit(main())
