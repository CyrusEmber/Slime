from pathlib import Path
import json
import struct
import numpy as np
from mathutils.bvhtree import BVHTree

out = Path(__file__).resolve().parent


def load(file):
    f = file.open('rb')
    f.seek(12)
    doc = json.loads(f.read(struct.unpack('<II', f.read(8))[0]))
    f.seek(8, 1)
    buf = f.read()

    def get(i):
        a = doc['accessors'][i]
        b = doc['bufferViews'][a['bufferView']]
        dim = dict(VEC3=3, VEC4=4, SCALAR=1)[a['type']]
        return np.frombuffer(buf, {5126: np.float32, 5121: np.uint8, 5123: np.uint16}[a['componentType']],
                             a['count'] * dim, b.get('byteOffset', 0)+a.get('byteOffset', 0)).reshape(-1,dim)
    result = {}
    for node in doc['nodes']:
        if 'mesh' not in node:
            continue
        verts, faces = [], []
        for part in doc['meshes'][node['mesh']]['primitives']:
            attr = part['attributes']
            faces.append(get(part['indices']).astype(int).reshape(-1, 3) + sum(map(len, verts)))
            verts.append(get(attr['POSITION']))
        result[node['name']] = (np.vstack(verts), np.vstack(faces).tolist())
    return result


armor = load(out/'Runner.glb')
asset = out.parent / 'hero1_cloth_v3'
cape, faces = load(asset / 'Cloth.glb')['Cape']
parts = ['Thigh','Knee','Shin','Boot']*2 + ['Upper','Forearm']*2
with (asset / 'run/motion.f32').open('rb') as file:
    cols, rows = struct.unpack('<II', file.read(8))
    count = cols * rows
    rest = np.fromfile(file, np.float32, count * 3).reshape(count, 3)
    poses = np.fromfile(file, np.float32).reshape(450, count + 4 * len(parts), 3)
assert np.isfinite(poses).all()
t = np.clip((rest[0, 1] - cape[:, 1]) / (rest[0, 1] - rest[-1, 1]), 0, 1)
width = np.interp(t, np.linspace(0, 1, rows), rest[cols-1::cols, 0])
u = np.clip(.5 + .5 * cape[:, 0] / width, 0, 1)
uv = np.column_stack((u, t)) * [cols-1, rows-1]
cells = np.minimum(uv.astype(int), [cols-2, rows-2])
x, y = (uv - cells).T
indices = (cells[:, 0] + cols * cells[:, 1])[:, None] + [0, 1, cols, cols+1]
weights = np.column_stack(((1-x)*(1-y), x*(1-y), (1-x)*y, x*y))
upper = (cape[:, 1] >= .864) & (cape[:, 1] < .90)
assert upper.any()
upper_peak = 0.0
contacts = {}
for i, frame in enumerate(poses):
    xyz = cape + np.einsum('ij,ijk->ik', weights, (frame[:count] - rest)[indices])
    if i == 0:
        hanging = xyz[upper]
    upper_peak = max(upper_peak, np.median(np.linalg.norm(xyz[upper] - hanging, axis=1)))
    sheet = BVHTree.FromPolygons(xyz.tolist(),faces,all_triangles=True)
    for j, part in enumerate(parts):
        v, f = armor[part]
        pose = frame[count+4*j:count+4*j+4]
        pts = v @ pose[:3] + pose[3]
        area = xyz[(xyz[:,1] >= pts[:,1].min()-.04) & (xyz[:,1] <= pts[:,1].max()+.04)]
        if not len(area) or (area.max(0) < pts.min(0)).any() or (area.min(0) > pts.max(0)).any():
            continue
        hits = sheet.overlap(BVHTree.FromPolygons(pts.tolist(), f, all_triangles=True))
        if hits:
            contacts.setdefault(part,[]).append((i,len(hits)))
print('intersections',[(k,len(v),v[:4],v[-4:]) for k,v in contacts.items()])
print('Upper cape peak median motion (mm)', upper_peak * 1000)
assert upper_peak > .005
assert not contacts
