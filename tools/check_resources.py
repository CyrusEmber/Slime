"""Inspect Git's index, including ignored files added with -f."""
from io import BytesIO
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path.cwd() if __name__ == '__main__' and '--hook' in sys.argv else Path(__file__).resolve().parents[1]
AUDIO = ('.ogg', '.mp3', '.wav', '.flac', '.opus', '.m4a')
# Accepted album masters are independent of game playback. Check the staged bytes.
ALBUM_TRACKS = {
    'output/bgm/dawdreamer/fire-13/fire-13.mp3':
        'fe63f3d806df7e8eb7c9a190711d92fbe4d369b44f650a6792234b7e9ce88f49',
    'output/bgm/dawdreamer/fire-16/fire-16.mp3':
        'caf2b8f93decf5dac9d89a2ca60d1dcd4dac513f9401384e29bbdd6393a1d8d1',
    'output/bgm/dawdreamer/fire-18/fire-18.mp3':
        '74b7934494ff49a724ed3b67a98764f5732de43bdc50c5156f1416c60c6ba949',
}
SOURCE = ('.tres', '.tscn', '.gd', '.gdshader', '.gdshaderinc', '.json', '.glsl', '.godot')
RESOURCE = re.compile(r"""["']res://([^"'%\r\n]+?\.(?:ogg|wav|mp3|glb|png|tres|res|json|gd|gdshader|gdshaderinc|glsl|tscn))["']""")


def forbidden(path):
    p = path.lower()
    return (p.startswith(('build/', 'production/.local/', 'docs/diorama-reviews/'))
            or p.startswith('screenshots/') and p != 'screenshots/.gdignore'
            or p.endswith(('.pyc', '.blend1', '.pck', '.unitypackage', '.log'))
            or p.startswith('production/models/') and (
                p.endswith(('.glb', '/review.json')) or
                re.search(r'/assembly/[0-9a-f]{20}/', p) is not None or
                any('/'+d+'/' in p for d in ('history', 'latest', 'evidence', 'projections', 'review')))
            or '/registration/' in p and '/parts/' in p and p.endswith('.png'))


def git(*args):
    return subprocess.check_output(['git', '-c', 'safe.directory='+ROOT.as_posix(), *args], cwd=ROOT)


def blobs(entries):
    """Read exact staged objects, including the temporary index of git commit --only."""
    ids = list(entries)
    data = BytesIO(subprocess.check_output(
        ['git', '-c', 'safe.directory='+ROOT.as_posix(), 'cat-file','--batch'],
        input=b''.join(oid+b'\n' for oid in ids), cwd=ROOT))
    for oid in ids:
        header = data.readline().split()
        if len(header) != 3 or header[:2] != [oid, b'blob']:
            raise ValueError('Missing staged object '+oid.decode())
        yield data.read(int(header[2]))
        data.read(1)


def check():
    index = {}
    for row in git('ls-files', '--stage', '-z').split(b'\0'):
        if row:
            meta, name = row.split(b'\t', 1)
            mode, oid, stage = meta.split()
            if stage != b'0':
                raise ValueError('Unresolved index entry '+name.decode())
            index[name.decode()] = oid
    paths = set(index)
    errors = {p for p in paths if forbidden(p)}
    required = {'assets/music/birth.ogg', 'assets/music/wanderer.json'}
    required.update('data/crest510/'+p for p in ('settings.json','foam.png','normals.png','caustics.png','Logomark.png'))
    required.update('production/runtime/hero1/'+p+s for p in ('assembly','vespers') for s in ('.glb','.json'))
    sources = sorted(p for p in paths if p == 'project.godot' or
                     p.endswith(SOURCE) and p.startswith(('scripts/', 'assets/', 'scenes/', 'data/', 'addons/'))
                     or p.startswith('production/models/') and p.endswith('/part.json'))
    adopted = {}
    for p, raw in zip(sources, blobs(index[p] for p in sources), strict=True):
        text = raw.decode('utf8')
        if p.endswith('/part.json'):
            profile = json.loads(text)
            if profile.get('current'):
                project = p.removesuffix('part.json')+'model.blend'
                required.add(project)
                adopted[project] = profile.get('blend_sha256')
            continue
        if p == 'assets/music/wanderer.json':
            required.update('assets/music/'+k+'.ogg' for k in json.loads(text)['tracks'])
        required.update(path for path in RESOURCE.findall(text)
                        if path.startswith(('assets/', 'scripts/', 'addons/', 'scenes/', 'data/', 'production/runtime/')))
    errors.update(required - paths)
    for p in paths - required:
        if not p.endswith(AUDIO):
            continue
        if p not in ALBUM_TRACKS:
            errors.add(p)
        elif hashlib.sha256(git('cat-file', 'blob', index[p])).hexdigest() != ALBUM_TRACKS[p]:
            print('Album master digest mismatch', p)
            return 1
    changed = set(git('diff','--cached','--diff-filter=AMCR','--name-only','-z').decode().split('\0')) - {''}
    for name in sorted(changed):
        if int(git('cat-file','-s',index[name])) > 20*1024**2:
            print('Large added or modified file (>20 MiB)', name)
    for name, expected in adopted.items():
        if name in paths and (name in changed or name.removesuffix('model.blend')+'part.json' in changed):
            if not expected or hashlib.sha256(git('cat-file','blob',index[name])).hexdigest() != expected:
                print('Adopted project digest mismatch',name)
                return 1
    for p in sorted(errors):
        print('Missing resource' if p not in paths else 'Unexpected tracked artifact', p)
    return int(bool(errors))


if __name__ == '__main__':
    sys.exit(check())
