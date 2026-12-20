"""Inspect a pinned Ashen Dawn composition in background Blender."""
import json
import sys
from math import radians
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree


def geometry(objects, pose):
    points, faces = [], []
    for obj in objects:
        mesh = obj.data
        mesh.calc_loop_triangles()
        matrix = pose @ obj.matrix_world
        start = len(points)
        points.extend(matrix @ vertex.co for vertex in mesh.vertices)
        faces.extend(tuple(start+i for i in t.vertices) for t in mesh.loop_triangles)
    return BVHTree.FromPolygons(points, faces, all_triangles=True), points


def interface(first, second):
    a, vertices = first
    b, others = second
    hits = len(a.overlap(b))
    distance = 0 if hits else min(min(b.find_nearest(v)[3] for v in vertices),
                                  min(a.find_nearest(v)[3] for v in others)) * 1000
    return dict(intersections=hits, sampled_gap_mm=distance)


args = sys.argv[sys.argv.index('--')+1:]
folder = Path(args[0])
config = json.loads((folder / 'composition.json').read_text(encoding='utf-8'))
root = Path(__file__).resolve().parents[1]
bpy.ops.wm.open_mainfile(filepath=str(root / config['leg']), load_ui=False, use_scripts=False)
scene = bpy.context.scene
old = bpy.data.collections['09 | Ashen Dawn - Greave.L']
original = bpy.data.objects['Ashen | Greave.L']
# Only V2 uses the greave built into the original leg scene.
if config['version'] != 'v2':
    for obj in old.objects:
        if 'insert' not in obj.name:
            obj.hide_render = True
    with bpy.data.libraries.load(str(root / config['greave'])) as (src, dst):
        dst.collections = ['11 | Ashen Dawn - Greave plates.L']
    plates = dst.collections[0]
    scene.collection.children.link(plates)
else:
    plates = old
bpy.context.view_layer.update()
shin = [obj for obj in plates.objects if 'insert' not in obj.name]
boot = list(bpy.data.collections['05 | Sabaton.L'].objects)
leg = list(bpy.data.collections['10 | Ashen Dawn - Cuisse and knee.L'].objects)
cap = bpy.data.objects['Ashen | Poleyn.L']
lame = bpy.data.objects['Ashen | Lower lame.L']
thigh = [o for o in leg if o not in (cap, lame)]
identity = Matrix.Identity(4)
fixed = geometry(thigh, identity)
pivot = Matrix.Translation(Vector(original['estimated_knee_m']))
measurements = {}
for joint in ('knee', 'ankle'):
    measured = np.array(original['estimated_'+joint+'_m'])*1000
    expected = np.array(config['anchors'][joint+'_l']['center_mm'])
    measurements[joint] = dict(offset_mm=(measured-expected).tolist(), state=config['anchors'][joint+'_l']['state'])
poses = []
for angle in config['poses']:
    def bend(fraction):
        return pivot @ Matrix.Rotation(radians(angle*fraction), 4, 'X') @ pivot.inverted()
    knee = geometry([cap], bend(.5))
    lower = geometry([lame], bend(.75))
    moving = geometry(shin, bend(1))
    checks = {'cap_lame': interface(knee, lower), 'knee_shin': interface(knee, moving),
              'lame_shin': interface(lower, moving), 'thigh_shin': interface(fixed, moving),
              'thigh_cap': interface(fixed, knee), 'thigh_lame': interface(fixed, lower)}
    if not angle:
        checks['boot_shin'] = interface(geometry(boot, identity), moving)
    poses.append(dict(angle=angle, checks=checks))
check = dict(joints=measurements, static=poses[0], motion=poses[1:],
             untested=['independent ankle motion', 'soft inserts', 'trim curves'],
             clearance='minimum sampled vertex-to-triangle distance, unsigned')
(folder / 'checks.json').write_text(json.dumps(check, indent=2), encoding='utf-8')
for view in config['views']:
    scene.camera = bpy.data.objects[view]
    scene.render.filepath = str(folder / (view+'.png'))
    bpy.ops.render.render(write_still=True)
