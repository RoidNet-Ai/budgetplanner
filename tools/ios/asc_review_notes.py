#!/usr/bin/env python3
"""Read/apply App Review notes for the current iOS version via ASC API.

Notes text lives in store/review_notes.md (below the --- separator).
mode=read prints version state + current review details; mode=apply PATCHes
notes (and contact phone only if empty) then re-reads. Never submits,
never removes from review. Auth from env: ASC_KEY_P8/ASC_KEY_ID/ASC_ISSUER_ID.
"""
import argparse, json, os, sys, time
import jwt, requests

API = 'https://api.appstoreconnect.apple.com'
APP_ID = '6847135510'
PHONE = '+905510185488'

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
                         data=None if body is None else json.dumps(body))
    print(method, path, '->', r.status_code)
    if r.status_code >= 300:
        print('ERROR_BODY', r.text[:4000])
        return r.status_code, {}
    return r.status_code, (r.json() if r.content else {})

def notes_text():
    raw = open('store/review_notes.md', encoding='utf-8').read()
    return raw.split('\n---\n', 1)[1].strip()

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--mode', choices=['read', 'apply'], default='read')
    ap.add_argument('--version', default='1.0.3')
    args = ap.parse_args()

    _, body = call('GET', '/v1/apps/%s/appStoreVersions' % APP_ID,
                   **{'filter[platform]': 'IOS', 'limit': 50,
                      'include': 'build'})
    version = None
    for v in body.get('data', []):
        a = v['attributes']
        print('VERSION', a.get('versionString'), 'state=', a.get('appStoreState'),
              'releaseType=', a.get('releaseType'), 'id=', v['id'])
        if a.get('versionString') == args.version:
            version = v
    for inc in body.get('included', []):
        if inc['type'] == 'builds':
            print('BUILD', inc['attributes'].get('version'),
                  inc['attributes'].get('processingState'))
    if version is None:
        print('NO_VERSION', args.version); return 1
    vid = version['id']

    status, body = call('GET', '/v1/appStoreVersions/%s/appStoreReviewDetail' % vid)
    detail = body.get('data') if status < 300 else None
    if detail:
        a = detail['attributes']
        print('REVIEW_DETAIL id=', detail['id'])
        for k in sorted(a):
            v = a[k]
            print('FIELD', k, '=', (str(v)[:300] if v else v))
        print('NOTES_LEN', len(a.get('notes') or ''))
    else:
        print('REVIEW_DETAIL none/status', status)

    if args.mode == 'read':
        return 0

    text = notes_text()
    print('TARGET_NOTES_LEN', len(text))
    attrs = {'notes': text}
    if detail:
        a = detail['attributes']
        if not a.get('contactPhone'):
            attrs['contactPhone'] = PHONE
        if not a.get('contactEmail'):
            attrs['contactEmail'] = 'info@roidnet.com'
        if not a.get('contactFirstName'):
            attrs['contactFirstName'] = 'RoidNet'
        if not a.get('contactLastName'):
            attrs['contactLastName'] = 'Support'
        attrs['demoAccountRequired'] = False
        if (a.get('notes') or '').strip() == text:
            print('UNCHANGED notes already match'); return 0
        status, _ = call('PATCH', '/v1/appStoreReviewDetails/%s' % detail['id'],
                         {'data': {'type': 'appStoreReviewDetails',
                                   'id': detail['id'], 'attributes': attrs}})
    else:
        attrs.setdefault('contactPhone', PHONE)
        status, _ = call('POST', '/v1/appStoreReviewDetails',
                         {'data': {'type': 'appStoreReviewDetails',
                                   'attributes': attrs,
                                   'relationships': {'appStoreVersion': {
                                       'data': {'type': 'appStoreVersions',
                                                'id': vid}}}}})
    print('APPLY_STATUS', status)
    # Re-read to verify
    status, body = call('GET', '/v1/appStoreVersions/%s/appStoreReviewDetail' % vid)
    d = body.get('data') if status < 300 else None
    if d:
        a = d['attributes']
        print('AFTER notes_len=', len(a.get('notes') or ''),
              'contactPhone=', a.get('contactPhone'),
              'contactEmail=', a.get('contactEmail'),
              'demoAccountRequired=', a.get('demoAccountRequired'))
        print('AFTER_NOTES_MATCH', (a.get('notes') or '').strip() == text)
    return 0 if status < 300 else 1

if __name__ == '__main__':
    sys.exit(main())
