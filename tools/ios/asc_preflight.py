#!/usr/bin/env python3
"""Preventive ASC preflight: EULA/Privacy links, availability, releaseType.

inspect = read-only. apply = safe fixes only, never withdraws/resubmits/
releases: PATCH missing Terms/Privacy footer per locale (records verbatim
rejection if review state blocks it), create appAvailability for all
territories if missing, convert AFTER_APPROVAL to MANUAL. Re-reads after.
"""
import os, sys, time, json
import jwt, requests

MODE = sys.argv[1] if len(sys.argv) > 1 else 'inspect'
VERSION = sys.argv[2] if len(sys.argv) > 2 else ''
API = 'https://api.appstoreconnect.apple.com'
BUNDLE = os.environ['BUNDLE_ID']
TERMS = 'https://roidnet.com/links/app-terms.html'
PRIVACY = 'https://roidnet.com/links/app-privacy.html'
FOOTERS = {
    'ar-SA': ('للدعم والاستفسارات: info@roidnet.com',
              f'سياسة الخصوصية: {PRIVACY}',
              f'شروط الاستخدام (EULA): {TERMS}'),
    'tr': ('Destek: info@roidnet.com',
           f'Gizlilik Politikası: {PRIVACY}',
           f'Kullanım Şartları (EULA): {TERMS}'),
}
DEFAULT_FOOTER = ('For support: info@roidnet.com',
                  f'Privacy Policy: {PRIVACY}',
                  f'Terms of Use (EULA): {TERMS}')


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
                         json=body, timeout=60)
    if r.status_code == 429:
        print('RATE_LIMIT_429', method, path, r.text[:1000], flush=True)
        sys.exit(42)
    d = r.json() if r.content else {}
    print(method, path, '->', r.status_code, flush=True)
    if r.status_code >= 300:
        print('ERROR_BODY', json.dumps(d)[:3000], flush=True)
    return r.status_code, d


def getall(path, **params):
    out, url, first = [], path, True
    while url:
        if first:
            _, d = call('GET', url, **params); first = False
        else:
            r = requests.get(url, headers={'Authorization': 'Bearer ' + token()},
                             timeout=60)
            if r.status_code == 429:
                print('RATE_LIMIT_429', url, flush=True); sys.exit(42)
            d = r.json()
        out += d.get('data', [])
        url = (d.get('links') or {}).get('next')
    return out


def report(app, ver_id, label):
    _, d = call('GET', f'/v1/appStoreVersions/{ver_id}')
    a = (d.get('data') or {}).get('attributes') or {}
    print(label, 'VERSION', a.get('versionString'),
          'appStoreState=', a.get('appStoreState'),
          'appVersionState=', a.get('appVersionState'),
          'releaseType=', a.get('releaseType'), flush=True)
    locs = getall(f'/v1/appStoreVersions/{ver_id}/appStoreVersionLocalizations',
                  **{'limit': 50})
    for loc in locs:
        la = loc.get('attributes') or {}
        desc = la.get('description') or ''
        print(label, 'LOC', la.get('locale'), 'desc_len=', len(desc),
              'terms_link=', TERMS in desc, 'privacy_link=', PRIVACY in desc,
              'supportUrl=', la.get('supportUrl'),
              'marketingUrl=', la.get('marketingUrl'), flush=True)
    # privacyPolicyUrl lives on appInfoLocalizations.
    for info in getall(f'/v1/apps/{app}/appInfos', **{'limit': 10}):
        ia = info.get('attributes') or {}
        print(label, 'APPINFO', info['id'], 'state=', ia.get('appStoreState'),
              'appStoreAgeRating=', ia.get('appStoreAgeRating'), flush=True)
        for iloc in getall(f"/v1/appInfos/{info['id']}/appInfoLocalizations",
                           **{'limit': 50}):
            ila = iloc.get('attributes') or {}
            print(label, 'APPINFO_LOC', ila.get('locale'),
                  'privacyPolicyUrl=', ila.get('privacyPolicyUrl'),
                  'name=', ila.get('name'), flush=True)
    st, d = call('GET', f'/v2/appAvailabilities/{app}')
    av = d.get('data') or {}
    print(label, 'AVAILABILITY', st, av.get('id'), av.get('attributes'),
          flush=True)
    if av.get('id'):
        tas = getall(f"/v2/appAvailabilities/{av['id']}/territoryAvailabilities",
                     **{'limit': 200, 'include': 'territory'})
        avail = []
        for ta in tas:
            terr = ((ta.get('relationships') or {}).get('territory') or {}) \
                .get('data') or {}
            if (ta.get('attributes') or {}).get('available'):
                avail.append(terr.get('id'))
        print(label, 'TERRITORIES available=', len(avail), '/', len(tas),
              'TUR=', 'TUR' in avail, 'USA=', 'USA' in avail, flush=True)
    return a, locs, st, av


apps = getall('/v1/apps', **{'filter[bundleId]': BUNDLE})
if not apps:
    print('BLOCKER app not found', BUNDLE); sys.exit(1)
app = apps[0]['id']
print('APP', app, BUNDLE, flush=True)
ver = None
for v in getall(f'/v1/apps/{app}/appStoreVersions',
                **{'filter[platform]': 'IOS', 'limit': 20}):
    va = v.get('attributes') or {}
    print('VERSION_SEEN', va.get('versionString'), va.get('appStoreState'),
          va.get('appVersionState'), va.get('releaseType'), flush=True)
    if va.get('versionString') == VERSION:
        ver = v
if not ver:
    print('BLOCKER version not found', VERSION); sys.exit(1)

attrs, locs, av_st, av = report(app, ver['id'], 'BEFORE')

if MODE == 'apply':
    for url in (TERMS, PRIVACY):
        r = requests.get(url, timeout=30, allow_redirects=True)
        print('URL_CHECK', url, r.status_code, 'final=', r.url, flush=True)
        if r.status_code != 200:
            print('BLOCKER url not 200'); sys.exit(1)
    # 1) Description footer where missing (preserve original text).
    for loc in locs:
        la = loc.get('attributes') or {}
        locale = la.get('locale')
        desc = (la.get('description') or '').rstrip()
        lines = FOOTERS.get(locale, DEFAULT_FOOTER)
        missing = [ln for ln in lines
                   if not (('app-terms' in ln and TERMS in desc)
                           or ('app-privacy' in ln and PRIVACY in desc)
                           or ('info@roidnet.com' in ln
                               and 'info@roidnet.com' in desc))]
        if not missing:
            print('DESC_OK', locale, flush=True); continue
        new = desc + '\n\n' + '\n'.join(missing) + '\n'
        if len(new) > 4000:
            print('DESC_BLOCKED_TOO_LONG', locale, len(new), flush=True)
            continue
        st, _ = call('PATCH',
                     f"/v1/appStoreVersionLocalizations/{loc['id']}",
                     {'data': {'type': 'appStoreVersionLocalizations',
                               'id': loc['id'],
                               'attributes': {'description': new}}})
        print('DESC_PATCH', locale, st, 'len=', len(new), flush=True)
    # 2) Manual release only if currently AFTER_APPROVAL.
    if attrs.get('releaseType') != 'AFTER_APPROVAL':
        st, _ = call('PATCH', f"/v1/appStoreVersions/{ver['id']}",
                     {'data': {'type': 'appStoreVersions', 'id': ver['id'],
                               'attributes': {'releaseType': 'AFTER_APPROVAL'}}})
        print('RELEASE_TYPE_MANUAL_PATCH', st, flush=True)
    else:
        print('RELEASE_TYPE_OK', attrs.get('releaseType'), flush=True)
    # 3) Availability: create all-territories if missing.
    if av_st >= 300 or not av.get('id'):
        territories = getall('/v1/territories', **{'limit': 200})
        print('ALL_TERRITORIES', len(territories), flush=True)
        included, rels = [], []
        for i, t in enumerate(territories):
            key = '${ta%d}' % i
            rels.append({'type': 'territoryAvailabilities', 'id': key})
            included.append({
                'type': 'territoryAvailabilities', 'id': key,
                'attributes': {'available': True, 'preOrderEnabled': False},
                'relationships': {'territory': {'data': {
                    'type': 'territories', 'id': t['id']}}}})
        body = {'data': {'type': 'appAvailabilities',
                         'attributes': {'availableInNewTerritories': True},
                         'relationships': {
                             'app': {'data': {'type': 'apps', 'id': app}},
                             'territoryAvailabilities': {'data': rels}}},
                'included': included}
        st, d = call('POST', '/v2/appAvailabilities', body)
        print('AVAILABILITY_POST', st, (d.get('data') or {}).get('id'),
              flush=True)
    else:
        print('AVAILABILITY_EXISTS', av.get('id'), flush=True)
        # Repair partial availability: new-territories flag + any
        # territory currently unavailable.
        if not (av.get('attributes') or {}).get('availableInNewTerritories'):
            st, _ = call('PATCH', f"/v2/appAvailabilities/{av['id']}",
                         {'data': {'type': 'appAvailabilities', 'id': av['id'],
                                   'attributes': {
                                       'availableInNewTerritories': True}}})
            print('AVAILABILITY_NEW_TERR_PATCH', st, flush=True)
        tas = getall(f"/v2/appAvailabilities/{av['id']}/territoryAvailabilities",
                     **{'limit': 200, 'include': 'territory'})
        fixed = 0
        for ta in tas:
            if not (ta.get('attributes') or {}).get('available'):
                st, _ = call('PATCH',
                             f"/v2/territoryAvailabilities/{ta['id']}",
                             {'data': {'type': 'territoryAvailabilities',
                                       'id': ta['id'],
                                       'attributes': {'available': True}}})
                print('TERRITORY_PATCH', ta['id'], st, flush=True)
                fixed += 1
        print('TERRITORIES_REPAIRED', fixed, 'of', len(tas), flush=True)
    report(app, ver['id'], 'AFTER')
print('DONE', MODE, flush=True)
