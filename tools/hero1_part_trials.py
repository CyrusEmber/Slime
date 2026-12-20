"""Build review-only per-part Hero1 GLBs. Each tier starts at the runtime originals."""
import argparse
import hashlib
import json
from pathlib import Path

import numpy as np

if __package__:
    from .hero1_armor_lod import compact_armor
    from .hero1_meshopt import simplify
    from .hero1_runtime import OUTPUT, decode
    from .simplify_glb import reduce_glb
else:
    from hero1_armor_lod import compact_armor
    from hero1_meshopt import simplify
    from hero1_runtime import OUTPUT, decode
    from simplify_glb import reduce_glb

CAPE = 'Cape | Ashen Pilgrim'
PLATE = 'Pauldron.R'


def counts(blob):
    doc, _ = decode(blob)
    return {n['name']: [doc['accessors'][p['indices']]['count'] // 3
                        for p in doc['meshes'][n['mesh']]['primitives']]
            for n in doc['nodes'] if 'mesh' in n}


def protect_crown(name, slot, positions):
    # The solidify taper above 1.154 m leaves very little space between layers.
    # Keep both sides and a transition band where the hood approaches the helm.
    if name == 'Hood':
        # Include the entire crown_lift and rolled brow deformation in hero1_cloth.gd.
        return positions[:, 1] >= 1.105
    return None


def refine_armor(material, ids, pos, normals, locked, result, error):
    """Revisit small relief independently of the bounding box of the entire plate."""
    finish = material.split(' | ')[-1].split('.')[0]
    floors = {'Steel': .125, 'Rolled gold': .22, 'Inlay': .25, 'Line cut': .18,
              'Burnished studs': .30, 'Bevel': .3, 'Honed lip': .3}
    if finish not in floors:
        return result, error
    high, low = ids.reshape(-1, 3), result.reshape(-1, 3)
    parent = np.arange(len(pos))
    while True:
        prior = parent.copy()
        np.minimum.at(parent, high, parent[high].min(1)[:, None])
        parent = parent[parent]
        if np.array_equal(prior, parent):
            break
    labels = parent[high[:, 0]]
    surviving = parent[low[:, 0]]
    if not np.all(parent[low] == surviving[:, None]):
        raise ValueError('Armor simplification joined disconnected components')
    sizes = np.bincount(labels, minlength=len(pos))
    kept = np.bincount(surviving, minlength=len(pos))
    # The exposed left shoulder has no baked detail normals. Its long, grazing
    # specular highlight makes even small changes in the tip curvature visible.
    floor = .45 if 'Shoulder.L | Steel' in material else floors[finish]
    target = np.maximum(np.ceil(sizes * floor), 24).astype(int)
    revisit = (sizes > kept) & (kept < target)
    if not revisit.any():
        return result, error
    pieces = [low[~revisit[surviving]].ravel()]
    fixed = np.zeros(len(pos), dtype=bool)
    fixed[locked] = True
    fixed[result] = True
    for k in np.flatnonzero(revisit):
        faces = high[labels == k]
        vertices, local = np.unique(faces, return_inverse=True)
        if target[k] >= len(faces) or fixed[vertices].all():
            pieces.append(faces.ravel())
            continue
        # Use local scale for the error limit. Keep the old silhouette samples
        # and all material boundaries, and spend extra faces on normal changes.
        extra, local_error = simplify(local, pos[vertices], normals[vertices], target[k]/len(faces),
                                      .0045, locked=fixed[vertices])
        pieces.append(vertices[extra])
        error = max(error, local_error)
    return np.concatenate(pieces), error


def trial(blob, level, assembly, *, adaptive=False):
    before = counts(blob)
    ratio = level / 100
    # hero1_necklace.gd indexes 57 loops of 200 vertices on each strand.
    protected = (CAPE, PLATE, 'Chain | L', 'Chain | R')
    names = [n for n in before if not assembly or n not in protected]
    refine = refine_armor if assembly and adaptive else None
    candidate, rows = reduce_glb(blob, names, ratio, max_error=0.005, protect=protect_crown, refine=refine)
    if assembly:
        # Keep the original plate as a carrier for the separately UV-split inlay.
        candidate, cloth = reduce_glb(candidate, [CAPE], ratio, paired=True)
        rows.extend(cloth)
    after = counts(candidate)
    if before.keys() != after.keys() or any(len(before[k]) != len(after[k]) for k in before):
        raise ValueError('Changed node or material layout')
    for row in rows:
        k, i = row['node'], row['surface']
        if not 0 < after[k][i] <= before[k][i] or after[k][i] != row['remaining']:
            raise ValueError(f'Unexpected output for {k} surface {i}')
    return candidate, after


def build(folder, shoulders, *, adaptive=False, compact=False):
    folder.mkdir(parents=True, exist_ok=False)
    report = {}
    for asset in ('assembly', 'vespers'):
        blob = (OUTPUT / (asset + '.glb')).read_bytes()
        before = counts(blob)
        parts = {k: {'original': sum(v)} for k, v in before.items()}
        report[asset] = {'source': hashlib.sha256(blob).hexdigest(), 'parts': parts}
        for level in (25, 10):
            tier = f'p{level}'
            target = folder / tier
            target.mkdir(exist_ok=True)
            candidate, after = trial(blob, level, asset == 'assembly', adaptive=adaptive)
            if compact and asset == 'assembly':
                candidate = compact_armor(candidate, level)
                reduced = counts(candidate)
                for k, prior in after.items():
                    if any(not 0 < a <= b for a, b in zip(reduced[k], prior, strict=True)):
                        raise ValueError(f'Invalid armor surface count on {k}')
                    parts[k][tier + '_before_compaction'] = sum(prior)
                after = reduced
            (target / (asset + '.glb')).write_bytes(candidate)
            if asset == 'assembly':
                source = shoulders[level]
                plate = json.loads((source / 'report.json').read_text())
                if plate['original'] != sum(before[PLATE]) or plate['trim'] != sum(after[PLATE][1:]):
                    raise ValueError('Shoulder trial does not match')
                (target / 'plate.res').write_bytes((source / (tier + '.res')).read_bytes())
                after[PLATE][0] = plate[tier]['main']
                if compact:
                    parts[PLATE][tier + '_before_compaction'] = sum(after[PLATE])
            for k, surfaces in after.items():
                parts[k][tier] = sum(surfaces)
        totals = {k: sum(row[k] for row in parts.values()) for k in ('original', 'p25', 'p10')}
        report[asset]['totals'] = totals
        print(asset, totals)
    (folder / 'report.json').write_text(json.dumps(report, indent=2, ensure_ascii=False), encoding='utf-8')


if __name__ == '__main__':
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('--adaptive', action='store_true', help='Refine isolated armor relief at local scale')
    cli.add_argument('--compact-armor', action='store_true', help='Reduce split trim and wear after adaptive refinement')
    for option in ('out', 'shoulder25', 'shoulder10'):
        cli.add_argument('--' + option, type=Path, required=True)
    args = cli.parse_args()
    build(args.out, {25: args.shoulder25, 10: args.shoulder10},
          adaptive=args.adaptive or args.compact_armor, compact=args.compact_armor)
