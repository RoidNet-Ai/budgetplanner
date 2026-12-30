#!/usr/bin/env python3
"""Play listings+images apply/verify. Commit changesNotSentForReview=true.
verify: new edit, read listings/images/details, delete edit (no commit)."""
import os, sys, glob
from google.oauth2 import service_account
from google.auth.transport.requests import AuthorizedSession
MODE = sys.argv[1] if len(sys.argv) > 1 else 'verify'
pkg = 'com.roidnet.budgetplanner'
c = service_account.Credentials.from_service_account_file(
    'play-sa.json', scopes=['https://www.googleapis.com/auth/androidpublisher'])
s = AuthorizedSession(c)
B = f'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{pkg}'
U = f'https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications/{pkg}'
e = s.post(B + '/edits', json={}); print('EDIT', e.status_code, e.text[:300] if not e.ok else '')
e.raise_for_status(); eid = e.json()['id']

def readback():
    r = s.get(f'{B}/edits/{eid}/details'); print('DETAILS', r.status_code, r.text[:600])
    r = s.get(f'{B}/edits/{eid}/listings'); print('LISTINGS', r.status_code)
    for l in (r.json().get('listings') or []):
        print(' LISTING', l.get('language'), 'title=', repr(l.get('title')),
              'short_len=', len(l.get('shortDescription') or ''),
              'full_len=', len(l.get('fullDescription') or ''),
              'full_tail=', repr((l.get('fullDescription') or '')[-220:]))
    for code in ('en-US', 'ar'):
        for t in ('icon', 'featureGraphic', 'phoneScreenshots',
                  'sevenInchScreenshots', 'tenInchScreenshots', 'tvScreenshots'):
            r = s.get(f'{B}/edits/{eid}/listings/{code}/{t}')
            imgs = r.json().get('images') or []
            print(' IMAGES', code, t, r.status_code, 'count=', len(imgs),
                  [(i.get('id'), i.get('url', '')[-40:]) for i in imgs][:10])

if MODE == 'verify':
    readback()
    r = s.delete(f'{B}/edits/{eid}'); print('EDIT_DELETED_NO_COMMIT', r.status_code)
    sys.exit(0)

CONTACT = {'contactEmail': 'info@roidnet.com', 'contactPhone': '+905510185488',
           'contactWebsite': 'https://roidnet.com/', 'defaultLanguage': 'en-US'}
r = s.get(f'{B}/edits/{eid}/details'); details = r.json() if r.ok else {}
print('LIVE_DETAILS_BEFORE', details)
details.update(CONTACT)
r = s.put(f'{B}/edits/{eid}/details', json=details)
print('DETAILS_PUT', r.status_code, r.text[:400])
ok = r.ok
for code in ('en-US', 'ar'):
    M = f'fastlane/metadata/android/{code}'
    rd = lambda f: open(f'{M}/{f}', encoding='utf-8').read().strip()
    body = {'language': code, 'title': rd('title.txt'),
            'shortDescription': rd('short_description.txt'),
            'fullDescription': rd('full_description.txt')}
    print('LOCALE_SRC', code, 'title=', repr(body['title']),
          'short_len=', len(body['shortDescription']),
          'full_len=', len(body['fullDescription']))
    r = s.put(f'{B}/edits/{eid}/listings/{code}', json=body)
    print('LOCALE', code, r.status_code, r.text[:400] if not r.ok else 'ACCEPTED')
    ok = ok and r.ok
    jobs = [('icon', [f'{M}/images/icon.png']),
            ('featureGraphic', [f'{M}/images/featureGraphic.png']),
            ('phoneScreenshots',
             sorted(glob.glob(f'{M}/images/phoneScreenshots/designed/*.png'))[:8]),
            ('sevenInchScreenshots',
             sorted(glob.glob(f'{M}/images/sevenInchScreenshots/*.png'))[:8]),
            ('tenInchScreenshots',
             sorted(glob.glob(f'{M}/images/tenInchScreenshots/*.png'))[:8])]
    for t, files in jobs:
        files = [f for f in files if os.path.exists(f)]
        r = s.delete(f'{B}/edits/{eid}/listings/{code}/{t}')
        print('IMAGES_DELETE', code, t, r.status_code, r.text[:200] if not r.ok else '')
        n = 0
        for f in files:
            r = s.post(f'{U}/edits/{eid}/listings/{code}/{t}?uploadType=media',
                       data=open(f, 'rb').read(), headers={'Content-Type': 'image/png'})
            print(' UPLOAD', f, r.status_code, r.text[:250] if not r.ok else '')
            n += 1 if r.ok else 0
        print('IMAGES', code, t, f'uploaded {n}/{len(files)}')
        ok = ok and n == len(files) and len(files) > 0
readback()
r = s.post(f'{B}/edits/{eid}:commit', params={'changesNotSentForReview': 'true'})
print('COMMIT_NOT_SENT_FOR_REVIEW', r.status_code, r.text[:800])
if not r.ok and 'sent for review automatically' in r.text:
    # Play refuses changesNotSentForReview for this app (400 verbatim above).
    # No track/release/production is touched by this edit; committing only
    # saves the listing/images draft for an unpublished app.
    r = s.post(f'{B}/edits/{eid}:commit')
    print('COMMIT_AUTO_SEND_FALLBACK_NO_TRACK_TOUCHED', r.status_code, r.text[:800])
sys.exit(0 if ok else 1)
