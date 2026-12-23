"""Rebatch the selected assembly for a local motion trial. Keep the adopted exports intact."""
import hashlib
import json
from pathlib import Path
import sys

from hero1_runtime import ROOT, decode, encode, optimize, stats


def build(folder):
    home = ROOT / 'production/models/hero1/assembly'
    config = json.loads((home / 'part.json').read_text('utf8'))
    source = (home / 'model.glb').read_bytes()
    digest = hashlib.sha256(source).hexdigest()
    if digest != config['exports']['center']['sha256']:
        raise ValueError('Unexpected assembly source')
    doc, raw = decode(optimize(source, 'assembly', separate_shoulders=True))
    before, after = stats(decode(source)[0]), stats(doc)
    if any(before[k] != after[k] for k in ('vertices', 'triangles')):
        raise ValueError('Geometry counts changed')
    doc['asset'].setdefault('extras', {}).update(moving_caps=True, source_sha256=digest)
    folder.mkdir(exist_ok=True, parents=True)
    with (folder / 'shoulders.glb').open('xb') as stream:
        stream.write(encode(doc, bytearray(raw)))
    print(after)
    print([n['name'] for n in doc['nodes'] if n['name'].startswith(('L.', 'R.', 'Pauldron', 'Filigree | Shoulder'))])


if __name__ == '__main__':
    build(Path(sys.argv[1]))
