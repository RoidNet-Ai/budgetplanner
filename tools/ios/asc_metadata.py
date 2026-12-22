#!/usr/bin/env python3
"""ASC metadata inspect/apply/verify for Budget Planner. Never submits.
apply: copyright, MANUAL release, categories, age rating, appInfoLocalizations
(name/subtitle/privacy), versionLocalizations (description/keywords/promo/
support/marketing/whatsNew). Source of truth: fastlane/metadata/ios/<locale>/. whatsNew is not editable
on a first version (ASC 409 STATE_ERROR), so it is kept in repo only.
inspect also reads copyright pattern of sibling RoidNet apps (read-only).
Auth env: ASC_KEY_P8/ASC_KEY_ID/ASC_ISSUER_ID/BUNDLE_ID."""
import json, os, sys, time
import jwt, requests
API = 'https://api.appstoreconnect.apple.com'
MODE = sys.argv[1] if len(sys.argv) > 1 else 'inspect'
LOCALES = ['en-US', 'ar-SA']
COPYRIGHT = '2026 RoidNet'
PRIVACY = 'https://roidnet.com/links/app-privacy.html'
SUPPORT = 'https://roidnet.com/'
MARKETING = 'https://roidnet.com/'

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
                         data=None if body is None else json.dumps(body), timeout=120)
    if r.status_code == 429:
        print('RATE_LIMIT_429 STOP', method, path); sys.exit(3)
    print(method, path, '->', r.status_code, flush=True)
    if r.status_code >= 300:
        print('  ERR', r.text[:700], flush=True)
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
            print('GET(next) ->', r.status_code); d = r.json()
        out += d.get('data', [])
        url = (d.get('links') or {}).get('next')
    return out

def rd(loc, name):
    p = f'fastlane/metadata/ios/{loc}/{name}'
    return open(p, encoding='utf-8').read().strip() if os.path.exists(p) else None

def app_by_bundle(bundle):
    apps = getall('/v1/apps', **{'filter[bundleId]': bundle, 'limit': 5})
    return apps[0] if apps else None

def main():
    app = app_by_bundle(os.environ['BUNDLE_ID'])
    print('APP', app['id'], app['attributes'])
    app_id = app['id']
    versions = getall(f'/v1/apps/{app_id}/appStoreVersions',
                      **{'filter[platform]': 'IOS', 'limit': 50})
    for v in versions:
        print('VERSION', v['id'], v['attributes'])
    ver = versions[0]
    if MODE == 'inspect':
        for sib in ('com.roidnet.kpssales', 'com.roidnet.ehliyetisinav',
                    'com.roidnet.ehliyetisinav'.replace('ehliyetisinav', 'ehliyetsinav'),
                    'com.roidnet.series7series63', 'com.roidnet.yds'):
            try:
                a = app_by_bundle(sib)
                if not a:
                    print('SIBLING', sib, 'not found'); continue
                vs = getall(f"/v1/apps/{a['id']}/appStoreVersions",
                            **{'filter[platform]': 'IOS', 'limit': 5})
                for v in vs[:2]:
                    print('SIBLING_COPYRIGHT', sib,
                          v['attributes'].get('versionString'),
                          repr(v['attributes'].get('copyright')))
            except Exception as e:
                print('SIBLING_ERR', sib, e)
    infos = getall(f'/v1/apps/{app_id}/appInfos', limit=10)
    for info in infos:
        print('APPINFO', info['id'], info['attributes'],
              json.dumps(info.get('relationships') or {})[:600])
        locs = getall(f"/v1/appInfos/{info['id']}/appInfoLocalizations", limit=50)
        for l in locs:
            print('APPINFO_LOC', l['attributes'])
        if MODE == 'apply':
            # categories: Finance primary, Education secondary
            body = {'data': {'type': 'appInfos', 'id': info['id'], 'relationships': {
                'primaryCategory': {'data': {'type': 'appCategories', 'id': 'FINANCE'}},
                'secondaryCategory': {'data': {'type': 'appCategories', 'id': 'EDUCATION'}}}}}
            call('PATCH', f"/v1/appInfos/{info['id']}", body)
            for l in locs:
                loc = l['attributes']['locale']
                if loc not in LOCALES:
                    continue
                attrs = {'name': rd(loc, 'name.txt'), 'subtitle': rd(loc, 'subtitle.txt'),
                         'privacyPolicyUrl': PRIVACY}
                attrs = {k: v for k, v in attrs.items() if v}
                print('PATCH appInfoLoc', loc, {k: (len(v), v[:60]) for k, v in attrs.items()})
                call('PATCH', f"/v1/appInfoLocalizations/{l['id']}",
                     {'data': {'type': 'appInfoLocalizations', 'id': l['id'], 'attributes': attrs}})
    # age rating
    s, d = call('GET', f'/v1/apps/{app_id}/ageRatingDeclaration')
    print('AGE_RATING', s, json.dumps((d.get('data') or {}).get('attributes'))[:1200])
    if MODE == 'apply' and d.get('data'):
        aid = d['data']['id']; cur = d['data']['attributes']
        attrs = {}
        for k, v in cur.items():
            if isinstance(v, bool):
                attrs[k] = False
            elif isinstance(v, str) and v not in ('NONE',):
                attrs[k] = 'NONE'
        if attrs:
            print('PATCH ageRating', attrs)
            call('PATCH', f'/v1/ageRatingDeclarations/{aid}',
                 {'data': {'type': 'ageRatingDeclarations', 'id': aid, 'attributes': attrs}})
    # version fields
    if MODE == 'apply':
        attrs = {'releaseType': 'AFTER_APPROVAL'}
        if not ver['attributes'].get('copyright'):
            attrs['copyright'] = COPYRIGHT
        print('COPYRIGHT_EXISTING', repr(ver['attributes'].get('copyright')))
        print('PATCH version', attrs)
        call('PATCH', f"/v1/appStoreVersions/{ver['id']}",
             {'data': {'type': 'appStoreVersions', 'id': ver['id'], 'attributes': attrs}})
    vlocs = getall(f"/v1/appStoreVersions/{ver['id']}/appStoreVersionLocalizations", limit=50)
    for l in vlocs:
        a = l['attributes']
        print('VER_LOC', a.get('locale'),
              {k: (len(v) if isinstance(v, str) else v) for k, v in a.items()})
        print('VER_LOC_TEXT', a.get('locale'), 'promo=', repr(a.get('promotionalText')),
              'keywords=', repr(a.get('keywords')), 'support=', a.get('supportUrl'),
              'marketing=', a.get('marketingUrl'))
        print('VER_LOC_DESC_TAIL', a.get('locale'), repr((a.get('description') or '')[-260:]))
        if MODE == 'apply' and a.get('locale') in LOCALES:
            loc = a['locale']
            attrs = {'description': rd(loc, 'description.txt'),
                     'keywords': rd(loc, 'keywords.txt'),
                     'promotionalText': rd(loc, 'promotional_text.txt'),
                     'supportUrl': SUPPORT, 'marketingUrl': MARKETING}
            attrs = {k: v for k, v in attrs.items() if v}
            print('PATCH verLoc', loc, {k: len(v) for k, v in attrs.items()},
                  'promo_len=', len(attrs.get('promotionalText') or ''))
            call('PATCH', f"/v1/appStoreVersionLocalizations/{l['id']}",
                 {'data': {'type': 'appStoreVersionLocalizations', 'id': l['id'],
                           'attributes': attrs}})
    if MODE in ('apply', 'verify'):
        print('=== READBACK ===')
        s, d = call('GET', f"/v1/appStoreVersions/{ver['id']}")
        print('READBACK_VERSION', d['data']['attributes'])
        for info in getall(f'/v1/apps/{app_id}/appInfos', limit=10):
            print('READBACK_APPINFO', info['attributes'],
                  json.dumps(info.get('relationships') or {})[:600])
            for l in getall(f"/v1/appInfos/{info['id']}/appInfoLocalizations", limit=50):
                print('READBACK_APPINFO_LOC', l['attributes'])
        s, d = call('GET', f'/v1/apps/{app_id}/ageRatingDeclaration')
        print('READBACK_AGE', json.dumps((d.get('data') or {}).get('attributes'))[:1200])
        for l in getall(f"/v1/appStoreVersions/{ver['id']}/appStoreVersionLocalizations", limit=50):
            a = l['attributes']
            print('READBACK_VER_LOC', a.get('locale'),
                  'promo_len=', len(a.get('promotionalText') or ''),
                  'promo=', repr(a.get('promotionalText')),
                  'keywords=', repr(a.get('keywords')),
                  'desc_len=', len(a.get('description') or ''),
                  'support=', a.get('supportUrl'), 'marketing=', a.get('marketingUrl'),
                  'whatsNew_len=', len(a.get('whatsNew') or ''))
            print('READBACK_DESC_TAIL', a.get('locale'), repr((a.get('description') or '')[-260:]))
    return 0

if __name__ == '__main__':
    sys.exit(main())
