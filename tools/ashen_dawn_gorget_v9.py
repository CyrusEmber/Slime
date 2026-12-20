"""Seat the Morning Wings gorget against the V12 breastplate in background Blender."""
import sys
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ashen_dawn_cuirass_v9 import coords, snapshot, ease

FITTINGS = {'gorget': ('02   Gorget', 'v8', 'v9')}


def shape(group):
    # Measure half the rolled lip from the nape to the front V, then mirror.
    rim = coords(group.objects['Collar fold 2']).reshape(192, 12, 3).mean(1)[:97]*1000
    angles = np.arctan2(abs(rim[:, 0]), rim[:, 1]-1)

    # Smooth the measured offsets in millimetres at every sixth profile ring.
    def field(s, samples):
        t = np.arange(len(samples))
        w = np.exp(-.5*((s[:,None]-t)/.67)**2)
        return w @ samples / w.sum(axis=1)

    for obj in group.objects:
        if obj.name == 'Throat return':
            continue
        a = coords(obj)
        x, y, z = a.astype(float).T*1000
        s = np.interp(np.arctan2(abs(x), y-1), angles, np.arange(97))/6
        h = np.interp(s*6,np.arange(97),rim[:,2])
        blend = 28+18*ease((s-6)/3)
        w = ease((h+3+blend-z)/blend)
        dz = field(s, [8,8,8,8,8,9,10,9,9,15,17,19,18,16,13,9,1])
        dy = field(s, [-11,-10,-8,-5,-2,-2,-2,0,0,1,2,4,5,5,4,2,1])
        dx = field(s, [0,0,-1,-2,-2,-2,-1,0,0,0,-1,-2,-2,-1,0,0,0])
        a[:,0] += .001*np.sign(x)*dx*w
        a[:,1] += .001*dy*ease((h+21-z)/19)
        a[:,2] -= .001*dz*w
        obj.data.vertices.foreach_set('co', a.ravel())
        obj.data.update()
    bpy.context.view_layer.update()


def replace_fitting(scene, key):
    label, parent, version = FITTINGS[key]
    group = bpy.data.collections[label]
    assert group['source_version'] == f'ashen_dawn/{key}/{parent}'
    path, fingerprint = snapshot(key, version)
    for obj in list(group.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.collections.remove(group)
    with bpy.data.libraries.load(str(path), link=False) as (_, dst):
        dst.collections = [label]
    group = dst.collections[0]
    scene.collection.children.link(group)
    group['source_version'] = scene[key] = f'ashen_dawn/{key}/{version}'
    group['source_sha256'] = fingerprint


def build(part, parent, dest):
    if not bpy.app.background or dest.exists() or dest.suffix != '.blend':
        raise ValueError('Expected fresh background output')
    if part in FITTINGS:
        assert parent == FITTINGS[part][1]
    else:
        assert parent == {'whole': 'v12', 'assembly': 'v13'}[part]
    bpy.ops.wm.open_mainfile(filepath=str(snapshot(part, parent)[0]), load_ui=False, use_scripts=False)
    scene = bpy.context.scene
    if part in FITTINGS:
        shape(bpy.data.collections[FITTINGS[part][0]])
    else:
        for key in FITTINGS:
            replace_fitting(scene, key)
    scene['shape_parent'] = f'ashen_dawn/{part}/{parent}'
    scene['review'] = 'Morning Wings B | V14 fitted gorget | pending'
    bpy.data.orphans_purge(do_recursive=True)
    bpy.context.view_layer.update()
    for key, (label, _, _) in FITTINGS.items():
        if label not in bpy.data.collections:
            continue
        points = np.concatenate([coords(o) for o in bpy.data.collections[label].objects])*1000
        width, depth, height = np.ptp(points, axis=0)
        print(key, width, depth, height)
        assert 168 < width < 169 and 96 < height < 97
    bpy.ops.wm.save_as_mainfile(filepath=str(dest), compress=True)


if __name__ == '__main__':
    key, base, target = sys.argv[sys.argv.index('--')+1:][:3]
    build(key, base, Path(target))
