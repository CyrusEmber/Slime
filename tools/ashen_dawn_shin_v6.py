"""Run with background Blender on the pinned v5 left greave."""
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ashen_dawn_greave as armor
from model_records import Revision, digest

root = Path(__file__).resolve().parents[1]
base = root / 'production/models/ashen_dawn'
parent = Revision.read(root, base / 'parts/greave_l/history/v5')
assert bpy.app.background and digest(Path(bpy.data.filepath)) == parent.cameras[0].settings['composition']
armor.Vector, armor.BVHTree = Vector, BVHTree
group = bpy.data.collections['11 | Ashen Dawn - Greave plates.L']


def ease(value):
    weight = np.clip(value, 0, 1)
    return weight**2 * (3 - 2*weight)


def reform(points):
    lateral, depth, height = points.T.copy()
    outside = lateral > 101
    spread = np.where(outside, lateral-103, 103-lateral)
    reach = ease((height-424)/66) * ease((spread-5)/np.where(outside, 36, 56))
    reach *= ease((27-depth)/52)
    sweep = ease((depth+52)/28)
    lift = reach * (.16+.84*sweep**2)
    points[:, 0] += np.where(outside, 8, -5)*reach*sweep**2
    points[:, 1] += np.where(outside, 25, 21)*reach*sweep
    points[:, 2] += np.where(outside, 38, 20)*lift


trees = {}
for obj in group.objects:
    coords = np.array([vertex.co for vertex in obj.data.vertices])*1000
    reform(coords)
    obj.data.vertices.foreach_set('co', (coords*.001).astype('f').ravel())
    obj.data.update()
    if 'relief' not in obj.name:
        print(obj.name, coords[coords[:, 2].argmax()].round(2), flush=True)
    tree = armor.tree(obj, True)
    for name, previous in trees.items():
        if obj.name.split(' relief')[0]+'.L' != name:
            assert not tree.overlap(previous), (obj.name, name)
    trees[obj.name] = tree

target = base.parents[1] / '.local/ashen_dawn/build/ashen_dawn_06'
target.mkdir(exist_ok=True)
assert len(trees) == 20
with bpy.data.libraries.load(str(root/'production/.local/ashen_dawn/leg_l/v3/model.blend')) as (source, dest):
    dest.objects = ['Ashen | Poleyn.L', 'Ashen | Lower lame.L', 'Ashen | Greave.L']
    dest.collections = ['10 | Ashen Dawn - Cuisse and knee.L']
cap, lame, original = dest.objects
thigh = [obj for obj in dest.collections[0].objects if obj not in (cap, lame)]
pivot = Matrix.Translation(Vector(original['estimated_knee_m']))
errors = []
for degrees in range(0, 91, 15):
    count = 0
    for plate, ratio in [(cap, -.5), (lame, -.25), *((obj, -1) for obj in thigh)]:
        pose = pivot @ Matrix.Rotation(np.radians(degrees*ratio), 4, 'X') @ pivot.inverted()
        guard = armor.tree(plate, pose=pose)
        for name, tree in trees.items():
            hits = tree.overlap(guard)
            if hits:
                mesh = bpy.data.objects[name].data
                positions = np.array([mesh.loop_triangles[index].center for index, other in hits])*1000
                print(degrees, plate.name, name, len(hits), positions.min(0).round(1), positions.max(0).round(1))
                if plate in thigh and degrees == 90:
                    count += len(hits)
                else:
                    errors.append((degrees, name))
    assert count <= 982, count
assert not errors, 'Knee interference'
for obj in thigh:
    bpy.data.objects.remove(obj, do_unlink=True)
bpy.data.collections.remove(dest.collections[0])
for obj in dest.objects:
    bpy.data.objects.remove(obj, do_unlink=True)
bpy.ops.wm.save_as_mainfile(filepath=str(target/'Ashen Dawn - Shin.L.blend'), compress=True)
