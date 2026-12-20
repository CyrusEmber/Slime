"""Build standalone trial GLBs from rigid, untextured models. Never publish in place.

Example from the project root (use a fresh output folder under $scratch for trials):
  python tools/simplify_glb.py production/runtime/hero1/assembly.glb --node "Cape | Ashen Pilgrim" --percent 25 --out "$scratch/cape"

Requires NumPy and the project's Godot meshoptimizer sources with MSVC on Windows.
Repeat --node to apply the same retention targets to several unshared meshes.
Each percentage starts from the original. Error and border constraints can leave
more triangles than requested. Check report.json and inspect moving surfaces for
intersections before adopting any variant. Relative error includes normal error.
"""
import argparse
import hashlib
import json
from pathlib import Path

import numpy as np

if __package__:
    from .hero1_runtime import decode, encode, read_array, write_array
    from .hero1_meshopt import simplify
else:
    from hero1_runtime import decode, encode, read_array, write_array
    from hero1_meshopt import simplify


def boundary(indices):
    """Return undirected open edges in the original vertex numbering."""
    faces = indices.reshape(-1, 3).astype(np.uint64)
    other = np.roll(faces, -1, axis=1)
    keys = (np.minimum(faces, other) << 32) | np.maximum(faces, other)
    edges, counts = np.unique(keys, return_counts=True)
    return edges[counts == 1]


def paired_shell(doc, raw, primitives, ratio, max_error):
    """Reduce a solidified sheet once. The first surface includes the rim."""
    if len(primitives) != 2:
        raise ValueError('Paired shells require two material surfaces')
    layers = []
    for p in primitives:
        ids = read_array(doc, raw, p['indices'])
        pos, normal = (read_array(doc, raw, p['attributes'][key]) for key in ('POSITION', 'NORMAL'))
        if (ids.dtype.kind != 'u' or ids.shape[1] != 1 or len(ids) % 3 or not ids.size
                or ids.max() >= len(pos) or pos.shape != (len(pos), 3) or normal.shape != pos.shape):
            raise ValueError('Invalid shell triangles or vertex streams')
        layers.append((ids.reshape(-1, 3), pos, normal))
    (outer, front, nf), (inner, back, nb) = layers
    count = len(back)
    sheet, rim = outer[:len(inner)], outer[len(inner):]
    edges = boundary(inner)
    border = np.unique(np.concatenate([edges >> 32, edges & 0xffffffff]))
    if (len(rim) != 2 * len(edges) or len(front) != count + len(border)
            or not len(rim) or sheet.max() >= count or not np.array_equal(boundary(sheet), edges)
            or not np.array_equal(np.unique(rim[rim < count]), border)
            or not np.array_equal(np.unique(front[count:], axis=0), np.unique(back[border], axis=0))):
        raise ValueError('Expected matching sheet boundaries and a separate solidify rim')
    # Blender may choose different quad diagonals, but matching vertex IDs must
    # span the local thickness and point outwards on opposite sides.
    delta = front[:count] - back
    thickness = np.linalg.norm(delta, axis=1)
    if (not np.all((nf[:count] * delta).sum(1) > 0) or not np.all((nb * delta).sum(1) < 0)
            or thickness.max() > 0.01 * np.linalg.norm(np.ptp(back, axis=0))):
        raise ValueError('Shell vertices do not match across a thin layer')
    budget = (round((len(outer) + len(inner)) * ratio) - len(rim)) // 2
    if budget < 1:
        raise ValueError('Triangle budget cannot cover the locked rim')
    mid = (front[:count] + back) * 0.5
    reduced, error = simplify(sheet, mid, delta / thickness[:, None], budget / len(sheet), max_error)
    faces = reduced.reshape(-1, 3)
    return [(np.concatenate([faces, rim]).ravel(), error), (faces[:, ::-1].ravel(), error)]


def reduce_glb(blob, names, ratio, max_error=0.01, *, paired=False, surface=None, protect=None, refine=None):
    doc, raw = decode(blob)
    if (doc.keys() & {'skins', 'animations', 'images'} or any(
            not e.startswith('KHR_materials_') for e in doc.get('extensionsUsed', []))):
        raise ValueError('Expected rigid, untextured GLB without geometry extensions')
    selected = {}
    for name in names:
        matches = [n['mesh'] for n in doc['nodes'] if n.get('name') == name and 'mesh' in n]
        if len(matches) != 1 or sum(n.get('mesh') == matches[0] for n in doc['nodes']) != 1:
            raise ValueError(f'Expected one unshared mesh for {name!r}')
        selected[matches[0]] = name
    if not selected:
        raise ValueError('Select at least one mesh node')
    if surface is not None and (paired or any(
            not 0 <= surface < len(doc['meshes'][i]['primitives']) for i in selected)):
        raise ValueError('Select a valid surface on each mesh, without paired-shell mode')
    out = dict(doc, accessors=[], bufferViews=[])
    binary = bytearray()
    report = []
    for index, mesh in enumerate(doc['meshes']):
        shared = paired_shell(doc, raw, mesh['primitives'], ratio, max_error) if paired and index in selected else None
        for slot, p in enumerate(mesh['primitives']):
            if (p.get('mode', 4) != 4 or 'indices' not in p or 'targets' in p or 'extensions' in p):
                raise ValueError('Only indexed triangles without morphs or extensions are supported')
            attrs = p['attributes']
            ids = read_array(doc, raw, p['indices'])
            keep = None
            if index in selected and (surface is None or slot == surface):
                if set(attrs) != {'POSITION', 'NORMAL'} or any(
                        doc['accessors'][a]['componentType'] != 5126 for a in attrs.values()):
                    raise ValueError('Selected meshes require only float POSITION and NORMAL')
                if ids.dtype.kind != 'u' or ids.shape[1] != 1:
                    raise ValueError('Invalid triangle indices')
                pos = read_array(doc, raw, attrs['POSITION'])
                normals = read_array(doc, raw, attrs['NORMAL'])
                edges = boundary(ids)
                if shared:
                    result, error = shared[slot]
                else:
                    # Coincident hard edges may look internal to the simplifier.
                    # Lock their actual index endpoints, including material splits.
                    locked = np.concatenate([edges >> 32, edges & 0xffffffff])
                    target = ratio
                    if protect is not None:
                        mask = protect(selected[index], slot, pos)
                        if mask is not None:
                            if mask.shape != (len(pos),) or mask.dtype != np.bool_:
                                raise ValueError('Expected a boolean protection mask per vertex')
                            locked = np.union1d(locked, np.flatnonzero(mask).astype(np.uint64))
                            fixed = mask[ids.reshape(-1, 3)].all(axis=1).mean()
                            target = fixed + (1 - fixed) * ratio
                    result, error = simplify(ids, pos, normals, target, max_error, locked=locked)
                    if refine is not None and result.size < ids.size:
                        material = doc['materials'][p['material']]['name']
                        result, error = refine(material, ids, pos, normals, locked, result, error)
                if not np.array_equal(edges, boundary(result)):
                    raise ValueError(f'Open edges changed on {selected[index]} surface {slot}')
                keep, inverse = np.unique(result, return_inverse=True)
                report.append(dict(node=selected[index], surface=slot, triangles=len(ids)//3,
                                   remaining=len(result)//3, vertices=len(pos), retained=len(keep),
                                   locked_edges=len(edges), relative_error=error))
                ids = inverse.astype('<u2' if len(keep) <= 65535 else '<u4')
            for key, a in list(attrs.items()):
                values = read_array(doc, raw, a)
                spec = dict(doc['accessors'][a])
                spec.pop('byteOffset', None)
                if keep is not None:
                    values = values[keep]
                    if key == 'POSITION' or 'min' in spec or 'max' in spec:
                        spec.update(min=values.min(axis=0).tolist(), max=values.max(axis=0).tolist())
                attrs[key] = write_array(out, binary, values, spec, 34962)
            component = {1: 5121, 2: 5123, 4: 5125}[ids.itemsize]
            p['indices'] = write_array(out, binary, ids, dict(componentType=component, type='SCALAR'), 34963)
    return encode(out, binary), report


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('source', type=Path)
    parser.add_argument('--node', action='append', required=True, help='Exact node name, repeatable')
    parser.add_argument('--surface', type=int, help='Reduce only this zero-based material slot per node')
    parser.add_argument('--percent', type=int, nargs='+', default=[50, 25, 10, 5])
    parser.add_argument('--paired-shell', action='store_true',
                        help='Share topology across matching solidified sheets, preserving the rim')
    parser.add_argument('--max-error', type=float, default=0.01, help='Relative meshoptimizer error cap')
    parser.add_argument('--out', type=Path, required=True, help='New directory for trial files')
    args = parser.parse_args()
    if len(set(args.percent)) != len(args.percent) or any(not 1 <= n <= 100 for n in args.percent):
        parser.error('Use distinct whole percentages from 1 to 100')
    blob = args.source.read_bytes()
    report = dict(source=str(args.source), sha256=hashlib.sha256(blob).hexdigest(),
                  max_error=args.max_error, paired_shell=args.paired_shell, trials={})
    for percent in args.percent:
        data, rows = reduce_glb(blob, args.node, percent / 100, args.max_error,
                                paired=args.paired_shell, surface=args.surface)
        if not report['trials']:
            args.out.mkdir(parents=True, exist_ok=False)
        name = f'{args.source.stem}-{percent}.glb'
        (args.out / name).write_bytes(data)
        report['trials'][name] = rows
        before = sum(r['triangles'] for r in rows)
        after = sum(r['remaining'] for r in rows)
        print(f'{name}: {before} -> {after} triangles ({after/before:.2%} retained)')
    (args.out / 'report.json').write_text(json.dumps(report, indent=2), encoding='utf-8')


if __name__ == '__main__':
    main()
