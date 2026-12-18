"""Geometry from the active scene of a pinned, unskinned GLB."""
import hashlib
import json
import struct
from dataclasses import dataclass

import numpy as np

if __package__:
    from .model_records import Model, PRODUCTION, local, original_defect
else:
    from model_records import Model, PRODUCTION, local, original_defect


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


def read_glb(path, *, allow_skins=False):
    if reason := original_defect(path):
        raise ValueError(f'Excluded original: {reason}')
    with path.open('rb') as stream:
        magic, version, size, length, kind = struct.unpack('<4s4I', stream.read(20))
        if (magic, version, size, kind) != (b'glTF', 2, path.stat().st_size, 0x4e4f534a) or length > size-28:
            raise ValueError('Expected a GLB 2.0 JSON chunk')
        doc = json.loads(stream.read(length))
        length, kind = struct.unpack('<II', stream.read(8))
        if kind != 0x004e4942 or stream.tell() + length != size or (doc.get('skins') and not allow_skins):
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


def welded_mesh(points, faces):
    # Sort scalar records instead of comparing Python tuples of coordinates.
    xyz = np.ascontiguousarray(points + 0.0)
    records = xyz.view(np.dtype((np.void, xyz.dtype.itemsize*3))).ravel()
    _, first, ids = np.unique(records, return_index=True, return_inverse=True)
    return points[first], ids.reshape(-1)[faces]


def topology_counts(points, faces, welded_mesh_data=None):
    """Ignore UV/normal splits. Never weld across primitives or modify input."""
    unique, welded = welded_mesh_data if welded_mesh_data is not None else welded_mesh(points, faces)
    cross = np.cross(unique[welded[:, 1]] - unique[welded[:, 0]],
                     unique[welded[:, 2]] - unique[welded[:, 0]])
    valid = np.any(cross != 0, axis=1)
    a, b, c = welded[valid].T
    start, end = np.concatenate((a,b,c)), np.concatenate((b,c,a))
    keys = np.minimum(start,end) * np.int64(len(unique)) + np.maximum(start,end)
    _, counts = np.unique(keys, return_counts=True)
    return dict(distinct_positions=len(unique), zero_area_faces=int((~valid).sum()),
                boundary_edges=int((counts == 1).sum()), edges_over_two_faces=int((counts > 2).sum()))


def glb_summary(path):
    return _measure(*read_glb(path))


def inspect_glb(path, *, parts=False, topology=False, analysis=None):
    doc, data = read_glb(path, allow_skins=True)
    report = dict(path=str(path), bytes=path.stat().st_size, images=len(doc.get('images', [])),
                  skins=len(doc.get('skins', [])), animations=len(doc.get('animations', [])))
    if report['skins']:
        report['warning'] = 'Raw mesh positions with node transforms only. Skin deformation not evaluated.'
    surfaces = [] if analysis else None
    report.update(_measure(doc, data, report, parts, topology, surfaces))
    if analysis:
        if __package__:
            from .model_slices import analyze_slices
        else:
            from model_slices import analyze_slices
        if analysis.sections or analysis.thickness or analysis.curvature or analysis.svg or analysis.details:
            report['sections'] = analyze_slices(surfaces, analysis)
        if analysis.components:
            report['connected_regions'] = [connected_regions(s) for s in surfaces]
        if analysis.symmetry:
            report['mirror'] = mirror_check(surfaces, analysis.symmetry, analysis.tolerance_mm)
    return report


def connected_regions(surface):
    """Hook root IDs downwards and compress paths until every edge agrees."""
    points, faces = surface.welded()
    roots = np.arange(len(points))
    while True:
        groups = roots[faces]
        lo = groups.min(1)
        different = lo != groups.max(1)
        if not different.any():
            break
        np.minimum.at(roots, groups[different], lo[different,None])
        while not np.array_equal(roots, roots[roots]):
            roots = roots[roots]
    labels, counts = np.unique(roots[faces[:,0]], return_counts=True)
    largest = []
    for i in counts.argsort()[::-1][:8]:
        region = points[roots == labels[i]]
        largest.append(dict(triangles=int(counts[i]), size_xyz_mm=np.ptp(region,axis=0).round(3).tolist()))
    return dict(node=surface.node, primitive=surface.primitive, count=len(labels), largest=largest)


def mirror_check(surfaces, axis, tolerance):
    """Sample vertex correspondence without assuming identical triangulation."""
    points = np.concatenate([s.points for s in surfaces])
    index = 'xyz'.index(axis)
    center = (points[:,index].min()+points[:,index].max())/2
    if tolerance is None:
        tolerance = np.ptp(points,axis=0).max()*.01
    if not np.isfinite(tolerance) or tolerance <= 0:
        raise ValueError('Expected finite positive mirror tolerance')
    sample = np.random.default_rng(0).choice(len(points), min(4096,len(points)), replace=False)
    # Search occupied cells and their 26 neighbors, then check Euclidean distance.
    origin = points.min(0)
    cells = np.floor((points-origin)/tolerance).astype(np.int64)
    shape = cells.max(0)+4
    weights = np.array([1,shape[0],shape[0]*shape[1]])
    keys = cells @ weights
    order = keys.argsort()
    keys = keys[order]
    neighbors = np.indices((3,3,3)).reshape(3,-1).T-1
    def score(plane, subset):
        reflected = points[subset].copy()
        reflected[:,index] = 2*plane-reflected[:,index]
        targets = np.floor((reflected-origin)/tolerance).astype(np.int64) @ weights
        lookup = targets[:,None]+neighbors @ weights
        starts, ends = np.searchsorted(keys,lookup), np.searchsorted(keys,lookup,side='right')
        hits = 0
        for point, left, right in zip(reflected,starts,ends):
            for i in np.flatnonzero(left < right):
                diff = points[order[left[i]:right[i]]]-point
                if np.any(np.einsum('ij,ij->i',diff,diff) <= tolerance**2):
                    hits += 1
                    break
        return hits

    # Compare robust midpoints and local offsets. Always retain the old baseline.
    coords = points[:,index]
    quantiles = np.percentile(coords,[1,5,10,20,30,50,70,80,90,95,99])
    candidates = dict.fromkeys([center,*((quantiles+quantiles[::-1])/2)])
    coarse = max(candidates,key=lambda mid:score(mid,sample[:384]))
    candidates = dict.fromkeys([center,coarse,*(coarse+tolerance*np.arange(-2,2.1,.5))])
    finalists = sorted(candidates,key=lambda mid:score(mid,sample[:384]),reverse=True)[:3]
    baseline = score(center,sample)
    hits, plane = baseline, center
    for mid in finalists:
        if mid != center:
            count = score(mid,sample)
            if count > hits:
                hits, plane = count, mid
    return dict(axis=axis, plane_mm=float(plane), tolerance_mm=float(tolerance),
                bounds_midpoint_mm=float(center), baseline_fraction=round(baseline/len(sample),5),
                sampled_vertices=len(sample), matched_vertices=hits, fraction=round(hits/len(sample),5))


def _measure(doc, data, report=None, parts=False, topology=False, surfaces=None):
    """Count triangle instances in the active scene, in native glTF axes."""
    vertices = triangles = 0
    rows = []
    materials = set()
    low, high = np.full(3, np.inf), np.full(3, -np.inf)
    for node in hierarchy(doc):
        if node['mesh'] is None:
            continue
        mesh = doc['meshes'][node['mesh']]
        if 'EXT_mesh_gpu_instancing' in doc['nodes'][node['node']].get('extensions', {}):
            raise ValueError('GPU instancing is unsupported')
        for number, primitive in enumerate(mesh['primitives']):
            if primitive.get('mode', 4) != 4 or 'targets' in primitive or doc.get('extensionsRequired'):
                raise ValueError('Expected static uncompressed triangles')
            points = accessor(doc, data, primitive['attributes']['POSITION'])
            if points.shape[1] != 3:
                raise ValueError('Expected VEC3 positions')
            vertices += len(points)
            if 'indices' in primitive:
                indices = accessor(doc, data, primitive['indices']).ravel()
                if indices.dtype.kind != 'u' or indices.max() >= len(points):
                    raise ValueError('Invalid triangle indices')
                faces = indices.reshape(-1, 3)
            else:
                faces = np.arange(len(points)).reshape(-1, 3)
            triangles += len(faces)
            count = len(points)
            if 'indices' in primitive and (topology or surfaces is not None):
                used, inverse = np.unique(indices, return_inverse=True)
                points = points[used]
                faces = inverse.reshape(-1, 3)
            elif 'indices' in primitive:
                points = points[np.unique(indices)]
            world = transform(np.array(node['world']), points)
            if surfaces is not None:
                surface = Surface(node['node'], number, world * 1000, faces)
                surfaces.append(surface)
            if report is not None:
                attrs = primitive['attributes']
                row = dict(node=node['node'], name=node['name'] or mesh.get('name'), primitive=number,
                           vertices=count, triangles=len(faces), material=primitive.get('material'),
                           normals='NORMAL' in attrs, uv0='TEXCOORD_0' in attrs,
                           size_xyz_m=np.ptp(world, axis=0).round(6).tolist())
                if topology:
                    row['topology'] = topology_counts(world, faces, surface.welded() if surfaces is not None else None)
                rows.append(row)
            low = np.minimum(low, world.min(axis=0))
            high = np.maximum(high, world.max(axis=0))
            if 'material' in primitive:
                materials.add(primitive['material'])
    if not triangles or not np.isfinite(high - low).all():
        raise ValueError('No measurable geometry')
    names = [doc['materials'][i].get('name') or f'#{i}' for i in sorted(materials)]
    if report is not None:
        report.update(primitives=len(rows), center_xyz_m=((high+low)/2).round(6).tolist(),
                      missing_normals=sum(not r['normals'] for r in rows),
                      missing_uv0=sum(not r['uv0'] for r in rows))
        if topology:
            report['topology_per_primitive_sum'] = {
                key: sum(r['topology'][key] for r in rows) for key in rows[0]['topology']}
        if parts:
            report['parts'] = rows
    return dict(vertices=vertices, triangles=triangles, gltf_size_xyz_m=(high-low).round(6).tolist(),
                materials=names)


@dataclass
class Surface:
    node: int
    primitive: int
    points: np.ndarray
    faces: np.ndarray

    def welded(self):
        if not hasattr(self, '_welded'):
            self._welded = welded_mesh(self.points, self.faces)
        return self._welded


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
