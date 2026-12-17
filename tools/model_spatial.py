"""Geometry from the active scene of a pinned, unskinned GLB."""
import hashlib
import json
import struct
from dataclasses import dataclass

import numpy as np

if __package__:
    from .model_records import Model, PRODUCTION, local
else:
    from model_records import Model, PRODUCTION, local


FRAMES = {
    'hero1': dict(scale=1000, axes=[[1, 0, 0], [0, 0, -1], [0, 1, 0]], sole_offset=0,
                  calibration='tools/hero1_leg.py'),
    'ashen_dawn': dict(scale=1564, axes=[[0, 0, -1], [1, 0, 0], [0, 1, 0]], sole_offset=1545 - 778,
                       calibration='tools/ashen_dawn.py', height_from_top_mm=1545),
}


def node_matrix(node):
    if 'matrix' in node:
        return np.array(node['matrix'], dtype=float).reshape(4, 4).T
    x, y, z, w = node.get('rotation', (0, 0, 0, 1))
    rotation = np.array([[1-2*(y*y+z*z), 2*(x*y-z*w), 2*(x*z+y*w)],
                         [2*(x*y+z*w), 1-2*(x*x+z*z), 2*(y*z-x*w)],
                         [2*(x*z-y*w), 2*(y*z+x*w), 1-2*(x*x+y*y)]])
    matrix = np.eye(4)
    matrix[:3, :3] = rotation * node.get('scale', [1, 1, 1])
    matrix[:3, 3] = node.get('translation', [0, 0, 0])
    return matrix


def hierarchy(doc):
    scene = doc['scenes'][doc.get('scene', 0)]
    seen = set()

    def visit(index, parent, matrix):
        if index in seen:
            raise ValueError(f'Repeated scene node: {index}')
        seen.add(index)
        node = doc['nodes'][index]
        transform = node_matrix(node)
        world = matrix @ transform
        yield dict(node=index, name=node.get('name'), parent=parent, mesh=node.get('mesh'),
                   local=transform.tolist(), world=world.tolist())
        for child in node.get('children', []):
            yield from visit(child, index, world)

    for index in scene['nodes']:
        yield from visit(index, None, np.eye(4))


def transform(matrix, points):
    return points @ matrix[:3, :3].T + matrix[:3, 3]


def read_glb(path):
    with path.open('rb') as stream:
        magic, version, size, length, kind = struct.unpack('<4s4I', stream.read(20))
        if (magic, version, size, kind) != (b'glTF', 2, path.stat().st_size, 0x4e4f534a):
            raise ValueError('Expected a GLB 2.0 JSON chunk')
        doc = json.loads(stream.read(length))
        length, kind = struct.unpack('<II', stream.read(8))
        if kind != 0x004e4942 or stream.tell() + length != size or doc.get('skins'):
            raise ValueError('Expected one binary chunk and unskinned geometry')
        return doc, stream.read(length)


def accessor(doc, data, index):
    item = doc['accessors'][index]
    view = doc['bufferViews'][item['bufferView']]
    if view['buffer'] != 0 or 'sparse' in item or item.get('normalized'):
        raise ValueError(f'Unsupported accessor: {index}')
    dtype = np.dtype({5126: '<f4', 5125: '<u4', 5123: '<u2', 5121: 'u1'}[item['componentType']])
    width = {'VEC3': 3, 'SCALAR': 1}[item['type']]
    offset = view.get('byteOffset', 0) + item.get('byteOffset', 0)
    stride = view.get('byteStride', dtype.itemsize * width)
    return np.ndarray((item['count'], width), dtype, data, offset, strides=(stride, dtype.itemsize))


@dataclass
class Surface:
    node: int
    primitive: int
    points: np.ndarray
    faces: np.ndarray


def analyze(root, name):
    model = Model.load(root, name)
    path = model.source(root, 'original')
    source = model.sources['original']
    doc, data = read_glb(path)
    frame = FRAMES[name]
    canonical = np.eye(4)
    canonical[:3, :3] = np.array(frame['axes']) * frame['scale']
    canonical[2, 3] = frame['sole_offset']
    inverse = np.linalg.inv(canonical)
    nodes = list(hierarchy(doc))
    surfaces, meshes = [], []
    tolerance = 1e-6
    for node in nodes:
        if node['mesh'] is None:
            continue
        world = np.array(node['world'])
        for index, primitive in enumerate(doc['meshes'][node['mesh']]['primitives']):
            if primitive.get('mode', 4) != 4 or 'targets' in primitive:
                raise ValueError('Expected static triangles')
            vertices = accessor(doc, data, primitive['attributes']['POSITION'])
            indices = (accessor(doc, data, primitive['indices']) if 'indices' in primitive
                       else np.arange(len(vertices)))
            if indices.max() >= len(vertices):
                raise ValueError('Out-of-bounds vertex index')
            faces = indices.reshape(-1, 3)
            if np.linalg.det((canonical @ world)[:3, :3]) < 0:
                faces = faces[:, ::-1]
            points = transform(canonical @ world, vertices)
            surfaces.append(Surface(node['node'], index, points, faces))
            ids = np.r_[points.argmin(0), points.argmax(0)]
            original = transform(world, vertices[ids])
            error = np.max(np.abs(transform(inverse, points[ids]) - original)) * frame['scale']
            if not np.isfinite(error) or error > tolerance:
                raise ValueError(f'Landmark round trip failed: {error} mm')
            lo, hi = points.min(0), points.max(0)
            meshes.append(dict(node=node['node'], primitive=index, vertices=len(points), triangles=len(faces),
                               side='left' if lo[0] > 0 else 'right' if hi[0] < 0 else 'crosses_midline',
                               bounds_mm=[lo.tolist(), hi.tolist()], landmark_indices=ids.tolist(),
                               world_landmarks=original.tolist(), landmarks_mm=points[ids].tolist(),
                               round_trip_error_mm=float(error)))
    bounds = np.array([mesh['bounds_mm'] for mesh in meshes])
    low, high = bounds[:, 0].min(0), bounds[:, 1].max(0)
    inputs = dict(source=source, frame=frame, analyzer=2 if np.linalg.det(canonical[:3, :3]) < 0 else 1)
    baseline = 'b_' + hashlib.sha256(json.dumps(inputs, sort_keys=True).encode()).hexdigest()[:20]
    report = dict(id=baseline, model=name, inputs=inputs, units='mm', axes=['left', 'back', 'up'],
                  datum='Nominal sole plane Z=0', grounding_error_mm=float(low[2]),
                  height_mm=float(high[2]-low[2]), world_to_mm=canonical.tolist(), mm_to_world=inverse.tolist(),
                  scene=doc.get('scene', 0), nodes=nodes, meshes=meshes, tolerance_mm=tolerance,
                  skins=0, unresolved=['joint centers and axes unconfirmed'])
    return report, surfaces


def write_baseline(root, report):
    path = local(root, PRODUCTION / report['model'] / 'spatial' / report['id'] / 'baseline.json')
    return write_record(path, report)


def write_record(path, report):
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.exists():
        if json.loads(path.read_text(encoding='utf-8')) != report:
            raise ValueError(f'Conflicting baseline: {path}')
    else:
        with path.open('x', encoding='utf-8') as stream:
            json.dump(report, stream, indent=2, allow_nan=False)
            stream.write('\n')
    return path
