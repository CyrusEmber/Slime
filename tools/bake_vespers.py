"""Bake Vespers onto a ruled blade or two complete relief-preserving sword tiers."""
import argparse
from copy import deepcopy
from io import BytesIO
from pathlib import Path
import json
import hashlib

import numpy as np

if __package__:
    from .hero1_runtime import OUTPUT, decode, encode, read_array, write_array
else:
    from hero1_runtime import OUTPUT, decode, encode, read_array, write_array

WIDTH, HEIGHT = 384, 4864
BLADE = '01 · Blade | Folded steel, ash and cinders'
CINDERS = '01b · Cinders | 碎炭与余星'
ASH = '01b · Ash | 灰烬剑身'


def uv(points):
    return np.stack((points[..., 0] / .064 + .5, (.012 - points[..., 1]) / .824), axis=-1)


def profile(triangles):
    """Intersect the master with transverse planes and fit both cutting edges independently."""
    start, end = triangles[:, :, 1].min(), triangles[:, :, 1].max()
    if abs(start + .808) > 1e-5 or abs(end - .008) > 1e-5 or np.abs(triangles[:, :, 0]).max() >= .032:
        raise ValueError('Unexpected Vespers scale or pivot')
    rows = np.linspace(start, end, 1633)
    a = triangles.reshape(-1, 3)
    b = np.roll(triangles, 1, axis=1).reshape(-1, 3)
    first = np.searchsorted(rows, a[:, 1])
    last = np.searchsorted(rows, b[:, 1], 'right')
    counts = np.where(b[:, 1] > a[:, 1], last - first, 0)
    i = np.repeat(np.arange(len(a)), counts)
    j = first[i] + np.arange(len(i)) - (counts.cumsum() - counts)[i]
    delta = b[i] - a[i]
    samples = a[i] + delta * ((rows[j] - a[i, 1]) / delta[:, 1])[:, None]
    extent = np.zeros((len(rows), 3))
    np.maximum.at(extent[:, 0], j, -samples[:, 0])
    np.maximum.at(extent[:, 1], j, samples[:, 0])
    np.maximum.at(extent[:, 2], j, np.abs(samples[:, 2]))
    if extent.min() <= 0:
        raise ValueError('Open or missing blade section')
    # Adaptive sections. Keep changes of silhouette and taper down to 0.08 mm.
    # Filter the heights of individual cinders out of the central ridge.
    extent[:, 2] = np.median(np.lib.stride_tricks.sliding_window_view(
        np.pad(extent[:, 2], 8, mode='edge'), 17), axis=1)
    keep = [0, len(rows)-1]
    pending = [tuple(keep)]
    while pending:
        lo, hi = pending.pop()
        error = np.abs(extent[lo:hi+1] - np.linspace(extent[lo], extent[hi], hi-lo+1)).max(axis=1)
        if error.max() > .00008:
            mid = lo + int(error.argmax())
            pending.extend([(lo, mid), (mid, hi)])
            keep.append(mid)
    keep.sort()
    return rows[keep], extent[keep]


def loft(triangles):
    rows, sizes = profile(triangles)
    # The guard seats in a circular cutout. Measure it at the guard's local origin.
    ring = triangles.reshape(-1, 3)
    rim = ring[(abs(ring[:, 1]) < .0081) & (abs(ring[:, 0]) > .018)]
    radius = np.linalg.norm(rim[:, :2], axis=1).min()
    if not .022 < radius < .024:
        raise ValueError('Expected a circular seat for the Vespers guard')
    arc = np.linspace(0, np.arccos(-rows[-1] / radius), 33)
    sample = np.r_[rows[rows < -radius], -radius * np.cos(arc)]
    heights = np.interp(sample, rows, sizes[:, 2])
    hole = np.r_[np.zeros(len(sample)-len(arc)), radius*np.sin(arc)]
    across = np.array([0, .018, .055, .695, .735, .92, .974, 1])
    depth = np.array([1, .996, .975, .656, .59, .224, .135, 0])
    halves, strips = [], []
    for column, sign in enumerate((-1, 1)):
        width = np.interp(sample, rows, sizes[:, column])
        x = hole[:, None] + (width - hole)[:, None] * across
        z = np.interp(x / width[:, None], across, depth)
        z *= (heights / np.interp(hole / width, across, depth))[:, None]
        pos = np.stack([sign*x, np.broadcast_to(sample[:, None], x.shape), z], axis=-1)
        ids = np.arange(x.size).reshape(x.shape) + column*x.size
        halves.append(pos.reshape(-1, 3))
        a, b, c, d = [s.ravel() for s in (ids[:-1, :-1], ids[:-1, 1:], ids[1:, 1:], ids[1:, :-1])]
        strip = np.column_stack([a, b, c, a, c, d]).reshape(-1, 3)
        strips.append(strip[:, ::sign])
    points = np.vstack(halves)
    tex = uv(points)
    tex[:, 0] *= .5
    count = len(points)
    faces = np.vstack(strips)
    # Close the root, tip and inner wall of the aperture. Match coincident
    # edges across the two strips by position, independently of the UV seam.
    _, welded = np.unique(points, axis=0, return_inverse=True)
    edges = np.column_stack([faces.ravel(), np.roll(faces, -1, axis=1).ravel()])
    keys = np.sort(welded.ravel()[edges], axis=1)
    _, first, counts = np.unique(keys, axis=0, return_index=True, return_counts=True)
    caps = []
    for l, r in edges[first[counts == 1]]:
        bl = l + count if points[l, 2] else l
        br = r + count if points[r, 2] else r
        for face in [(l, bl, br), (l, br, r)]:
            if len(set(face)) == 3:
                caps.append(face)
    # Duplicate cap vertices to avoid sampling across the two UV charts.
    both = np.vstack([points, points * [1, 1, -1]])
    cap_points = both[np.asarray(caps).ravel()]
    cap_uv = uv(cap_points) * [.5, 1]
    all_pts = np.vstack([both, cap_points]).astype('<f4')
    all_uv = np.vstack([tex, tex + [.5, 0], cap_uv]).astype('<f4')
    all_faces = np.vstack([faces, faces[:, ::-1] + count, np.arange(len(cap_points)).reshape(-1, 3) + 2*count])
    p, q, r = all_pts[all_faces].transpose(1, 0, 2)
    normals = np.zeros_like(all_pts)
    for column in all_faces.T:
        np.add.at(normals, column, np.cross(q-p, r-p))
    normals /= np.linalg.norm(normals, axis=1, keepdims=True)
    if not np.isfinite(normals).all():
        raise ValueError('Degenerate loft')
    return all_pts, normals, all_uv, all_faces.astype('<u2')


def finish(material):
    pbr = material['pbrMetallicRoughness']
    strength = material.get('extensions', {}).get('KHR_materials_emissive_strength', {}).get('emissiveStrength', 1)
    emission = np.array(material.get('emissiveFactor', [0, 0, 0])) * strength
    label = material['name'].split(' | ')[-1]
    heat = 0
    if label == 'Charcoal':
        heat = .32
    elif label == 'Cutting edge':
        heat = 1.4
    elif label in ('Ash bed', 'Wash', 'buried'):
        heat = 2.1
    elif label in ('Banked', 'Deep', 'Carmine', 'Ember'):
        heat = 7
    elif label in ('Vermilion', 'Amber', 'White coal', 'Spark'):
        heat = 9
    return [*pbr.get('baseColorFactor', [1, 1, 1])[:3], pbr.get('metallicFactor', 1), pbr.get('roughnessFactor', 1), *emission, heat]

def depth_samples(xy, distances, w, h, visible):
    """Depth test projected triangles in bounded work batches."""
    low = np.ceil(xy.min(axis=1)).astype(int)
    span = np.maximum(np.floor(xy.max(axis=1)).astype(int) - low + 1, 0)
    counts = span.prod(axis=1)
    counts[~visible] = 0
    ends = counts.cumsum()
    depth = np.full(w*h, -np.inf, dtype=np.float32)
    winner = np.full(w*h, -1, dtype=np.int32)
    weights = np.zeros((w*h, 2), dtype=np.float32)
    for off in range(0, ends[-1], 300000):
        k = np.arange(off, min(ends[-1], off + 300000))
        t = np.searchsorted(ends, k, side='right')
        cell = k - ends[t] + counts[t]
        x = low[t, 0] + cell % span[t, 0]
        y = low[t, 1] + cell // span[t, 0]
        a, b, c = xy[t].transpose(1, 2, 0)
        dx, dy = x - a[0], y - a[1]
        (bx, by), (cx, cy) = b - a, c - a
        det = bx*cy - by*cx
        ok = np.abs(det) > 1e-9
        det[~ok] = 1
        u, v = (dx*cy - dy*cx) / det, (dy*bx - dx*by) / det
        ok &= (u >= -1e-6) & (v >= -1e-6) & (u+v <= 1.000001)
        t, u, v, pixels = t[ok], u[ok], v[ok], (y*w+x)[ok]
        z = distances[t]
        distance = (z[:, 0]*(1-u-v) + z[:, 1]*u + z[:, 2]*v).astype('f')
        np.maximum.at(depth, pixels, distance)
        hit = distance == depth[pixels]
        pixels = pixels[hit]
        winner[pixels] = t[hit]
        weights[pixels, 0], weights[pixels, 1] = u[hit], v[hit]
    return winner, weights


def raster(triangles, normals, materials, side, facets=False):
    """Orthographic depth test at 2x2 subpixel samples, in bounded work batches."""
    w, h = WIDTH * 2, HEIGHT * 2
    xy = uv(triangles) * np.array([w, h], np.float32) - .5
    z = side * triangles[:, :, 2]
    winner, weights = depth_samples(xy, z, w, h, z.mean(axis=1) >= 0)
    # Extend the nearest valid texel into the gutter to avoid dark mip seams.
    out = np.zeros((HEIGHT, WIDTH, 12), dtype=np.uint8)
    for start in range(0, HEIGHT, 64):
        block = slice(start*2*w, (start+64)*2*w)
        idx = winner[block]
        u, v = weights[block].T
        n = normals[idx]
        n = n[:, 0]*(1-u-v)[:, None] + n[:, 1]*u[:, None] + n[:, 2]*v[:, None]
        n[n[:, 2]*side < 0] *= -1
        mat = materials[idx]
        values = np.column_stack([mat[:, :4], n, mat[:, 4:]])
        valid = (idx >= 0).reshape(64, 2, WIDTH, 2)
        values[idx < 0] = 0
        weight = valid.sum(axis=(1, 3))
        tex = values.reshape(64, 2, WIDTH, 2, 12).sum(axis=(1, 3)) / np.maximum(weight, 1)[:, :, None]
        if facets:
            # Keep the polished wall sample when a pixel straddles dark carbon
            # and steel. Average emission separately to preserve ember coverage.
            samples = values.reshape(64, 2, WIDTH, 2, 12).transpose(0, 2, 1, 3, 4).reshape(-1, 4, 12)
            slope = 1 - np.abs(samples[:, :, 6])
            score = samples[:, :, 3] * (1 - samples[:, :, 7]) * (1 + 4*slope)
            best = samples[np.arange(len(samples)), score.argmax(1)]
            flat = tex.reshape(-1, 12)
            edge = (score.max(1) > .42) & (np.abs(best[:, 6]) < .975)
            flat[edge, :8] = flat[edge, :8] * .45 + best[edge, :8] * .55
            # Bare metal exposed on fracture walls, excluding the knife bevel.
            rim = (np.abs(flat[:, 6]) < .88) & (flat[:, 3] > .56) & (flat[:, 3] < .86)
            flat[rim, 3] = np.maximum(flat[rim, 3], .72)
            flat[rim, 7] = np.minimum(flat[rim, 7], .39)
            flat[rim, :3] = np.maximum(flat[rim, :3], [.08, .071, .065])
        tex[:, :, :3] = np.sqrt(tex[:, :, :3])
        tex[:, :, 4:7] = tex[:, :, 4:7] * .5 + .5
        tex[:, :, 8:11] = np.sqrt(tex[:, :, 8:11] / 4)
        tex[:, :, 11] /= 9
        tex = np.rint(np.clip(tex, 0, 1)*255).astype('B')
        for line, mask in zip(tex, weight):
            hits = np.flatnonzero(mask)
            if hits.size:
                line[:hits[0]] = line[hits[0]]
                line[hits[-1]+1:] = line[hits[-1]]
                holes = np.flatnonzero(mask[hits[0]:hits[-1]] == 0) + hits[0]
                line[holes] = line[hits[np.searchsorted(hits, holes)]]
        out[start:start+64] = tex
    rows = np.flatnonzero((winner.reshape(h, w) >= 0).any(axis=1)) // 2
    out[:rows[0]] = out[rows[0]]
    out[rows[-1]+1:] = out[rows[-1]]
    if not out[:, :, 11].any() or len(np.unique(rows)) < HEIGHT * .98:
        raise ValueError('Incomplete blade bake')
    return out


def worn_blade(atlas):
    """Reconstruct the long polishing grain and dark root omitted by the GLB swatches."""
    rng = np.random.default_rng(1801)
    h, w = atlas.shape[:2]
    depth = ((np.arange(h)+.5) * .824 / h - .012)[:, None]
    x = ((np.arange(w) % WIDTH + .5) / WIDTH - .5) * .064
    # Protect both the enamel and the underlying glow map.
    steel = (depth < .188 + .42*x) & (atlas[:, :, 3] >= 200) & (atlas[:, :, 11] == 0)
    ash = (depth > .188 + .42*x) & (atlas[:, :, 11] == 0)
    noise = np.zeros((h, w), dtype=np.float32)
    for rows, cols, weight in [(46, 240, .6), (155, 580, .39), (h, w, .18)]:
        values = rng.standard_normal((rows, cols), dtype=np.float32)
        def interp(field, length):
            t = np.linspace(0, len(field)-1.001, length, dtype=np.float32)[:, None]
            i = t.astype(int).ravel()
            return field[i] + (t-i[:, None]) * (field[i+1]-field[i])
        noise += weight * interp(interp(values.T, w).T, h)
    falloff = .085 + .915*np.clip((depth-.013)/.049, 0, 1)
    factor = np.where(steel, np.clip(.94+.32*noise, .46, 1.56)*falloff,
                      np.where(ash, np.clip(.91+.24*noise, .53, 1.42), 1.))
    atlas[:, :, :3] = np.clip(np.rint(atlas[:, :, :3]*np.sqrt(factor[:, :, None])), 0, 255)
    atlas[:, :, 7] = np.clip(atlas[:, :, 7] + np.where(steel, 19*noise, 0), 0, 255)


def split_sword(blob):
    """Bake both faces into the game GLB. Keep the two cut surfaces independently closed."""
    from PIL import Image
    if __package__:
        from .vespers_lod import mesh_data, rebuild
    else:
        from vespers_lod import mesh_data, rebuild
    doc, raw = decode(blob)
    if ([n['name'] for n in doc['nodes'][:2]] != [BLADE, ASH] or
            any(n['mesh'] != i for i, n in enumerate(doc['nodes'])) or
            doc['nodes'][0]['translation'] != doc['nodes'][1]['translation']):
        raise ValueError('Unexpected split blade hierarchy')
    out = deepcopy(doc)
    out.update(accessors=[], bufferViews=[], textures=[], images=[])
    binary = bytearray()
    rebuild(doc, raw, out, binary, 21000, uv, split=True)
    # The two charts share a guard-local projection. Encode relative heat rather than
    # baking a lit frame. Preserve four-sample coverage of the finest filaments.
    power = {'Charcoal': .12, 'Deep': .48, 'Carmine': .75, 'Vermilion': 1., 'Amber': 1.6,
             'Garnet': .45, 'Ember': 1.}
    if doc['nodes'][-1]['name'] == 'Wheel | fractured collar':
        # Store the V18 Blender activation ramp in opaque alpha. One unit of
        # texture intensity represents 2.1 units of linear red emission.
        power = {k: 1.6 * v / 2.1 for k, v in {
            'Charcoal': .032, 'Deep': .14, 'Carmine': .52, 'Vermilion': 1.18,
            'Amber': 2.1, 'Garnet': .32, 'Ember': 1.04}.items()}
        out['asset'].setdefault('extras', {})['vespers_emission_scale'] = 2.1
    finishes = []
    for material in doc['materials']:
        values = finish(material)
        values[-1] = power.get(material['name'].split(' | ')[-1], 0.) * 9 / 1.6
        finishes.append(values)
    xyz, normals, ids = (np.concatenate(items) for items in zip(
        *(mesh_data(doc, raw, mesh) for mesh in doc['meshes'][:2])))
    colors = np.array(finishes, dtype='f')[ids]
    atlas = np.concatenate([raster(xyz, normals, colors, side) for side in (1, -1)], axis=1)
    if doc['nodes'][-1]['name'] == 'Wheel | fractured collar':
        worn_blade(atlas)
    # Standard glTF color and metallic-roughness slots. Store heat in unused
    # opaque alpha and signed object-space normal XY in spare R/A channels.
    for channels in ((0, 1, 2, 11), (4, 7, 3, 5)):
        stream = BytesIO()
        Image.fromarray(atlas[:, :, channels]).save(stream, format='PNG')
        data = stream.getvalue()
        binary.extend(b'\0' * (-len(binary) % 4))
        out['textures'].append(dict(source=len(out['images'])))
        out['images'].append(dict(bufferView=len(out['bufferViews']), mimeType='image/png'))
        out['bufferViews'].append(dict(buffer=0, byteOffset=len(binary), byteLength=len(data)))
        binary.extend(data)
    out['materials'].append(dict(name='VP.Baked | Split', doubleSided=True, pbrMetallicRoughness={
        'baseColorTexture': dict(index=0), 'metallicRoughnessTexture': dict(index=1)}))
    for mesh in out['meshes'][:2]:
        mesh['primitives'][0]['material'] = len(out['materials']) - 1
    return encode(out, binary)


def build(folder, scratch, tiers=False):
    blob = (OUTPUT / 'vespers.glb').read_bytes()
    doc, raw = decode(blob)
    if ([n['name'] for n in doc['nodes'][:2]] != [BLADE, CINDERS]
            or doc['nodes'][0]['translation'] != doc['nodes'][1]['translation']
            or doc['scenes'][0]['nodes'] != list(range(len(doc['nodes'])))
            or any(n.get('mesh') != i or 'children' in n for i, n in enumerate(doc['nodes']))):
        raise ValueError('Unexpected sword hierarchy')
    positions, normals, materials = [], [], []
    for mesh in doc['meshes'][:2]:
        for p in mesh['primitives']:
            ids = read_array(doc, raw, p['indices']).reshape(-1, 3)
            positions.append(read_array(doc, raw, p['attributes']['POSITION'])[ids])
            normals.append(read_array(doc, raw, p['attributes']['NORMAL'])[ids])
            materials.append(np.tile(finish(doc['materials'][p['material']]), (len(ids), 1)))
    triangles = np.concatenate(positions)
    normals = np.concatenate(normals)
    materials = np.concatenate(materials).astype('f')
    atlas = np.concatenate([raster(triangles, normals, materials, side, tiers) for side in (1, -1)], axis=1)
    for i, name in enumerate(('base', 'field', 'light')):
        atlas[:, :, 4*i:4*i+4].copy().tofile(scratch / (name+'.bin'))
    out = dict(doc, accessors=[], bufferViews=[], meshes=[doc['meshes'][0], *doc['meshes'][2:]],
               nodes=[doc['nodes'][0], *doc['nodes'][2:]])
    binary = bytearray()
    out['scenes'][0]['nodes'] = list(range(len(out['nodes'])))
    for i, node in enumerate(out['nodes']):
        node['mesh'] = i
    if tiers:
        if __package__:
            from .vespers_lod import BUDGETS, rebuild
        else:
            from vespers_lod import BUDGETS, rebuild
        for budget in BUDGETS:
            variant = deepcopy(out)
            binary = bytearray()
            counts = rebuild(doc, raw, variant, binary, budget, uv)
            target = folder / str(budget)
            target.mkdir(parents=True, exist_ok=False)
            (target / 'vespers.glb').write_bytes(encode(variant, binary))
            report = dict(source=hashlib.sha256(blob).hexdigest(), atlas=[WIDTH*2, HEIGHT],
                          candidate=sum(counts.values()), parts=counts, facets=True)
            (target / 'report.json').write_text(json.dumps(report, indent=2))
            print(budget, report['candidate'])
        return
    xyz, normal, tex, faces = loft(triangles)
    attrs = {}
    for name, data, kind in [('POSITION', xyz, 'VEC3'), ('NORMAL', normal, 'VEC3'), ('TEXCOORD_0', tex, 'VEC2')]:
        attrs[name] = write_array(out, binary, data, dict(componentType=5126, type=kind,
                                  min=data.min(0).tolist(), max=data.max(0).tolist()), 34962)
    indices = write_array(out, binary, faces.ravel(), dict(componentType=5123, type='SCALAR'), 34963)
    out['meshes'][0]['primitives'] = [dict(attributes=attrs, indices=indices,
                                          material=doc['meshes'][0]['primitives'][0]['material'])]
    rest = 0
    for mesh in out['meshes'][1:]:
        for p in mesh['primitives']:
            rest += doc['accessors'][p['indices']]['count'] // 3
            for mapping, key in [(p, 'indices'), *((p['attributes'], k) for k in p['attributes'])]:
                old = mapping[key]
                spec = dict(doc['accessors'][old])
                spec.pop('byteOffset', None)
                mapping[key] = write_array(out, binary, read_array(doc, raw, old), spec,
                                           34963 if key == 'indices' else 34962)
    report = dict(source=hashlib.sha256(blob).hexdigest(), original=rest+len(triangles),
                  candidate=rest+len(faces), blade_before=len(triangles), blade_after=len(faces),
                  original_surfaces=len(positions), atlas=[WIDTH*2, HEIGHT])
    folder.mkdir(parents=True, exist_ok=False)
    (folder / 'vespers.glb').write_bytes(encode(out, binary))
    (folder / 'report.json').write_text(json.dumps(report, indent=2))
    print(report)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('folder', type=Path)
    parser.add_argument('scratch', type=Path)
    parser.add_argument('--tiers', action='store_true')
    args = parser.parse_args()
    build(args.folder, args.scratch, args.tiers)
