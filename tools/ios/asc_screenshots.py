#!/usr/bin/env python3
"""Replace Apple screenshot sets with redesigned 10/10 per locale/size.
inspect: counts/dimensions/states only. apply: delete existing in the two
iPhone sets, upload 10 each, poll COMPLETE, independent readback.
Never submits. Auth env: ASC_KEY_P8/ASC_KEY_ID/ASC_ISSUER_ID/BUNDLE_ID."""
import hashlib, json, os, sys, time
import jwt, requests
from PIL import Image
API = 'https://api.appstoreconnect.apple.com'
MODE = sys.argv[1] if len(sys.argv) > 1 else 'inspect'
SETS = {  # displayType -> (folder suffix, (w,h))
    'APP_IPHONE_67': ('designed', (1320, 2868)),
    'APP_IPHONE_61': ('designed-1179x2556', (1179, 2556)),
}
LOCALES = ['en-US', 'ar-SA']

def token():
    now = int(time.time())
    return jwt.encode({'iss': os.environ['ASC_ISSUER_ID'], 'iat': now,
                       'exp': now + 900, 'aud': 'appstoreconnect-v1'},
                      os.environ['ASC_KEY_P8'], algorithm='ES256',
                      headers={'kid': os.environ['ASC_KEY_ID'], 'typ': 'JWT'})

def call(method, path, body=None, **params):
    h = {'Authorization': 'Bearer ' + token()}
    if body is not None:
        h['Content-Type'] = 'application/json'
    r = requests.request(method, API + path, headers=h, params=params,
                         data=None if body is None else json.dumps(body), timeout=180)
    if r.status_code == 429:
        print('RATE_LIMIT_429 STOP', method, path); sys.exit(3)
    if r.status_code >= 300:
        print(method, path, '->', r.status_code, r.text[:700], flush=True)
    try:
        return r.status_code, (r.json() if r.content else {})
    except Exception:
        return r.status_code, {}

def getall(path, **params):
    out, url, first = [], path, True
    while url:
        if first:
            s, d = call('GET', url, **params); first = False
        else:
            r = requests.get(url, headers={'Authorization': 'Bearer ' + token()}, timeout=120)
            d = r.json()
        out += d.get('data', [])
        url = (d.get('links') or {}).get('next')
    return out

def sets_and_shots(loc_id):
    out = {}
    for st in getall(f'/v1/appStoreVersionLocalizations/{loc_id}/appScreenshotSets', limit=50):
        dt = st['attributes'].get('screenshotDisplayType')
        shots = getall(f"/v1/appScreenshotSets/{st['id']}/appScreenshots", limit=50)
        out[dt] = (st['id'], shots)
        print('SET', dt, st['id'], 'count=', len(shots))
        for sh in shots:
            a = sh['attributes']
            print('  SHOT', a.get('fileName'), a.get('imageAsset'),
                  'state=', (a.get('assetDeliveryState') or {}).get('state'))
    return out

def upload(set_id, path):
    data = open(path, 'rb').read()
    body = {'data': {'type': 'appScreenshots',
                     'attributes': {'fileName': os.path.basename(path),
                                    'fileSize': len(data)},
                     'relationships': {'appScreenshotSet': {
                         'data': {'type': 'appScreenshotSets', 'id': set_id}}}}}
    s, d = call('POST', '/v1/appScreenshots', body)
    if s >= 300:
        raise RuntimeError(f'reserve {path} -> {s}')
    shot = d['data']; sid = shot['id']
    for op in shot['attributes'].get('uploadOperations') or []:
        off, ln = op['offset'], op['length']
        headers = {h['name']: h['value'] for h in op.get('requestHeaders') or []}
        r = requests.request(op['method'], op['url'], data=data[off:off + ln],
                             headers=headers, timeout=300)
        print('  PART', path, r.status_code)
        if r.status_code >= 300:
            raise RuntimeError(f'upload part {path} -> {r.status_code} {r.text[:300]}')
    md5 = hashlib.md5(data).hexdigest()
    s, d = call('PATCH', f'/v1/appScreenshots/{sid}',
                {'data': {'type': 'appScreenshots', 'id': sid,
                          'attributes': {'uploaded': True, 'sourceFileChecksum': md5}}})
    print('  COMMIT', path, s, sid)
    return sid

def main():
    apps = getall('/v1/apps', **{'filter[bundleId]': os.environ['BUNDLE_ID'], 'limit': 5})
    app_id = apps[0]['id']; print('APP', app_id)
    versions = getall(f'/v1/apps/{app_id}/appStoreVersions',
                      **{'filter[platform]': 'IOS', 'limit': 50})
    ver = versions[0]
    print('VERSION', ver['attributes'].get('versionString'),
          ver['attributes'].get('appStoreState'))
    vlocs = {l['attributes']['locale']: l['id'] for l in
             getall(f"/v1/appStoreVersions/{ver['id']}/appStoreVersionLocalizations", limit=50)}
    print('LOCALES', sorted(vlocs))
    for loc in LOCALES:
        print('== LOCALE', loc)
        existing = sets_and_shots(vlocs[loc])
        if MODE != 'apply':
            continue
        for dt, (folder, dims) in SETS.items():
            files = [f'fastlane/screenshots/{loc}/{folder}/{i:02d}.png' for i in range(1, 11)]
            for f in files:
                assert Image.open(f).size == dims, (f, Image.open(f).size, dims)
            if dt in existing:
                set_id, shots = existing[dt]
                for sh in shots:
                    s, _ = call('DELETE', f"/v1/appScreenshots/{sh['id']}")
                    print('DELETED_OLD', loc, dt, sh['id'], s)
            else:
                body = {'data': {'type': 'appScreenshotSets',
                                 'attributes': {'screenshotDisplayType': dt},
                                 'relationships': {'appStoreVersionLocalization': {
                                     'data': {'type': 'appStoreVersionLocalizations',
                                              'id': vlocs[loc]}}}}}
                s, d = call('POST', '/v1/appScreenshotSets', body)
                set_id = d['data']['id']; print('CREATED_SET', loc, dt, set_id)
            for f in files:
                print('UPLOAD', loc, dt, f)
                upload(set_id, f)
    if MODE in ('apply', 'verify'):
        # poll until COMPLETE (max ~10 min), then final readback
        for attempt in range(30):
            print(f'=== READBACK attempt {attempt} ===')
            all_complete = True; summary = []
            for loc in LOCALES:
                existing = sets_and_shots(vlocs[loc])
                for dt, (folder, dims) in SETS.items():
                    shots = existing.get(dt, (None, []))[1]
                    states = [(sh['attributes'].get('assetDeliveryState') or {}).get('state')
                              for sh in shots]
                    summary.append(f'{loc} {dt} count={len(shots)} states={states}')
                    if len(shots) != 10 or any(st != 'COMPLETE' for st in states):
                        all_complete = False
            for line in summary:
                print('SUMMARY', line)
            if all_complete:
                print('ALL_COMPLETE_10x2x2'); return 0
            time.sleep(20)
        print('NOT_ALL_COMPLETE'); return 1
    return 0

if __name__ == '__main__':
    sys.exit(main())
