"""Body landmarks, joint frames and dependent evidence."""
import hashlib
import json
from copy import deepcopy

import numpy as np

if __package__:
    from .model_sections import plane_axes, sections
    from .model_spatial import write_record
else:
    from model_sections import plane_axes, sections
    from model_spatial import write_record


def key(inputs):
    return hashlib.sha256(json.dumps(inputs, sort_keys=True, allow_nan=False).encode()).hexdigest()[:20]


def estimate(report, surfaces):
    dawn = report['model'] == 'ashen_dawn'
    if dawn:
        hints = {'shoulder': (137, 25, 1226), 'elbow': (201, 35, 1027), 'wrist': (276, 5, 829),
                 'hip': (88, -5, 825), 'knee': (102, -3, 530), 'ankle': (132, 22, 195)}
        reference = 'tools/ashen_dawn.py'
    else:
        hints = {'shoulder': (162, 4, 910), 'elbow': (218, -20, 737), 'wrist': (280, 0, 640),
                 'hip': (105, 0, 610), 'knee': (105, -18, 372), 'ankle': (105, 21, 78)}
        reference = 'production/.local/hero1/run/run.gd'
    chains = [('hip', 'knee', 'ankle'), ('shoulder', 'elbow', 'wrist')]
    points = np.concatenate([s.points for s in surfaces])
    joints = {}
    for side, sign in [('l', 1), ('r', -1)]:
        for chain in chains:
            parent = None
            for joint in chain:
                x, y, z = hints[joint]
                cloud = points
                source = 'all'
                if dawn and joint in chains[0]:
                    target = 'tripo_part_1' if side == 'l' else 'tripo_part_2'
                    node = next(n for n in report['nodes'] if n['name'] == target)
                    cloud = next(s.points for s in surfaces if s.node == node['node'])
                    source = target
                else:
                    cloud = cloud[(abs(cloud[:, 0]-sign*x) < 60) & (abs(cloud[:, 1]-y) < 75)]
                centers = []
                for level in range(z-15, z+16, 5):
                    band = cloud[abs(cloud[:, 2]-level) < 2.5, :2]
                    if len(band) > 8:
                        centers.append(np.percentile(band, [1, 99], axis=0).mean(0))
                if not centers:
                    raise ValueError(f'No source sections for {joint}_{side}')
                anchor = f'{joint}_{side}'
                center = [*np.mean(centers, axis=0).tolist(), z]
                evidence = reference
                if dawn and joint in ('knee', 'ankle'):
                    evidence = 'tools/ashen_dawn_greave.py'
                if not dawn and joint == 'wrist':
                    evidence = 'source wrist band estimate'
                joints[anchor] = dict(parent=parent, center_mm=center, method='mean of 1-99% section midpoints',
                                      evidence=evidence, mesh=source, state='estimated',
                                      hint_mm=[x*sign, y, z], samples=len(centers))
                parent = anchor
            names = [f'{j}_{side}' for j in chain]
            for index, anchor in enumerate(names):
                i = min(index, len(names)-2)
                vector = np.subtract(joints[names[i]]['center_mm'], joints[names[i+1]]['center_mm'])
                joints[anchor]['axes'] = plane_axes(vector).tolist()
                joints[anchor]['axis_method'] = 'proximal direction, projected character left, unconfirmed roll'
    return joints


def body(report, surfaces):
    joints = estimate(report, surfaces)
    height = report['height_mm']
    crown = max(mesh['bounds_mm'][1][2] for mesh in report['meshes'])
    proportions = {name: row['center_mm'][2] / height for name, row in joints.items()}
    proportions.update(crown_mm=crown, sole_mm=report['grounding_error_mm'], height_mm=height)
    links = {}
    for side in ('l', 'r'):
        for part, start, end in [('greave', 'knee', 'ankle'), ('cuisse', 'hip', 'knee'),
                                 ('upper_arm', 'shoulder', 'elbow'), ('forearm', 'elbow', 'wrist')]:
            anchors = [f'{start}_{side}', f'{end}_{side}']
            for role in ('local_sections', 'fit', 'attachment'):
                links[f'{part}_{side}.{role}'] = anchors
    record = dict(geometry=report['id'], estimates=joints, corrections={}, proportions=proportions,
                  dependencies=links, affected=[], parent=None)
    record['id'] = 'body_' + key(record)
    return record


def anchor(record, name):
    return record['estimates'][name] | record['corrections'].get(name, {})


def correct(record, name, center, axes, decision):
    if name not in record['estimates'] or not decision.strip():
        raise ValueError('Expected a known anchor and review decision')
    frame = np.array(axes, float)
    location = np.array(center, float)
    if (frame.shape != (3, 3) or not np.allclose(frame @ frame.T, np.eye(3)) or np.linalg.det(frame) <= 0
            or location.shape != (3,) or not np.all(np.isfinite(location))):
        raise ValueError('Invalid attachment frame')
    updated = deepcopy(record)
    updated['parent'] = updated.pop('id')
    updated['corrections'][name] = dict(center_mm=location.tolist(), axes=frame.tolist(), state='confirmed',
                                        method='manual correction', decision=decision)
    updated['affected'] = sorted(item for item, anchors in record['dependencies'].items() if name in anchors)
    updated['proportions'][name] = float(location[2]/updated['proportions']['height_mm'])
    updated['id'] = 'body_' + key(updated)
    return updated


def greave_sections(folder, record, surface):
    knee = anchor(record, 'knee_l')
    ankle = anchor(record, 'ankle_l')
    origin = ankle['center_mm']
    axis = np.subtract(knee['center_mm'], origin)
    frames = {'world': dict(start=100, stop=515, seed=[120, 18]),
              'local': dict(start=-95, stop=320, seed=[0, 0], origin=origin, normal=axis.tolist())}
    result = {}
    for frame, options in frames.items():
        inputs = dict(geometry=record['geometry'], node=surface.node, primitive=surface.primitive,
                      options=options, analyzer=1)
        if frame == 'local':
            inputs.update(knee=knee, ankle=ankle)
        path = folder / f'greave_l_{frame}_{key(inputs)}.json'
        if path.exists():
            data = json.loads(path.read_text(encoding='utf-8'))
            if data['inputs'] != inputs:
                raise ValueError(f'Conflicting section inputs: {path}')
        else:
            data = sections(surface, **options)
            data['inputs'] = inputs
            write_record(path, data)
        result[frame] = dict(path=path.name, count=len(data['rows']),
                             unavailable=[r['offset_mm'] for r in data['rows'] if r['selected'] is None])
    return result
