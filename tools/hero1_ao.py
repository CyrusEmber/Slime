"""Bake short range visibility on a finished Hero1 runtime GLB, after any LOD pass."""
import argparse
import ctypes as ct
import hashlib
import os
from pathlib import Path
import tempfile

import numpy as np

if __package__:
    from .hero1_runtime import decode, encode, motion, read_array, stats, write_array
else:
    from hero1_runtime import decode, encode, motion, read_array, stats, write_array


def group(label, moving_caps=False):
    """Avoid imprinting the held pose, necklace, coif or loose cloth onto rigid pieces."""
    stem = label.split(' | ')[0]
    if stem in {'Chain', 'Bail', 'Sun', 'Spear', 'Seat', 'Flame', 'Hood', 'Cape', 'Helm.Coif'}:
        return None
    if moving_caps and (label.startswith(('Pauldron.', 'Filigree | Shoulder', '10 | Pauldrons'))
                        or label.startswith(('L.', 'R.')) and motion('assembly', label) == 'Torso'):
        return 'pauldrons'
    joint = motion('assembly', label)
    if label.startswith(('Helm.', '13 | Helmet')):
        return 'helmet'
    if joint == 'Upper' or label.startswith('11 | '):
        return 'upper_arm'
    if joint == 'Forearm' or label.startswith('12 | '):
        return 'forearm'
    if isinstance(joint, tuple) or joint == 'Hand' or label.startswith(('Glove.', '13 | ', 'Filigree | Hand')):
        return 'gauntlet'
    return 'body'


def coordinates(node, points, normals):
    if 'matrix' in node or 'skin' in node:
        raise ValueError('Expected rigid TRS nodes')
    x, y, z, w = node.get('rotation', (0, 0, 0, 1))
    cross = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]])
    rotation = np.eye(3) + 2 * (w * cross + cross @ cross)
    scale = np.array(node.get('scale', (1, 1, 1)))
    if np.any(scale == 0):
        raise ValueError('Singular armor transform')
    pos = (points * scale) @ rotation.T + node.get('translation', (0, 0, 0))
    normal = (normals / scale) @ rotation.T
    normal /= np.maximum(np.linalg.norm(normal, axis=1, keepdims=True), 1e-9)
    return pos.astype('f'), normal.astype('f')


def tracer(dll, samples, radius, bias):
    cast = ct.CDLL(str(dll.resolve())).visibility
    f32 = np.ctypeslib.ndpointer(np.float32, flags='C_CONTIGUOUS')
    u32 = np.ctypeslib.ndpointer(np.uint32, flags='C_CONTIGUOUS')
    cast.argtypes = [f32, f32, ct.c_int, u32, ct.c_int, ct.c_float, ct.c_float, ct.c_int, f32]
    cast.restype = ct.c_int

    def trace(points, normals, indices):
        if not (len(indices) and len(indices) % 3 == 0 and indices.max() < len(points)
                and points.shape == normals.shape == (len(points), 3)
                and np.isfinite(points).all() and np.isfinite(normals).all()):
            raise ValueError('Invalid triangle stream')
        # Embree can read one SIMD lane beyond the last float3.
        padded = np.pad(points, ((0, 1), (0, 0)))
        values = np.empty(len(points), 'f')
        error = cast(padded, normals, len(points), indices, len(indices)//3, radius, bias, samples, values)
        if error or not np.isfinite(values).all():
            raise RuntimeError(f'Embree bake failed ({error})')
        return values
    return trace


def bake(blob, trace):
    doc, raw = decode(blob)
    before = stats(doc)
    groups = {}
    caps = []
    seen = set()
    for node in doc['nodes']:
        if 'mesh' not in node or node['mesh'] in seen or 'children' in node:
            raise ValueError('Expected a flat single-instance assembly')
        seen.add(node['mesh'])
        key = group(node['name'], doc['asset'].get('extras', {}).get('moving_caps', False))
        if not key:
            continue
        for p in doc['meshes'][node['mesh']]['primitives']:
            attr = p['attributes']
            if 'COLOR_0' in attr or p.get('mode', 4) != 4:
                raise ValueError('Expected unpainted armor triangles')
            xyz, normal = coordinates(node, *(read_array(doc, raw, attr[k]) for k in ('POSITION', 'NORMAL')))
            ids = read_array(doc, raw, p['indices']).ravel().astype(np.uint32)
            if ids.size % 3 or ids.max() >= len(xyz):
                raise ValueError('Invalid armor indices')
            # Scuffs receive contact shadows but must not cast spurious dark flecks.
            casts = 'Rubs and nicks' not in node['name'] and not node['name'].startswith('Hairline scuffs')
            groups.setdefault(key, []).append((attr, xyz, normal, ids if casts else None))
            finish = doc['materials'][p['material']]['name']
            if key == 'body' and finish.startswith('H1 · Shoulder') and (
                    ' | Steel' in finish or ' | Fluted steel' in finish):
                caps.append((xyz, ids))
    if not groups:
        raise ValueError('No armor found')
    binary = bytearray(raw)
    for key, parts in groups.items():
        faces, offset = [], 0
        for _, xyz, _, ids in parts:
            if ids is not None:
                faces.append(ids + offset)
            offset += len(xyz)
        points = np.vstack([part[1] for part in parts])
        normals = np.vstack([part[2] for part in parts])
        # Shoulder shells cover the arm sockets. Keep the reverse influence off
        # the torso, where a change in arm pose would expose a baked silhouette.
        receivers = len(points)
        if key == 'upper_arm' and caps:
            for xyz, ids in caps:
                faces.append(ids + offset)
                offset += len(xyz)
            points = np.vstack([points, *(xyz for xyz, _ in caps)])
            normals = np.pad(normals, ((0, offset - receivers), (0, 0)))
        values = trace(points, normals, np.concatenate(faces))[:receivers]
        print(key, len(parts), receivers, 'visibility p10/50/90', np.percentile(values, [10, 50, 90]), flush=True)
        start = 0
        for attr, xyz, _, _ in parts:
            end = start + len(xyz)
            rgba = np.full((len(xyz), 4), 255, np.uint8)
            rgba[:, 3] = np.rint(255 * np.clip(values[start:end], 0, 1))
            attr['COLOR_0'] = write_array(doc, binary, rgba,
                dict(componentType=5121, type='VEC4', normalized=True), 34962)
            start = end
    doc['asset'].setdefault('extras', {})['hero1_ao'] = hashlib.sha256(blob).hexdigest()
    result = encode(doc, binary)
    if stats(decode(result)[0]) != before:
        raise ValueError('AO changed mesh counts')
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('dll', type=Path)
    parser.add_argument('--samples', type=int, default=160)
    parser.add_argument('--radius', type=float, default=.044)
    parser.add_argument('--bias', type=float, default=.00032)
    args = parser.parse_args()
    if not 0 < args.bias < args.radius <= 1 or not 4 <= args.samples <= 4096:
        parser.error('Invalid bias, radius or sample count')
    if args.source.resolve() == args.output.resolve() or args.output.suffix.lower() != '.glb':
        parser.error('Keep the input GLB unchanged')
    trace = tracer(args.dll, args.samples, args.radius, args.bias)
    # A plane in isolation stays white. A close cover must dim its centre.
    points = np.array([[0, 0, 0], [-1, -1, .002], [1, -1, .002], [0, 1, .002]], 'f')
    points[1:, 2] = (args.bias + args.radius) * .5
    normal = np.tile(np.array([0, 0, 1], 'f'), (4, 1))
    result = trace(points, normal, np.array([1, 2, 3], 'I'))
    if not (result[0] < .98 and np.min(result[1:]) > .999):
        raise RuntimeError(f'Invalid reference visibility {result}')
    blob = bake(args.source.read_bytes(), trace)
    with tempfile.TemporaryDirectory(dir=args.dll.parent) as folder:
        output = Path(folder) / 'armor.glb'
        output.write_bytes(blob)
        os.replace(output, args.output)
    print(args.output, len(blob), 'bytes')


if __name__ == '__main__':
    main()
