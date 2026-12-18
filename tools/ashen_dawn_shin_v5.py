"""Build the left greave candidate in background Blender from the v4 file."""
import json
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ashen_dawn_shin as shin
from model_records import Revision, digest

armor = shin.g
base = shin.root / 'production/models/ashen_dawn'
parent = Revision.read(shin.root, base / 'parts/greave_l/history/v4')
profile = base.parents[1] / '.local/ashen_dawn/spatial' / parent.baseline / 'greave_l_world_638174fee83f97906251.json'
original = shin.patch


def sections():
    samples = []
    for row in json.loads(profile.read_text())['rows']:
        level = row['offset_mm']
        if 170 <= level <= 460:
            points = np.array(row['components'][0]['raw_mm'])[:, :2]
            center = (points.max(0) + points.min(0)) / 2
            delta = points - center
            angles = np.arctan2(delta[:, 0], -delta[:, 1])
            radii = np.interp(np.arange(360) * np.pi / 180, angles,
                              np.linalg.norm(delta, axis=1), period=2*np.pi)
            samples.append([level, *center, *radii])
    table = np.array(samples)
    assert np.all(np.diff(table[:, 0]) == 5)
    for repeat in range(18):
        table[1:-1, 1:] = (table[:-2, 1:] + 2*table[1:-1, 1:] + table[2:, 1:]) / 4
        radii = table[:, 3:]
        radii[:] = (np.roll(radii, 3, 1) + 2*radii + np.roll(radii, -3, 1)) / 4
    return table


def smooth(value):
    weight = np.clip(value, 0, 1)
    return weight**2 * (3 - 2*weight)


def fold(distance):
    return 2.25*np.exp(-((distance-4)/8)**2) - .85*np.exp(-((distance+3)/5)**2)


def surface(part, lateral, height):
    points = original(part, lateral, height)
    if part == 'Calf':
        return points
    level = 1545 - height
    index = np.clip((level-170)/5, 0, len(table)-1.001)
    lower = index.astype(int)
    fraction = index - lower
    center = table[lower, 1:3]*(1-fraction[..., None]) + table[lower+1, 1:3]*fraction[..., None]
    delta = points[..., :2] - center*[1, -1]
    angle = np.degrees(np.arctan2(delta[..., 0], delta[..., 1])) % 360
    column = angle.astype(int)
    def radius(row):
        return (table[row, 3+column]*(1-(angle-column))
                + table[row, 3+(column+1)%360]*(angle-column))
    measured = radius(lower)*(1-fraction) + radius(lower+1)*fraction
    adjustment = .26*(measured - np.linalg.norm(delta, axis=-1))
    adjustment *= smooth((level-170)/65)*smooth((455-level)/70)*smooth((1-np.abs(lateral))/.52)
    across = np.abs(lateral)
    relief = np.zeros_like(height)
    if part == 'Shin':
        relief += 2.5*np.exp(-(across/.26)**2)
        for start, end, bottom in front:
            progress = (height-start)/(end-start)
            line = bottom + (.97-bottom)*(1-np.clip(progress, 0, 1))**2
            relief += fold((across-line)*46)*smooth(progress*6)*smooth((1-progress)*4)
    elif part in ('Outer', 'Inner'):
        for start, end, bottom in side:
            progress = (height-start)/(end-start)
            line = bottom + (.94-bottom)*(1-np.clip(progress, 0, 1))**2
            relief += fold((lateral-line)*73)*smooth(progress*7)*smooth((1-progress)*4)
        relief *= smooth(lateral*4)
    relief *= smooth((1-across)*4)*smooth((height-1085)/28)*smooth((1395-height)/45)
    clearance = smooth((.81-across)/.36) if part == 'Shin' else smooth((lateral-.12)/.24)
    points[..., :2] += armor.unit(delta)*((adjustment+relief)*clearance)[..., None]
    return points


def leaf(part, sign, track, width):
    start, end, bottom = track
    outer = .97 if part == 'Shin' else .94
    controls = [(sign*value, start+(end-start)*step/3)
                for step, value in enumerate((outer, bottom+(outer-bottom)/3, bottom, bottom))]
    shin.ornament(part, controls, width, 1.05)


def build():
    assert bpy.app.background
    assert digest(Path(bpy.data.filepath)) == parent.cameras[0].settings['composition']
    group = bpy.data.collections['11 | Ashen Dawn - Greave plates.L']
    for obj in list(group.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    armor.group = group
    armor.bpy, armor.bmesh, armor.Vector, armor.BVHTree = bpy, bmesh, Vector, BVHTree
    shin.steel, shin.gold = [bpy.data.materials[key] for key in ('Pearl silver', 'Dawn gold')]
    armor.gold = shin.gold
    shin.keys = shin.fit()
    shin.patch = surface
    shin.trees, shin.owners = {}, {}
    for part in ('Shin', 'Calf', 'Inner', 'Outer'):
        shin.trees[part] = armor.tree(shin.plate(part), True)
    shin.ornament('Shin', [(0,1095),(0,1160),(0,1300),(0,1381)], 2.8, 1.65, False)
    shin.ornament('Calf', [(0,1076),(0,1110),(0,1300),(0,1388)], 3.7, 1.1, False)
    for sign, part in [(-1,'Inner'), (1,'Outer')]:
        for track in front:
            leaf('Shin', sign, track, 2.45)
        for track in side:
            leaf(part, 1, track, 2.7)
    checked = {}
    for name, tree in shin.trees.items():
        for other, previous in checked.items():
            if other != shin.owners.get(name):
                assert not tree.overlap(previous), (name, other)
        checked[name] = tree
    print('Validated meshes', len(checked))
    target = base.parents[1] / '.local/ashen_dawn/build/ashen_dawn_05'
    target.mkdir(exist_ok=True)
    assert not (target/'version.json').exists()
    bpy.ops.wm.save_as_mainfile(filepath=str(target/'Ashen Dawn - Shin.L.blend'), compress=True)


front = [(1096,1220,.105), (1138,1310,.26), (1194,1388,.54)]
side = [(1084,1190,.27), (1133,1260,.29), (1184,1352,.33), (1240,1400,.59)]
table = sections()
build()
