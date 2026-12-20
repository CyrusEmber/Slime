"""Tag only the front cuirass of the unchanged runtime assembly for finish review."""
import hashlib
import json
from pathlib import Path
import sys

import numpy as np
if __package__:
    from .bake_cuirass import BATCH, SHELL, WEAR, keys, sources
    from .hero1_runtime import decode, encode, OUTPUT, read_array, write_array
else:
    from bake_cuirass import BATCH, SHELL, WEAR, keys, sources
    from hero1_runtime import decode, encode, OUTPUT, read_array, write_array


def curvature(triangles):
    """Signed bending at each welded sample, including shared finish boundaries."""
    points, ids = np.unique(triangles.reshape(-1, 3), axis=0, return_inverse=True)
    ids = ids.reshape(-1, 3)
    a, b, c = triangles.transpose(1, 0, 2)
    def unit(v):
        return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1.e-12)
    normal = np.zeros_like(points)
    np.add.at(normal, ids, unit(np.cross(b-a, c-a))[:, None, :])
    normal = unit(normal)
    edge = ids.ravel()
    other = np.roll(ids, -1, axis=1).ravel()
    direction = unit(points[other]-points[edge])
    bend = np.sum((normal[other]-normal[edge])*direction, axis=1)
    weight = np.bincount(edge)
    result = np.bincount(edge, bend) / np.maximum(weight, 1)
    return points, np.clip(result*2.4, -1., 1.)


def tag(doc, raw, layers):
    binary = bytearray(raw)
    groups = dict(zip([SHELL, BATCH, WEAR], layers))
    roles = {}
    for mesh in doc['meshes']:
        name = mesh['name']
        if name not in groups:
            continue
        triangles = groups[name][0]
        pos, field = curvature(triangles)
        index = keys(pos)
        if name == BATCH:
            # Two gold strips share a crest. Their outer vertices meet the
            # engraved channel, including on the curved return at the shoulder.
            margins = np.unique(np.concatenate([
                keys(read_array(doc, raw, p['attributes']['POSITION'])) for p in mesh['primitives']
                if ' | Line cut' in doc['materials'][p['material']]['name']]))
        order = index.argsort()
        roles[name] = {}
        total = 0
        for slot, p in enumerate(mesh['primitives']):
            pts = read_array(doc, raw, p['attributes']['POSITION'])
            ids = read_array(doc, raw, p['indices']).reshape(-1, 3)
            label = doc['materials'][p['material']]['name'].split(' | ')[-1].split('.')[0]
            matches = order[np.minimum(len(order)-1, np.searchsorted(index[order], keys(pts)))]
            mask = index[matches] == keys(pts)
            complete = mask[ids].all(axis=1)
            if not complete.any():
                continue
            total += int(complete.sum())
            marked = np.zeros(len(pts), bool)
            marked[ids[complete]] = True
            if marked[ids[~complete]].any():
                raise ValueError('Unexpected shared vertices outside the chest')
            if 'TEXCOORD_0' in p['attributes']:
                raise ValueError('Expected untextured armor')
            # Positive range identifies the front plate, never the rest of the batch.
            uv = np.zeros((len(pts), 2), dtype='<f4')
            uv[marked, 0] = 1.
            if name == BATCH and label == 'Inlay':
                uv[marked & np.isin(keys(pts), margins), 0] = .6
            uv[marked, 1] = .5 + .5*field[matches[marked]]
            p['attributes']['TEXCOORD_0'] = write_array(doc, binary, uv, dict(type='VEC2', componentType=5126), 34962)
            roles[name][str(slot)] = label
        if total != len(triangles):
            raise ValueError(f'{name}: tagged {total} of {len(triangles)} triangles')
    return encode(doc, binary), roles


def build(folder):
    high = Path('production/models/hero1/assembly/latest/center.glb').read_bytes()
    blob = (OUTPUT/'assembly.glb').read_bytes()
    ref = json.loads((OUTPUT/'assembly.json').read_text())
    if hashlib.sha256(high).hexdigest() != ref['source_sha256'] or hashlib.sha256(blob).hexdigest() != ref['sha256']:
        raise ValueError('Assembly source and runtime disagree')
    result, roles = tag(*decode(blob), sources(*decode(high)))
    folder.mkdir(parents=True, exist_ok=False)
    (folder/'assembly.glb').write_bytes(result)
    (folder/'roles.json').write_text(json.dumps(roles, indent=2))
    print(roles)


if __name__ == '__main__':
    build(Path(sys.argv[1]))
