"""Bake Hero1's front breastplate, preserving the rest of an existing trial."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import numpy as np

if __package__:
    from .hero1_runtime import OUTPUT, decode, encode, read_array, write_array
    from .hero1_armor_lod import components
    from .vespers_lod import mesh_data, reduce_shell, transfer, write_surface, unit
    from .bake_vespers import depth_samples
else:
    from hero1_runtime import OUTPUT, decode, encode, read_array, write_array
    from hero1_armor_lod import components
    from vespers_lod import mesh_data, reduce_shell, transfer, write_surface, unit
    from bake_vespers import depth_samples

SHELL = 'Breast.Shell'
WEAR = '09 | Cuirass | Rubs and nicks'
BATCH = 'Back.Branch'
TRIM = ('Breast.Ray', 'Breast.Sweep', 'Breast.Branch')
SIZE = (3072, 2048)
ROUGH = {'Steel': .428, 'Rolled gold': .319, 'Underplate': .54, 'Bevel': .247,
         'Inlay': .292, 'Line cut': .49}


def project(points):
    x, y, z = np.moveaxis(points, -1, 0)
    yaw = np.arctan2(x, z)
    # Cylindrical at the rolled hem, gradually unfold the upper shoulder deck.
    height = y + np.maximum(y-.865, 0)*(.11-np.hypot(x, z))*7
    return np.stack([.5+yaw/3.5, (1.015-height)/.30], axis=-1)


def finish(m):
    p = m['pbrMetallicRoughness']
    label = m['name']
    r = p.get('roughnessFactor', 1.)
    if r == 1 and label.startswith('H1 · '):
        r = ROUGH.get(label.split(' | ')[-1].split('.')[0], r)
    return [*p.get('baseColorFactor', [1,1,1])[:3], p.get('metallicFactor', 1.), r]


def front_wear(tris):
    # Only entire strokes on the front shell. Keep the collar, back and
    # strokes that run over a plate boundary in the original mesh.
    xyz, ids = np.unique(tris.reshape(-1, 3), axis=0, return_inverse=True)
    ids = ids.reshape(-1, 3)
    group = components(ids, len(xyz))
    outside = (xyz[:, 2] < .004) | (xyz[:, 1] > .915)
    return ~np.isin(group[ids[:, 0]], group[outside])


def keys(xyz):
    values = np.ascontiguousarray(xyz.reshape(-1, 3)).copy()
    values[values == 0] = 0
    return values.view('V12').ravel()


def sources(doc, raw):
    layers = []
    for node in doc['nodes']:
        name = node['name']
        if name not in (SHELL, WEAR) and not name.startswith(TRIM):
            continue
        if set(node) - {'name', 'mesh'}:
            raise ValueError('Expected assembly-space breastplate')
        data = mesh_data(doc, raw, doc['meshes'][node['mesh']])
        if name == SHELL:
            shell = data
        elif name == WEAR:
            mask = front_wear(data[0])
            wear = tuple(a[mask] for a in data)
        else:
            layers.append(data)
    if len(layers) != 24:
        raise ValueError('Unexpected chest decoration layout')
    trim = tuple(np.concatenate(group) for group in zip(*layers))
    return shell, trim, wear


def atlas(doc, layers, scratch):
    triangles, normals, materials = [np.concatenate(group) for group in zip(*layers)]
    palette = np.array([finish(doc['materials'][i]) for i in np.unique(materials)], dtype='f')
    materials = np.searchsorted(np.unique(materials), materials)
    w, h = SIZE
    uv = project(triangles)
    if not (np.isfinite(uv).all() and uv.min() > 0 and uv.max() < 1):
        raise ValueError('Chest extends outside projection')
    depth = np.hypot(triangles[..., 0], triangles[..., 2]) + np.maximum(triangles[..., 1]-.865, 0)
    ids, weights = depth_samples(uv*[2*w, 2*h]-.5, depth, w*2, h*2, np.ones(len(depth), bool))
    visible = np.bincount(np.searchsorted(np.cumsum([len(t) for t, _, _ in layers]),
                                           ids[ids >= 0], side='right'), minlength=3)
    if not visible.all():
        raise ValueError('A chest layer did not reach the atlas')
    pixels = np.zeros((h, w, 8), dtype='B')
    # Average in linear space before encoding the base color. RGB + metal,
    # object normal + roughness. Masked metal colors include the gold inlay.
    for start in range(0, h, 32):
        region = slice(start*w*4, (start+32)*w*4)
        idx = ids[region]
        u, v = weights[region].T
        a, b, c = normals[idx].transpose(1, 0, 2)
        n = unit(a*(1-u-v)[:, None] + b*u[:, None] + c*v[:, None])
        mat = palette[materials[idx]]
        tex = np.column_stack([mat[:, :4], n, mat[:, 4]])
        tex[idx < 0] = 0
        count = (idx >= 0).reshape(32, 2, w, 2).sum((1, 3))
        avg = tex.reshape(32, 2, w, 2, 8).sum((1, 3)) / np.maximum(count, 1)[..., None]
        avg[..., :3] = np.sqrt(avg[..., :3])
        avg[..., 4:7] = unit(avg[..., 4:7])*.5+.5
        pixels[start:start+32] = np.clip(np.rint(avg*255), 0, 255)
    valid = (ids.reshape(h, 2, w, 2) >= 0).any((1, 3))
    for _ in range(8):
        for axis, shift in [(0,1),(0,-1),(1,1),(1,-1)]:
            edge = np.roll(valid, shift, axis=axis) & ~valid
            y, x = np.nonzero(edge)
            pixels[y,x] = pixels[y-shift*(axis == 0), x-shift*(axis == 1)]
            valid[edge] = True
    pixels[..., :4].tofile(scratch/'base.bin')
    pixels[..., 4:].tofile(scratch/'field.bin')
    return visible.tolist()


def rebuild(doc, raw, layers, budget):
    shell, trim, wear = layers
    pos, ids, faces = reduce_shell(shell[0], shell[1], budget)
    shading, _ = transfer(pos, ids, faces, shell[1], shell[2])
    out = dict(doc, accessors=[], bufferViews=[])
    binary = bytearray()
    match = {BATCH: np.unique(keys(trim[0])), WEAR: np.unique(keys(wear[0]))}
    counts = {}
    for mesh in doc['meshes']:
        name = mesh['name']
        if name == SHELL:
            counts[name] = sum(doc['accessors'][p['indices']]['count']//3 for p in mesh['primitives'])
            mesh['primitives'] = [write_surface(out, binary, pos[faces], shading, mesh['primitives'][0]['material'])]
            continue
        surfaces = []
        for p in mesh['primitives']:
            indices = read_array(doc, raw, p['indices']).reshape(-1, 3)
            if name in match:
                points = read_array(doc, raw, p['attributes']['POSITION'])
                remove = np.isin(keys(points), match[name])[indices].all(1)
                counts[name] = counts.get(name, 0) + int(remove.sum())
                indices = indices[~remove]
                if not len(indices):
                    continue
                keep, indices = np.unique(indices, return_inverse=True)
            else:
                keep = slice(None)
            for key, acc in list(p['attributes'].items()):
                values = read_array(doc, raw, acc)[keep]
                spec = dict(doc['accessors'][acc])
                spec.pop('byteOffset', None)
                if key == 'POSITION' or 'min' in spec:
                    spec.update(min=values.min(0).tolist(), max=values.max(0).tolist())
                p['attributes'][key] = write_array(out, binary, values, spec, 34962)
            spec = dict(doc['accessors'][p['indices']])
            spec.pop('byteOffset', None)
            data = indices.reshape(-1, 1).astype('<u2' if spec['componentType']==5123 else '<u4')
            p['indices'] = write_array(out, binary, data, spec, 34963)
            surfaces.append(p)
        mesh['primitives'] = surfaces
    if set(counts) != {SHELL, BATCH, WEAR} or not all(counts.values()):
        raise ValueError('Could not separate all chest layers')
    return encode(out, binary), counts, len(faces)


def build(source, folder, scratch, budget=4200):
    original = Path('production/models/hero1/assembly/latest/center.glb').read_bytes()
    ref = json.loads((OUTPUT/'assembly.json').read_text())
    previous = json.loads((source.parent/'report.json').read_text(encoding='utf8'))
    if (hashlib.sha256(original).hexdigest() != ref['source_sha256']
            or previous['assembly']['source'] != ref['sha256']):
        raise ValueError('Mismatched assembly revisions')
    doc, raw = decode(original)
    layers = sources(doc, raw)
    blob, counts, actual = rebuild(*decode((source/'assembly.glb').read_bytes()), layers, budget)
    report = dict(atlas=SIZE, source=ref['source_sha256'], original=sum(len(t) for t, _, _ in layers),
                  current=sum(counts.values()), removed=counts, baked=actual)
    print(report, flush=True)
    report['samples'] = atlas(doc, layers, scratch)
    folder.mkdir(parents=True, exist_ok=False)
    for item in ('plate.res', 'vespers.glb'):
        shutil.copyfile(source/item, folder/item)
    (folder/'assembly.glb').write_bytes(blob)
    (folder/'report.json').write_text(json.dumps(report, indent=2))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ('source', 'out', 'scratch'):
        parser.add_argument(name, type=Path)
    args = parser.parse_args()
    build(args.source, args.out, args.scratch)
