"""Validate a saved Ashen Dawn study in background Blender. No scene edits."""
from itertools import combinations
from math import cos, radians, sin

import bmesh
import bpy
import numpy as np
from mathutils.bvhtree import BVHTree


class Mesh:
    """World-position triangles in millimetres, including the rims and fasteners."""

    def __init__(self, obj):
        m = obj.data
        m.calc_loop_triangles()
        vertices = np.empty((len(m.vertices), 3), np.float32)
        m.vertices.foreach_get('co', vertices.ravel())
        mat = np.array(obj.matrix_world)
        self.xyz = (vertices @ mat[:3, :3].T + mat[:3, 3])*1000
        triangles = np.empty((len(m.loop_triangles), 3), np.int32)
        m.loop_triangles.foreach_get('vertices', triangles.ravel())
        self.indices = triangles
        self.obj = obj
        self.box = bounds(self.xyz)
        self.tree = BVHTree.FromPolygons(self.xyz.tolist(), triangles.tolist(), all_triangles=True)


def bounds(p):
    return p.min(axis=0), p.max(axis=0)


def apart(a, b):
    return np.any(a[1] < b[0]) or np.any(b[1] < a[0])


def gusset_motion(lining, groups, pivot, step):
    """Approximate cloth by bending rings between the thigh lip and shin seat."""
    x, y, z = (lining.xyz-pivot).T
    t = np.clip((1545-lining.xyz[:, 2]-940)/166, 0, 1)
    weight = t*t*(3-2*t)
    faces = lining.indices.tolist()
    for angle in range(step, 91, step):
        for rate, plates in groups.items():
            a = np.radians(angle*(weight-rate))
            co, si = np.cos(a), np.sin(a)
            p = np.column_stack((x, y*co-z*si, z*co+y*si))+pivot
            box = bounds(p)
            tree = BVHTree.FromPolygons(p.tolist(), faces, all_triangles=True)
            if rate == 0:
                self_crossing(lining, tree)
            for m in plates:
                if not apart(box, m.box) and tree.overlap(m.tree):
                    raise ValueError(f'{angle} degrees: {lining.obj.name} hits {m.obj.name}')


def self_crossing(mesh, tree):
    tri = mesh.indices
    for i, j in tree.overlap(tree):
        if i < j and set(tri[i]).isdisjoint(tri[j]):
            raise ValueError(f'Self-crossing in {mesh.obj.name} at triangles {i} and {j}')


def knee_motion(meshes, step=1):
    """Move rigid thigh, patella, lower lame and shin around the leg_l pivot.

    Test in the fixed frame of the larger group. Evaluate the cloth
    separately with an approximate bend. This does not validate a game rig.
    """
    for side in ('.L', '.R'):
        groups = {i: [] for i in (0, .5, .75, 1)}
        for m in meshes:
            o = m.obj
            if not o.name.endswith(side) or o['role'] == 'lining':
                continue
            name = o.users_collection[0].name
            if 'Cuisse' in name:
                groups[0].append(m)
            elif 'Knee' in name:
                groups[.75 if 'Lame' in o.get('seat', o.name) else .5].append(m)
            elif 'Greave' in name:
                groups[1].append(m)
        if not all(groups.values()):
            raise ValueError('Incomplete knee assembly ' + side)
        pivot = np.array([97.0788 if side == '.L' else -97.0788, -21.7716, 530])
        lining = next(m for m in meshes if m.obj.name == 'Knee gusset'+side)
        gusset_motion(lining, groups, pivot, step)
        for rate, fixed in combinations(groups, 2):
            if sum(len(m.xyz) for m in groups[rate]) > sum(len(m.xyz) for m in groups[fixed]):
                rate, fixed = fixed, rate
            for m in groups[rate]:
                local = m.xyz-pivot
                faces = m.indices.tolist()
                for angle in range(step, 91, step):
                    a = radians(angle*(rate-fixed))
                    co, si = cos(a), sin(a)
                    p = local @ [[1, 0, 0], [0, co, si], [0, -si, co]] + pivot
                    box = bounds(p)
                    tree = None
                    for other in groups[fixed]:
                        if apart(box, other.box):
                            continue
                        if tree is None:
                            tree = BVHTree.FromPolygons(p.tolist(), faces, all_triangles=True)
                        if tree.overlap(other.tree):
                            raise ValueError(f'{angle} degrees: {m.obj.name} hits {other.obj.name}')
        print(f'Checked knee{side} at 0 to 90 degrees in steps of {step}', flush=True)


def topology(mesh):
    o = mesh.obj
    bm = bmesh.new()
    bm.from_mesh(o.data)
    try:
        if any(not e.is_manifold or not e.is_contiguous for e in bm.edges):
            raise ValueError('Open edge or flipped face in ' + o.name)
        if bm.calc_volume(signed=True) <= 0:
            raise ValueError('Non-positive volume in ' + o.name)
    finally:
        bm.free()
    self_crossing(mesh, mesh.tree)


def attachments(mount, plate, fine):
    hits = plate.tree.overlap(mount.tree)
    if not hits:
        raise ValueError('Loose ornament ' + mount.obj.name)
    if mount.obj['role'] != 'inlay':
        return 0
    # Each swept strip between two successive profile rings must touch the plate.
    # Loop strips have no caps. Open strokes have two extra cap centres.
    stride = 12 if fine else 8
    rings, cap = divmod(len(mount.xyz), stride)
    if cap not in (0, 2):
        raise ValueError('Unexpected profile on ' + mount.obj.name)
    segments = rings-int(cap != 0)
    covered = {j//(2*stride) for _, j in hits}
    missing = set(range(segments))-covered
    if missing:
        raise ValueError(f'{mount.obj.name} detached at segment {min(missing)}')
    return segments


def mirror_match(left, right):
    """Keep indexed mirrors strict. Swept rings may start at different vertices."""
    p = left.xyz*[-1, 1, 1]
    q = right.xyz
    if p.shape != q.shape:
        return False
    if np.allclose(p, q, atol=.0002, rtol=0):
        return True
    # A generated ring on the opposite surface reverses its angular order.
    # For reindexed meshes require exact coordinates, a bijection and the
    # same oriented polygons after accounting for the reflection.
    by_point = {tuple(x): i for i, x in enumerate(q)}
    if len(by_point) != len(p):
        return False
    remap = [by_point.get(tuple(x), -1) for x in p]
    if -1 in remap or len(set(remap)) != len(q):
        return False

    def start_at_minimum(loop):
        i = loop.index(min(loop))
        return loop[i:]+loop[:i]

    reflected = sorted(start_at_minimum(tuple(remap[i] for i in reversed(face.vertices[:])))
                       for face in left.obj.data.polygons)
    target = sorted(start_at_minimum(tuple(face.vertices)) for face in right.obj.data.polygons)
    return reflected == target


def check(scene):
    bpy.context.view_layer.update()
    fine = scene['armor_study'] == 2
    meshes = {o.name: Mesh(o) for o in scene.objects if o.type == 'MESH'}
    groups = {m.obj.users_collection[0].name for m in meshes.values()}
    couters = {'14   Couter.L', '14   Couter.R'} if scene.get('couter_pass') else set()
    if not couters <= groups or len(groups - couters) != 22:
        raise ValueError(f'Expected 22 armor regions and {len(couters)} couters, found {len(groups)} groups')
    n_seated = n_segments = 0
    for name, m in meshes.items():
        topology(m)
        if m.obj.get('seat'):
            n_segments += attachments(m, meshes[m.obj['seat']], fine)
            n_seated += 1
        if name.endswith('.L') and 'Pauldron' not in m.obj.users_collection[0].name:
            other = meshes[name[:-2]+'.R']
            if not mirror_match(m, other):
                raise ValueError('Mirror mismatch at ' + name)
    for a, b in combinations(meshes.values(), 2):
        if apart(a.box, b.box):
            continue
        if a.obj.get('seat') == b.obj.name or b.obj.get('seat') == a.obj.name:
            continue
        if a.tree.overlap(b.tree):
            raise ValueError(f'{a.obj.name} hits {b.obj.name}')
    result = dict(study=scene['armor_study'], regions=len(groups), meshes=len(meshes),
                  triangles=sum(len(m.indices) for m in meshes.values()),
                  attachments=n_seated, seated_segments=n_segments,
                  knee_degrees=[0, 90], step_degrees=1, sides=['L', 'R'],
                  gusset='approximate bend of rings, no skinning or engine simulation')
    print('Static checks passed', result, flush=True)
    knee_motion(meshes.values())
    return result


if __name__ == '__main__':
    check(bpy.context.scene)
