"""Weld export splits, reduce the actual relief and transfer the original finishes."""
import numpy as np

if __package__:
    from .hero1_runtime import read_array, write_array
    from .hero1_meshopt import simplify
else:
    from hero1_runtime import read_array, write_array
    from hero1_meshopt import simplify


# Blade, guard, two flame insets, wrap, grip, pommel and throat bands, in runtime order.
BUDGETS = {
    21000: (3940, 12400, 450, 450, 2656, 164, 90, 392, 168, 100, 96, 96, 100, 190),
    20000: (3940, 12400, 450, 450, 1472, 164, 90, 392, 168, 100, 96, 96, 100, 190),
    10000: (4100, 3210, 350, 350, 930, 140, 70, 200, 130, 80, 72, 72, 80, 150),
}


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


def mesh_data(doc, raw, mesh):
    pos, normals, materials = [], [], []
    for p in mesh['primitives']:
        ids = read_array(doc, raw, p['indices']).reshape(-1, 3)
        pos.append(read_array(doc, raw, p['attributes']['POSITION'])[ids])
        normals.append(read_array(doc, raw, p['attributes']['NORMAL'])[ids])
        materials.extend([p['material']] * len(ids))
    return np.vstack(pos), np.vstack(normals), np.asarray(materials)


def reduce_shell(tris, normals, target, blade=False, detail=None, silhouette=False, fracture=False,
                 *, exact=False):
    pts = tris.reshape(-1, 3)
    _, first, reverse = np.unique(pts if exact else pts.round(6), axis=0, return_index=True, return_inverse=True)
    pos = pts[first]
    ids = reverse.reshape(-1, 3)
    avg = np.zeros_like(pos)
    np.add.at(avg, ids, normals)
    # The blade's object-space normal map supplies the submillimetre relief.
    # Prefer position over normal error to avoid spending its budget on tiny facets.
    stream = unit(avg) * (0.035 if blade else 0.48)
    attributes = None
    if detail is not None:
        # Penalize collapses through narrow recesses and raised trim, including
        # vertices shared by both finishes. Evaluate in local component space.
        attributes = np.zeros((len(pos), 2), dtype=np.float32)
        np.add.at(attributes, ids, detail[:, None])
        attributes *= .045 / np.bincount(ids.ravel())[:, None]
    locks = None
    if silhouette:
        # Retain the extreme points around the blade tip and curved cutting edges.
        theta = np.arange(64) * (2*np.pi/64)
        directions = np.stack([np.cos(theta), np.sin(theta)])
        locks = np.unique(np.argmax((pos[:, :2] / np.ptp(pos[:, :2], axis=0)) @ directions, axis=0))
    if fracture:
        # Keep the matching jagged end walls of the two independent meshes.
        wall = (tris[:, :, 2].min(1) < 0) & (tris[:, :, 2].max(1) > 0)
        wall &= np.abs(tris[:, :, 1].mean(1) + .188 + .42 * tris[:, :, 0].mean(1)) < .002
        if not wall.any():
            raise ValueError('Missing Vespers break')
        locks = np.union1d(locks, ids[wall].ravel())
    dst, _ = simplify(ids, pos, stream, target / len(ids), 1.0, uv=attributes, locked=locks)
    faces = dst.reshape(-1, 3)
    # A collapsed thin fold may leave two coincident, opposite triangles.
    _, group, counts = np.unique(np.sort(faces, axis=1), axis=0, return_inverse=True, return_counts=True)
    faces = faces[counts[group.ravel()] == 1]
    if len(faces) > target + 2:
        raise ValueError(f'Failed to fit {len(faces)} triangles in {target}')
    return pos, ids, faces


def orientation(tris):
    return unit(np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0]))


def transfer(pos, ids, faces, normals, materials):
    # Each retained corner is a source vertex. Choose a neighboring source face
    # by distance to the new centroid and alignment, avoiding the opposite wall.
    low, high = pos[faces], pos[ids]
    n, hn = orientation(low), orientation(high)
    mid, ref = low.mean(1), high.mean(1)
    size = np.linalg.norm(low - mid[:, None], axis=2).mean(axis=1)
    degree = np.bincount(ids.ravel(), minlength=len(pos))
    start = degree.cumsum() - degree
    incidence = np.argsort(ids.ravel(), kind='stable') // 3
    counts = degree[faces.ravel()]
    which = np.repeat(np.arange(len(counts)), counts)
    origin = incidence[start[faces.ravel()[which]] + np.arange(len(which)) - (counts.cumsum()-counts)[which]]
    dest = which // 3
    score = np.linalg.norm(mid[dest] - ref[origin], axis=1) / np.maximum(size[dest], 1e-8)
    score += 2.5 * (1 - (n[dest]*hn[origin]).sum(1))
    best = np.full(len(faces), np.inf)
    np.minimum.at(best, dest, score)
    chosen = np.zeros(len(faces), dtype=int)
    valid = score == best[dest]
    chosen[dest[valid]] = origin[valid]
    # Retain the authored corner normal best aligned with each reduced face.
    src = np.argsort(ids.ravel(), kind='stable')[start[faces.ravel()[which]] +
                                                 np.arange(len(which)) - (counts.cumsum()-counts)[which]]
    candidate = normals.reshape(-1, 3)[src]
    fit = (candidate*n[dest]).sum(1) + 0.12*(materials[origin] == materials[chosen[dest]])
    peak = np.full(len(counts), -np.inf)
    np.maximum.at(peak, which, fit)
    match = fit == peak[which]
    shading = np.empty((len(counts), 3), dtype=np.float32)
    shading[which[match]] = candidate[match]
    return unit(shading.reshape(-1, 3, 3) + .12*n[:, None]), materials[chosen]


def guard_components(tris, *, separate_collar=False):
    # The three coaxial rings are independent closed components. Identify them
    # by their bounds so the pierced wings, rays and studs stay in the source.
    _, inv = np.unique(tris.reshape(-1, 3).round(6), axis=0, return_inverse=True)
    ids = inv.reshape(-1, 3)
    parent = np.arange(ids.max()+1)
    while True:
        prior = parent.copy()
        np.minimum.at(parent, ids, parent[ids].min(axis=1)[:, None])
        parent = parent[parent]
        if np.array_equal(prior, parent):
            break
    labels = parent[ids[:, 0]]
    lo = np.full((len(parent), 3), np.inf)
    hi = -lo
    np.minimum.at(lo, labels, tris.min(1))
    np.maximum.at(hi, labels, tris.max(1))
    rings = np.flatnonzero((lo[:, :2] < -.028).all(1) & (hi[:, :2] > .028).all(1)
                           & (hi[:, :2] < .033).all(1))
    if len(rings) != (0 if separate_collar else 3):
        raise ValueError('Unexpected guard construction')
    return labels, lo, hi, rings


def guard_plate(doc, points):
    # Merge the raised wire and plate into one radial section. Follow the
    # source angular span and height variation, with continuous radial normals.
    names = {m['name'].split(' | ')[-1]: i for i, m in enumerate(doc['materials'])}
    side = int(np.sign(points[0, 2]))
    angles = np.unwrap(np.arctan2(points[:, 1], points[:, 0]))
    divisions = max(2, round(np.ptp(angles) / np.deg2rad(9)))
    angle = np.linspace(angles.min()+.009, angles.max()-.009, divisions+1)
    radial = np.column_stack([np.cos(angle), np.sin(angle), np.zeros_like(angle)])
    radius = np.linalg.norm(points[:, :2], axis=1).max()*1000
    height = abs(points[:, 2]).max()*1000
    profile = [(25.12, 10.3), (25.18, 13.45), (25.7, 13.88), (26.18, 12.99),
               (radius-5.5, height-.16), (radius-1.15, height-.2),
               (radius-.06, height-1.06), (radius, 10.12)]
    finishes = ['tarnished bronze', 'old pale gold', 'worn high points', 'old bronze',
                'old pale gold', 'worn high points', 'tarnished bronze']
    rows = np.array([radial*r + [0, 0, side*z] for r, z in profile])*.001
    xyz, normals, mat = [], [], []
    for i, name in enumerate(finishes):
        dr, dz = np.subtract(profile[i+1], profile[i])
        normal = unit(-dz*radial + [0, 0, side*dr])
        for data, left, right in [(xyz, rows[i], rows[i+1]), (normals, normal, normal)]:
            quads = np.stack([left[:-1], right[:-1], right[1:], left[1:]], axis=1)
            data.append(quads[:, [0,1,2,0,2,3]].reshape(-1,3,3)[:, ::side])
        mat.extend([names[name]] * (2*divisions))
    for end, sign in [(0, -side), (-1, side)]:
        strip = rows[:, end]
        foot = (strip[0] + strip[-1]) * .5
        tris = np.stack([np.broadcast_to(foot, strip[1:].shape), strip[:-1], strip[1:]], 1)[:, ::sign]
        xyz.append(tris)
        normals.append(np.repeat(orientation(tris)[:, None], 3, axis=1))
        mat.extend([names['tarnished bronze']] * len(tris))
    return np.vstack(xyz), np.vstack(normals), np.asarray(mat)


def adaptive_guard(doc, high, normals, mat, target, *, separate_collar=False):
    labels, lo, hi, rings = guard_components(high, separate_collar=separate_collar)
    span = hi - lo
    wings = (span[:, 0] > .1) & (span[:, 1] > .04)
    pommel = lo[:, 1] > .2
    grooves = pommel & (span[:, 1] > .01)
    # Short U-shaped caps span the gap between adjacent long ribs. Their
    # small axial extent belies the visible curvature of the entire arch.
    arches = pommel & (lo[:, 1] > .21) & (lo[:, 1] < .215) & (hi[:, 1] > .218)
    if arches.sum() != 8 or grooves.sum() != 16 or wings.sum() != 2:
        raise ValueError('Unexpected Vespers wing or pommel geometry')
    inlays = ((lo[:, 0] > .035) | (hi[:, 0] < -.035)) & (span[:, 2] < .004) & (span[:, 0] > .005)
    names = [m['name'].split(' | ')[-1] for m in doc['materials']]
    detail = np.array([(k in ('recess', 'smoke in recess', 'VP.Niello'),
                        k in ('old pale gold', 'VP.Distressed gold', 'worn high points'))
                       for k in names], dtype=np.float32)[mat]
    diamonds = pommel & (lo[:, 1] > .22) & (hi[:, 1] < .23)
    panels = (np.minimum(abs(lo[:, 2]), abs(hi[:, 2])) > .009) & (lo[:, 2]*hi[:, 2] > 0)
    panels &= (span[:, 2] > .002) & (np.maximum(abs(lo[:, 1]), abs(hi[:, 1])) < .034)
    caps = (arches | diamonds)[labels]
    pieces = [(high[caps], normals[caps], mat[caps])]
    if not separate_collar:
        pieces.insert(0, lathe(doc, 36, compact=True))
    for k in np.unique(labels[panels[labels]]):
        points = high[labels == k].reshape(-1, 3)
        if np.linalg.norm(points[:, :2], axis=1).max() > .03:
            pieces.append(guard_plate(doc, points))
    rest = ~np.isin(labels, rings) & ~caps & ~panels[labels]
    for zone, allowance in [(wings, 3400), (grooves, 1600), (inlays, 1920)]:
        # Reserve a share for each independent feature, weighted by source
        # complexity and physical extent. Spend any undershoot on the rest.
        parts, size = np.unique(labels[rest & zone[labels]], return_counts=True)
        weights = np.sqrt(size * span[parts].max(1))
        if zone is inlays:
            # Prioritize pierced trim over solid slivers (Euler characteristic
            # V - F/2 for each closed triangular shell).
            vertices = [len(np.unique(high[labels == k].reshape(-1, 3).round(6), axis=0)) for k in parts]
            weights *= np.where(np.asarray(vertices) <= size / 2, 3., 1.)
        for k, share in zip(parts, weights / weights.sum()):
            mask = labels == k
            limit = min(mask.sum(), int(allowance * share) // 2 * 2)
            pos, ids, faces = reduce_shell(high[mask], normals[mask], limit, detail=detail[mask])
            pieces.append((pos[faces], *transfer(pos, ids, faces, normals[mask], mat[mask])))
        rest &= ~zone[labels]
    remaining = target - sum(len(p[0]) for p in pieces)
    pos, ids, faces = reduce_shell(high[rest], normals[rest], remaining)
    pieces.append((pos[faces], *transfer(pos, ids, faces, normals[rest], mat[rest])))
    return tuple(np.concatenate(items) for items in zip(*pieces))


def lathe(doc, sides, compact=False):
    # Radius and axial offset (mm) from the V10 guard section, inner rim first.
    names = {m['name'].split(' | ')[-1]: i for i, m in enumerate(doc['materials'])}
    section = [(21.37, 0), (21.59, 7.92), (22.08, 9.44), (22.76, 9.75),
               (23.63, 10.64), (25.81, 10.64), (27, 10.84), (29.66, 11),
               (31.25, 10.77), (32.31, 9.93), (32.38, 0)]
    finishes = ['recess', 'tarnished bronze', 'VP.Burnished ridges', 'tarnished bronze',
                'VP.Sun heart', 'old pale gold', 'VP.Aged brass', 'VP.Aged brass',
                'worn high points', 'tarnished bronze']
    if compact:
        # Drop the hidden steps under the raised plates, keep the inner bevel.
        section = section[:6] + section[7:]
        finishes = finishes[:5] + finishes[6:]
    angle = np.arange(sides)*2*np.pi/sides
    radial = np.column_stack([np.cos(angle), np.sin(angle), np.zeros(sides)])
    xyz, normals, labels = [], [], []
    for side in [1, -1]:
        for (r,z), (s,w), name in zip(section, section[1:], finishes):
            a = (radial*r + [0,0,z*side])*.001
            b = (radial*s + [0,0,w*side])*.001
            normal = unit(radial*(z-w) + [0,0,side*(s-r)])
            for dest, l, h in [(xyz, a, b), (normals, normal, normal)]:
                quad = np.stack([l, h, np.roll(h,-1,axis=0), np.roll(l,-1,axis=0)], axis=1)
                dest.append(quad[:, [0,1,2,0,2,3]].reshape(-1,3,3)[:, ::side])
            labels.extend([names[name]] * (2*sides))
    return np.vstack(xyz), np.vstack(normals), np.asarray(labels)


def wrap(doc, sides, crossed=False):
    # One continuous helical leather strip, with a rolled lip and recessed seam.
    names = {m['name'].split(' | ')[-1]: i for i,m in enumerate(doc['materials'])}
    turns = 7 if crossed else 6
    phase = np.arange(turns*sides + 1)[:, None] / sides
    angle = phase * 2*np.pi
    radial = np.array([.52, 1.65, 1.35, .58, .52])
    y = -82 + (phase + [0, .09, .82, .95, 1]) * (159/(turns+1))
    r = 11.0 + .95*(y/82)**2 + radial
    p = np.stack([r*np.cos(angle), y, .92*r*np.sin(angle)], axis=-1)*.001
    normal = unit(np.stack([np.cos(angle)+np.zeros_like(y), np.zeros_like(y)+[-.25,-.08,.06,.26,-.25],
                            np.sin(angle)/.92+np.zeros_like(y)], axis=-1))
    def strips(v):
        return np.stack([v[:-1,:-1], v[:-1,1:], v[1:,1:], v[:-1,:-1], v[1:,1:], v[1:,:-1]], 2).reshape(-1,3,3)
    finishes = ['hand polished oxblood', 'claret leather', 'leather crease', 'raw edge']
    base = strips(p), strips(normal), np.tile(np.repeat([names[k] for k in finishes], 2), turns*sides)
    if not crossed:
        return base
    # Counter-wound leather binding. Roll both edges back into the broad strip.
    phase = np.arange(6*sides + 1)[:, None] / sides
    angle = -phase * 2*np.pi
    y = -80 + (phase + [0, .055, .17, .225]) * (157/6.225)
    r = 11 + .95*(y/82)**2 + [1.05, 2.05, 2.1, 1.05]
    p = np.stack([r*np.cos(angle), y, .92*r*np.sin(angle)], axis=-1)*.001
    normal = unit(np.stack([np.cos(angle)+np.zeros_like(y), np.zeros_like(y)+[-.65,-.18,.16,.65],
                            np.sin(angle)/.92+np.zeros_like(y)], axis=-1))
    binding = [names[k] for k in ('leather crease', 'hand polished oxblood', 'raw edge')]
    overlay = strips(p)[:, ::-1], strips(normal)[:, ::-1], np.tile(np.repeat(binding, 2), 6*sides)
    return tuple(np.concatenate(pair) for pair in zip(base, overlay))


def fitted_wrap(doc):
    """Two opposing helices in the V14 grip frame, dimensions in mm."""
    names = {m['name'].split(' | ')[-1]: i for i, m in enumerate(doc['materials'])}
    sides = 16

    def ribbon(turns, winding, offsets, heights, finishes):
        index = np.arange(turns*sides + 1)[:, None]
        phase = index / sides
        angle = winding * (index % sides) * (2*np.pi/sides)
        # Express the broad strip's common lip in absolute turns so its
        # trailing edge meets the next turn even where the pitch varies.
        if winding > 0:
            t = phase + offsets
            y = -87.0 + 19.6*t + 1.05*np.sin(t*2.32 + angle) + .43*np.sin(3*angle - .87*t)
        else:
            width = 1 + .105*np.sin(phase*3.21) + .065*np.cos(phase*7.3)
            y = -81.0 + 21.5*phase + width*offsets + .87*np.sin(phase*4.7 + .4)
        # The crossing lace presses the leather beneath it. Tuck both ends
        # under the fittings, beyond the visible span of -68.4 to +66 mm.
        pressure = np.cos(2*np.pi*(y+78)/21.5 + angle)
        ripple = .13*np.sin(angle*2 + .21*y) + .075*np.cos(angle*3 - .51*y)
        r = 11.0 + .94*((y+3)/78)**2 + heights + ripple
        if winding > 0:
            r -= .34*np.maximum(pressure, 0)**3
        else:
            r += .16*np.sin(angle - 2*np.pi*(y+87)/19.6)
        tuck = np.clip((np.abs(y+1.2)-62.4)/6, 0, 1)
        r += ((11.48 if winding > 0 else 11.22)-r)*tuck*tuck*(3-2*tuck)
        p = np.stack([r*np.cos(angle), y, .92*r*np.sin(angle)], axis=-1)*.001
        # Derive normals from the actual rolled section. Normalize each
        # segment before averaging so the broad face cannot flatten the lip.
        across = unit(np.diff(p, axis=1))
        tangent = np.concatenate([across[:, :1], across[:, :-1]+across[:, 1:], across[:, -1:]], axis=1)
        n = unit(winding*np.cross(tangent, np.gradient(p, axis=0)))
        def strips(v):
            quads = np.stack([v[:-1, :-1], v[:-1, 1:], v[1:, 1:], v[1:, :-1]], axis=2)
            return quads[:, :, [0,1,2,0,2,3]].reshape(-1,3,3)[:, ::winding]
        labels = np.tile(np.repeat([names[k] for k in finishes], 2), turns*sides)
        return strips(p), strips(n), labels

    broad = ribbon(8, 1, [0, .045, .13, .47, .82, .945, 1],
                   [.46, 1.46, 1.79, 1.56, 1.34, 1.03, .46],
                   ['leather crease', 'hand polished oxblood', 'claret leather',
                    'claret leather', 'hand polished oxblood', 'leather crease'])
    lace = ribbon(7, -1, [0, .78, 1.54, 4.58, 5.34, 6.15],
                  [.65, 2.02, 2.31, 2.27, 1.99, .65],
                  ['leather crease', 'hand polished oxblood', 'claret leather',
                   'raw edge', 'leather crease'])
    return tuple(np.concatenate(pair) for pair in zip(broad, lace))


def write_surface(doc, binary, xyz, normals, material, tex=None):
    data = [('POSITION', xyz.reshape(-1, 3)), ('NORMAL', normals.reshape(-1, 3))]
    if tex is not None:
        data.append(('TEXCOORD_0', tex.reshape(-1, 2)))
    _, keep, inverse = np.unique(np.column_stack([v for _, v in data]), axis=0,
                                 return_index=True, return_inverse=True)
    attrs = {}
    for name, values in data:
        values = values[keep].astype('<f4')
        spec = dict(componentType=5126, type='VEC' + str(values.shape[1]),
                    min=values.min(0).tolist(), max=values.max(0).tolist())
        attrs[name] = write_array(doc, binary, values, spec, 34962)
    idx = write_array(doc, binary, inverse.ravel().astype('<u2'), dict(componentType=5123, type='SCALAR'), 34963)
    return dict(attributes=attrs, indices=idx, material=int(material))


def rebuild(source, raw, out, binary, budget, uv, *, split=False):
    counts = {}
    targets = BUDGETS[budget]
    if split:
        # Silver shell and the longer, tapered ash extension share the old blade allowance.
        targets = (1440, 2300, *targets[1:])
    separate_collar = source['nodes'][-1]['name'] == 'Wheel | fractured collar'
    if separate_collar:
        if not split:
            raise ValueError('Fractured collar requires a split blade')
        # Retain the actual broken arc and the extra relief at the damaged seat.
        targets = ((1740, 2130, 10200, *targets[3:], 2050) if budget >= 20000 else
                   (1440, 2000, 2690, *targets[3:], 1160))
    for mesh, target in zip(out['meshes'], targets, strict=True):
        high, normals, mat = mesh_data(source, raw, mesh)
        if separate_collar and mesh is out['meshes'][-1]:
            # V18's raised wire loops are already represented by the guard plates.
            # Reducing the hair-thin loops in place produces folded edges.
            core = np.abs(high[:, :, 2]).min(axis=1) < .012
            high, normals, mat = high[core], normals[core], mat[core]
        blade = len(counts) < (2 if split else 1)
        if split and not counts:
            # The inlaid wire and enamel are relief in the atlas, not floating shells.
            keep = np.array([m['name'].startswith(('VP.Silver | ', 'VP.Break | ')) for m in source['materials']])[mat]
            high, normals, mat = high[keep], normals[keep], mat[keep]
        guard = mesh['name'] == 'Arch | recess.L'
        adaptive = guard and budget >= 20000
        leather = mesh['name'] == 'Grip | crossing seam'
        if leather:
            if budget == 21000:
                xyz, normal, labels = fitted_wrap(source)
            else:
                xyz, normal, labels = wrap(source, 16 if budget == 20000 else 19, budget == 20000)
        elif adaptive:
            xyz, normal, labels = adaptive_guard(source, high, normals, mat, target,
                                                 separate_collar=separate_collar)
            if budget == 21000:
                # V14 batches a separate leather repair at the pommel into
                # the guard node. The new continuous wrap covers that joint.
                leather_slots = [i for i, m in enumerate(source['materials'])
                                 if m['name'].split(' | ')[-1] in
                                 ('claret leather', 'hand polished oxblood', 'leather crease', 'raw edge')]
                keep = ~((xyz[:, :, 1].min(1) > .160) & np.isin(labels, leather_slots))
                xyz, normal, labels = xyz[keep], normal[keep], labels[keep]
        else:
            if guard and not separate_collar:
                groups, _, _, rings = guard_components(high)
                keep = ~np.isin(groups, rings)
                high, normals, mat = high[keep], normals[keep], mat[keep]
                ring = lathe(source, 32)
                target -= len(ring[0])
            detail = None
            if budget >= 20000 and mesh['name'].startswith(('Pommel |', 'Throat |', 'Fire |')):
                tones = np.unique(mat)
                detail = np.column_stack([mat == tones[0], mat == tones[-1]])
            pos, ids, faces = reduce_shell(high, normals, target, blade, detail,
                                          blade and (split or budget >= 20000), split and blade,
                                          exact=separate_collar and blade and not counts)
            xyz = pos[faces]
        counts[mesh['name']] = len(xyz)
        if blade:
            tex = uv(xyz)
            tex[:, :, 0] = (tex[:, :, 0] + (xyz[:, :, 2].mean(1) < 0)[:, None]) * .5
            normal = np.repeat(orientation(xyz)[:, None], 3, axis=1)
            surfaces = [write_surface(out, binary, xyz, normal, mat[0], tex)]
        else:
            if not adaptive and not leather:
                normal, labels = transfer(pos, ids, faces, normals, mat)
            if guard and not adaptive and not separate_collar:
                xyz, normal, labels = [np.concatenate(pair) for pair in zip((xyz, normal, labels), ring)]
            counts[mesh['name']] = len(xyz)
            surfaces = []
            for p in mesh['primitives']:
                mask = labels == p['material']
                if mask.any():
                    surfaces.append(write_surface(out, binary, xyz[mask], normal[mask], p['material']))
        mesh['primitives'] = surfaces
    if sum(counts.values()) > budget:
        raise ValueError('Exceeded whole sword budget')
    return counts
