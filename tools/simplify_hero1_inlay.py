"""Reduce the baked right shoulder in Godot vertex order. See simplify_hero1_inlay.gd."""
import json
from pathlib import Path
import sys

import numpy as np

from hero1_meshopt import reorder, simplify
from hero1_runtime import OUTPUT, decode, read_array
from simplify_glb import boundary


def build(folder):
    doc, data = decode((OUTPUT / 'assembly.glb').read_bytes())
    node = next(n for n in doc['nodes'] if n['name'] == 'Pauldron.R')
    shell, *trim = doc['meshes'][node['mesh']]['primitives']
    other = sum(doc['accessors'][p['indices']]['count'] // 3 for p in trim)
    original = read_array(doc, data, shell['indices']).reshape(-1, 3)[:, [0, 2, 1]].ravel()
    xyz = read_array(doc, data, shell['attributes']['POSITION'])
    streams = {key: np.fromfile(folder / key, '<f4').reshape(-1, width)
               for key, width in [('POSITION', 3), ('NORMAL', 3), ('UV', 2)]}
    ids = np.fromfile(folder / 'indices', '<u4')
    if ids.size != original.size or not np.allclose(streams['POSITION'][ids], xyz[original], atol=1e-6, rtol=0):
        raise ValueError('Rebake gold before reducing the updated shoulder')
    # Lock material boundaries, but let matching pairs on UV seams collapse together.
    source = np.zeros(len(streams['POSITION']), dtype=np.uint32)
    source[ids] = original
    edges = boundary(original)
    locked = np.isin(source, np.concatenate([edges >> 32, edges & 0xffffffff]))
    curvature = None
    if (folder / 'normal2k.bin').exists():
        baked = np.fromfile(folder / 'uv.bin', '<f4').reshape(-1, 2)
        if not np.allclose(baked, streams['UV'], rtol=0, atol=1e-6):
            raise ValueError('Detail atlas differs from the approved shoulder UVs')
        # Peak angular variation over incident edges, shared across UV splits.
        ends = np.roll(ids.reshape(-1, 3), 1, axis=1).ravel()
        bend = np.linalg.norm(streams['NORMAL'][ids] - streams['NORMAL'][ends], axis=1)
        peak = np.zeros(len(xyz), dtype=np.float32)
        for corners in (ids, ends):
            np.maximum.at(peak, source[corners], bend)
        curvature = np.minimum(peak[source] / 0.6, 1)
    report = {'original': ids.size // 3 + other, 'trim': other, 'locked_edges': len(edges)}
    for level in (25, 10):
        result, error = simplify(ids, streams['POSITION'], streams['NORMAL'], level / 100,
                                 0.01, locked=locked, uv=streams['UV'], curvature=curvature)
        if not np.array_equal(boundary(source[result]), edges):
            raise ValueError('Changed shoulder boundary')
        keep, inverse = np.unique(result, return_inverse=True)
        indices, reduced = reorder(inverse.ravel().astype('<u4'), {k: v[keep] for k, v in streams.items()})
        target = folder / f'p{level}'
        target.mkdir()
        indices.tofile(target / 'indices')
        for key, values in reduced.items():
            values.tofile(target / key)
        report[target.name] = dict(main=len(indices)//3, total=len(indices)//3 + other,
                                   vertices=len(keep), relative_error=error)
    (folder / 'report.json').write_text(json.dumps(report, indent=2))


if __name__ == '__main__':
    build(Path(sys.argv[1]))
