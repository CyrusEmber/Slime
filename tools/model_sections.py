"""Ordered 5 mm sections in world or limb coordinates."""
from collections import defaultdict

import numpy as np


def plane_axes(normal):
    normal = np.array(normal, float)
    if not np.linalg.norm(normal):
        raise ValueError('Zero limb axis')
    normal /= np.linalg.norm(normal)
    reference = [1, 0, 0] if abs(normal[0]) < .95 else [0, 1, 0]
    y = np.cross(normal, reference)
    y /= np.linalg.norm(y)
    return np.array([np.cross(y, normal), y, normal])


def intersect(surface, heights, level):
    faces = surface.faces
    above = heights > level
    a, b, c = above[faces.T]
    ids = np.flatnonzero((a != b) | (b != c))
    selected = faces[ids]
    following = np.roll(selected, -1, axis=1)
    mask = above[selected] != above[following]
    first, last = selected[mask], following[mask]
    factor = (level - heights[first]) / (heights[last] - heights[first])
    points = surface.points[first] + (surface.points[last] - surface.points[first]) * factor[:, None]
    return ids, points.reshape(-1, 2, 3)


def components(ids, segments):
    graph = defaultdict(list)
    coordinates = {}
    ends = []
    for index, pair in enumerate(segments.round(7)):
        a, b = map(tuple, pair)
        ends.append((a, b))
        if a == b:
            continue
        coordinates[a], coordinates[b] = segments[index]
        graph[a].append(index)
        graph[b].append(index)
    remaining = {i for edges in graph.values() for i in edges}
    while remaining:
        first = ends[min(remaining)][0]
        todo, vertices, edges = [first], set(), set()
        while todo:
            current = todo.pop()
            if current in vertices:
                continue
            vertices.add(current)
            for edge in graph[current]:
                edges.add(edge)
                todo.extend(ends[edge])
        remaining.difference_update(edges)
        if any(len(graph[v]) > 2 for v in vertices):
            yield dict(reason='branching section', segments_mm=segments[sorted(edges)].tolist(),
                       face_ids=ids[sorted(edges)].tolist())
            continue
        endpoints = [v for v in vertices if len(graph[v]) == 1]
        current = min(endpoints or vertices)
        points, faces = [coordinates[current]], []
        while edges:
            edge = next(i for i in graph[current] if i in edges)
            edges.remove(edge)
            faces.append(int(ids[edge]))
            a, b = ends[edge]
            current = a if current == b else b
            points.append(coordinates[current])
        yield dict(reason='open section' if endpoints else None, raw_mm=np.array(points).tolist(), face_ids=faces)


def contains(loop, point):
    x, y = point
    a, b = loop[:-1], loop[1:]
    active = (a[:, 1] > y) != (b[:, 1] > y)
    a, b = a[active], b[active]
    crossing = a[:, 0] + (y - a[:, 1]) * (b[:, 0] - a[:, 0]) / (b[:, 1] - a[:, 1])
    return bool(np.count_nonzero(crossing > x) % 2)


def moments(loop):
    x, y = loop[:-1].T
    u, v = loop[1:].T
    cross = x*v - u*y
    cross *= np.sign(cross.sum())
    return np.array([cross.sum()/2, cross @ (x+u)/6, cross @ (y+v)/6,
                     cross @ (x*x+x*u+u*u)/12, cross @ (y*y+y*v+v*v)/12,
                     cross @ (2*x*y+x*v+u*y+2*u*v)/24])


def measure(loops):
    rows = [moments(loop) for loop in loops]
    if any(row[0] < 1e-9 for row in rows):
        return None
    area, x, y, xx, yy, xy = rows[0] - np.sum(rows[1:], axis=0)
    if area <= 0:
        return None
    center = np.array([x, y]) / area
    covariance = np.array([[xx, xy], [xy, yy]]) / area - np.outer(center, center)
    values, axes = np.linalg.eigh(covariance)
    angle = None
    if not np.isclose(values[0], values[1]):
        angle = float(np.degrees(np.arctan2(*axes[::-1, 1])) % 180)
    return dict(area_mm2=float(area), centroid_mm=center.tolist(), extents_mm=np.ptp(loops[0], axis=0).tolist(),
                principal_deg=angle, twist_deg=None)


def profile(loop):
    distance = np.r_[0, np.cumsum(np.linalg.norm(np.diff(loop, axis=0), axis=1))]
    sample = np.linspace(0, distance[-1], max(len(loop)-1, 160), endpoint=False)
    points = np.column_stack([np.interp(sample, distance, column) for column in loop.T])
    tangent = np.roll(points, -1, axis=0) - points
    angles = np.arctan2(tangent[:, 1], tangent[:, 0])
    turns = (angles - np.roll(angles, 1) + np.pi) % (2*np.pi) - np.pi
    curvature = turns / (distance[-1] / len(points))
    return points.tolist(), curvature.tolist()


def section(surface, heights, level, origin, axes):
    ids, segments = intersect(surface, heights, level)
    loops = list(components(ids, segments))
    plane = origin + axes[2] * level
    xy = {}
    for i, loop in enumerate(loops):
        loop['metrics'] = None
        if loop['reason']:
            continue
        points = (np.array(loop['raw_mm']) - plane) @ axes[:2].T
        if moments(points)[0] < 1e-9:
            loop['reason'] = 'degenerate loop'
            continue
        xy[i] = points
        loop['profile_mm'], loop['curvature_per_mm'] = profile(points)
        faces = surface.points[surface.faces[loop['face_ids']]]
        normals = np.cross(faces[:, 1]-faces[:, 0], faces[:, 2]-faces[:, 0])
        normals /= np.linalg.norm(normals, axis=1, keepdims=True)
        loop['face_normals'] = normals.tolist()
    parents = {i: [j for j, other in xy.items() if j != i and contains(other, points[0])]
               for i, points in xy.items()}
    for i, points in xy.items():
        loop = loops[i]
        loop['hole'] = len(parents[i]) % 2 == 1
        if loop['hole']:
            continue
        holes = [j for j in xy if i in parents[j] and len(parents[j]) == len(parents[i]) + 1]
        loop['holes'] = holes
        loop['metrics'] = measure([points] + [xy[j] for j in holes])
        if loop['metrics'] is None:
            loop['reason'] = 'invalid enclosed area'
    return dict(offset_mm=float(level), origin_mm=plane.tolist(), components=loops)


def sections(surface, start, stop, origin=(0, 0, 0), normal=(0, 0, 1), step=5, seed=None):
    if not 0 < step <= 5 or stop < start:
        raise ValueError('Expected increasing interval at 5 mm or finer')
    axes = plane_axes(normal)
    origin = np.array(origin, float)
    heights = (surface.points-origin) @ axes[2]
    rows = []
    previous = None
    for level in np.arange(start, stop + step*1e-8, step):
        row = section(surface, heights, level, origin, axes)
        rows.append(row)
        candidates = [i for i, c in enumerate(row['components']) if c['metrics']]
        def encloses(i):
            loop = row['components'][i]
            outer = (np.array(loop['raw_mm']) - origin) @ axes[:2].T
            return contains(outer, seed) and not any(
                contains((np.array(row['components'][j]['raw_mm']) - origin) @ axes[:2].T, seed)
                for j in loop['holes'])

        if seed is not None:
            candidates = [i for i in candidates if encloses(i)]
        row['selected'] = None
        if len(candidates) != 1:
            row['reason'] = 'ambiguous membership' if candidates else 'no closed target'
            previous = None
            continue
        row['selected'] = candidates[0]
        metrics = row['components'][candidates[0]]['metrics']
        angle = metrics['principal_deg']
        if previous is not None and angle is not None:
            metrics['twist_deg'] = (angle - previous + 90) % 180 - 90
        previous = angle
    return dict(node=surface.node, primitive=surface.primitive, axes=axes.tolist(), rows=rows)
