"""Simplify multi-material relief as a unit, keeping the original GLB shading splits."""
import numpy as np

if __package__:
    from .hero1_meshopt import simplify
    from .hero1_runtime import decode, encode, read_array, write_array
else:
    from hero1_meshopt import simplify
    from hero1_runtime import decode, encode, read_array, write_array


WEAR = {'Cut steel', 'Brushed groove', 'Exposed steel', 'Old brass', 'Rubbed brass',
        'Scored metal', 'Freshly scored lip', 'Scuff'}
TRIM = {'Line cut', 'Rolled gold', 'Inlay', 'Bevel', 'Burnished studs', 'Honed lip',
        'Joint shadow', 'Burnished joint', 'Oxidised inset'}


def components(ids, count):
    parent = np.arange(count)
    while True:
        prior = parent.copy()
        np.minimum.at(parent, ids, parent[ids].min(1)[:, None])
        parent = parent[parent]
        if np.array_equal(prior, parent):
            return parent


def faded_scratches(points, slots, high, low, src, dst, bright):
    """Recover thin scores whose reflective lip or overall area shrank by over 10%."""
    def areas(faces, groups):
        a, b, c = points[faces].transpose(1, 0, 2)
        area = np.linalg.norm(np.cross(b-a, c-a), axis=1)
        lip = np.isin(slots[faces[:, 0]], bright)
        return np.array([np.bincount(groups, weights, minlength=len(points))
                         for weights in (area, area*lip)])

    lost = (areas(low, dst) < .90 * areas(high, src)).any(axis=0)
    restore = []
    for k in np.flatnonzero(lost):
        xyz = points[high[src == k]].reshape(-1, 3)
        centered = xyz - xyz.mean(axis=0)
        axes = np.linalg.svd(centered, full_matrices=False)[2]
        length, width = np.ptp(centered @ axes[:2].T, axis=0)
        # Exclude broad scuffs and near-round impact chips.
        if width <= .0007 and length > 4*width:
            restore.append(k)
    return np.asarray(restore, dtype=int)


def ribbons(points, normals, slots, faces, selected, ratio, tolerance, bright=None):
    # Weld export splits within each finish. Equal positions in different slots
    # remain meshoptimizer seams, which have to collapse together.
    active = np.isin(slots, selected)
    mask = active[faces[:, 0]]
    high = faces[mask]
    if not len(high):
        return high
    _, spatial = np.unique(points, axis=0, return_inverse=True)
    spatial = spatial.ravel()
    _, first, remap = np.unique(np.column_stack([spatial, slots]), axis=0,
                                return_index=True, return_inverse=True)
    remap = remap.ravel()
    ids = remap[high]
    xyz = points[first]
    smooth = np.zeros_like(xyz)
    np.add.at(smooth, remap, normals)
    smooth /= np.maximum(np.linalg.norm(smooth, axis=1, keepdims=True), 1e-9)
    # Keep every point where a trim strip meets an unmodified plate.
    fixed = np.isin(spatial[first], spatial[~active])
    scale = np.ptp(xyz, axis=0).max()
    out, _ = simplify(ids, xyz, smooth, ratio, min(1., tolerance / scale),
                      locked=fixed, lock_border=False)
    low = out.reshape(-1, 3)
    # Reject a whole ornament if any finish vanished or a fold collapsed.
    parent = components(spatial[high], spatial.max()+1)
    group = parent[spatial]
    src = group[high[:, 0]]
    dst = group[first[low[:, 0]]]
    if (not (group[first[low]] == dst[:, None]).all()
            or not (slots[first[low]] == slots[first[low[:, :1]]]).all()):
        raise ValueError('Unrelated armor surfaces joined')
    stride = slots.max()+1
    before = src*stride + slots[high[:, 0]]
    after = dst*stride + slots[first[low[:, 0]]]
    bad = src[~np.isin(before, after)]
    a, b, c = xyz[low].transpose(1, 0, 2)
    cross = np.cross(b-a, c-a)
    invalid = (cross * smooth[low].sum(1)).sum(1) <= 0
    bad = np.union1d(bad, dst[invalid])
    if bright is not None:
        bad = np.union1d(bad, faded_scratches(points, slots, high, first[low], src, dst, bright))
    # Return original corner indices rather than exporting averaged normals.
    # Choose the split normal that best matches the new triangle.
    order = np.argsort(remap, kind='stable')
    degree = np.bincount(remap)
    start = degree.cumsum()-degree
    counts = degree[low.ravel()]
    corner = np.repeat(np.arange(low.size), counts)
    candidates = order[start[low.ravel()[corner]] + np.arange(len(corner)) - (counts.cumsum()-counts)[corner]]
    score = (normals[candidates]*cross[corner//3]).sum(1)
    peak = np.full(low.size, -np.inf)
    np.maximum.at(peak, corner, score)
    match = score == peak[corner]
    retained = np.empty(low.size, dtype=int)
    retained[corner[match]] = candidates[match]
    return np.vstack([retained.reshape(-1, 3)[~np.isin(dst, bad)], high[np.isin(src, bad)]])


def compact_armor(blob, level):
    doc, raw = decode(blob)
    out = dict(doc, bufferViews=[], accessors=[])
    binary = bytearray()
    for mesh in doc['meshes']:
        primitives = mesh['primitives']
        finishes = [doc['materials'][p['material']]['name'].split(' | ')[-1].split('.')[0] for p in primitives]
        positions = [read_array(doc, raw, p['attributes']['POSITION']) for p in primitives]
        indices = [read_array(doc, raw, p['indices']).reshape(-1, 3).astype(int) for p in primitives]
        sizes = np.array(list(map(len, positions)))
        offsets = sizes.cumsum()-sizes
        changed = set()
        if mesh['name'] != 'Pauldron.R' and set(finishes) & (WEAR | TRIM):
            slots = np.repeat(np.arange(len(sizes)), sizes)
            points = np.vstack(positions)
            normals = np.vstack([read_array(doc, raw, p['attributes']['NORMAL']) for p in primitives])
            faces = np.vstack([f+offset for f, offset in zip(indices, offsets)])
            for group, ratio, tolerance in [(WEAR, .20, .00012), (TRIM, .30, .00014)]:
                selected = [i for i, name in enumerate(finishes) if name in group]
                if not selected:
                    continue
                weight = 1 if level == 10 else 1.6
                bright = None
                if group is WEAR and mesh['name'].endswith('Rubs and nicks'):
                    bright = [i for i in selected if finishes[i] in ('Exposed steel', 'Rubbed brass')]
                reduced = ribbons(points, normals, slots, faces, selected, ratio*weight, tolerance/weight, bright)
                for i in selected:
                    local = reduced[slots[reduced[:, 0]] == i] - offsets[i]
                    if not 0 < len(local) <= len(indices[i]):
                        raise ValueError(f'Invalid reduction on {mesh["name"]} slot {i}')
                    if len(local) < len(indices[i]):
                        indices[i] = local
                        changed.add(i)
        for i, (p, ids) in enumerate(zip(primitives, indices)):
            keep, inverse = np.unique(ids, return_inverse=True) if i in changed else (np.arange(sizes[i]), ids)
            for key, source in list(p['attributes'].items()):
                values = read_array(doc, raw, source)[keep]
                spec = dict(doc['accessors'][source])
                spec.pop('byteOffset', None)
                if key == 'POSITION' or 'min' in spec:
                    spec.update(min=values.min(0).tolist(), max=values.max(0).tolist())
                p['attributes'][key] = write_array(out, binary, values, spec, 34962)
            dtype, component = ('<u2', 5123) if len(keep) <= 65535 else ('<u4', 5125)
            p['indices'] = write_array(out, binary, inverse.reshape(-1, 1).astype(dtype),
                                       dict(componentType=component, type='SCALAR'), 34963)
    return encode(out, binary)
