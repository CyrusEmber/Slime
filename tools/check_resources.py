"""Inspect Git's index, including ignored files added with -f."""
import json
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
AUDIO = ('.ogg', '.mp3', '.wav', '.flac', '.opus', '.m4a')


def forbidden(path):
    p = path.lower()
    return (p.startswith(('build/', 'production/.local/', 'docs/diorama-reviews/'))
            or p.startswith('screenshots/') and p != 'screenshots/.gdignore'
            or p.endswith(('.pyc', '.blend1', '.pck', '.unitypackage', '.log'))
            or p.startswith('production/models/') and (
                p.endswith(('.glb', '/review.json')) or
                any('/'+d+'/' in p for d in ('history', 'latest', 'evidence', 'projections', 'review')))
            or '/registration/' in p and '/parts/' in p and p.endswith('.png'))


def git(*args):
    return subprocess.check_output(['git', '-c', 'safe.directory='+ROOT.as_posix(), *args], cwd=ROOT)


def check():
    paths = set(git('ls-files', '-z').decode().split('\0')) - {''}
    errors = {p for p in paths if forbidden(p)}
    required = {'assets/music/birth.ogg', 'assets/music/wanderer.json'}
    required.update('data/crest510/'+p for p in ('settings.json','foam.png','normals.png','caustics.png','Logomark.png'))
    required.update('production/runtime/hero1/'+p+s for p in ('assembly','vespers') for s in ('.glb','.json'))
    sources = sorted(p for p in paths if p.endswith(('.tres','.tscn','.gd','.gdshader','.json'))
                     and p.startswith(('scripts/', 'assets/', 'scenes/', 'data/')))
    from io import BytesIO
    batch = BytesIO(subprocess.check_output(['git', '-c', 'safe.directory='+ROOT.as_posix(), 'cat-file','--batch'],
                    input=''.join(':'+p+'\n' for p in sources).encode(), cwd=ROOT))
    for p in sources:
        text = batch.read(int(batch.readline().split()[-1])).decode('utf8')
        batch.read(1)
        if p == 'assets/music/wanderer.json':
            required.update('assets/music/'+k+'.ogg' for k in json.loads(text)['tracks'])
        if p.endswith(('.tres', '.tscn', '.gd', '.gdshader', '.json')) and p.startswith(('scripts/', 'assets/', 'scenes/', 'data/')):
            required.update(re.findall(r'res://((?:assets|production/runtime)/[^"\s%]+?\.(?:ogg|wav|mp3|glb|png|tres|res|json))["\s]',text))
    errors.update(required - paths)
    errors.update(p for p in paths if p.endswith(AUDIO) and p not in required)
    for name in git('diff','--cached','--diff-filter=A','--name-only','-z').decode().split('\0'):
        if name and int(git('cat-file','-s',':'+name)) > 20*1024**2:
            print('Large new file (>20 MiB)', name)
    for p in sorted(errors):
        print('Missing resource' if p not in paths else 'Unexpected tracked artifact', p)
    return int(bool(errors))


if __name__ == '__main__':
    sys.exit(check())
