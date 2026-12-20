"""Fit the Morning Wings collar and breast to sheet B in background Blender."""
import sys
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ashen_dawn_cuirass_v9 import CHEST, coords, snapshot, ease

FITTINGS = {'cuirass': (CHEST, 'v9', 'v10'), 'gorget': ('02   Gorget', 'v5', 'v6')}


def shape(group):
    for obj in group.objects:
        a = coords(obj)
        x, y, z = a.astype(float).T*1000
        r = abs(x)
        # One continuous field for both shells, rolled edges, lining and inlays.
        neck = ease((z-1200)/55)*ease((108-r)/32)
        front = ease((-y+5)/46)
        lower = ease((1170-z)/140)
        flare = np.exp(-((z-1164)/57)**2)*ease((r-42)/55)
        a[:, 0] *= 1-(.056+.045*ease((r-45)/26))*neck-.108*flare*front-.041*lower*ease((z-1030)/32)
        # Extend the central V while keeping the last lame seated above the fauld.
        hem = ease((z-1020+38*front*ease((90-r)/38))/59)
        a[:, 2] += .003*neck-.009*lower*hem
        # Spread the V8 projection along the diagonal breaks in sheet B.
        roll = ease(np.minimum((z-1118)/47, (1234-z)/51))
        broad = np.exp(-((z-1164)/78)**2)
        slope = np.exp(-((z-1128-.63*r)/41)**2)
        apron = np.exp(-((z-1107-.77*r)/46)**2-(r/75)**2)
        a[:, 1] -= .001*ease((-y-12)/58)*(5*broad+3*slope+7*apron+.048*y*roll)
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
        assert parent == {'whole': 'v8', 'assembly': 'v9'}[part]
    bpy.ops.wm.open_mainfile(filepath=str(snapshot(part, parent)[0]), load_ui=False, use_scripts=False)
    scene = bpy.context.scene
    if part in FITTINGS:
        shape(bpy.data.collections[FITTINGS[part][0]])
    else:
        for key in FITTINGS:
            replace_fitting(scene, key)
    scene['shape_parent'] = f'ashen_dawn/{part}/{parent}'
    scene['review'] = 'Morning Wings B | V10 proportions | pending'
    bpy.data.orphans_purge(do_recursive=True)
    bpy.context.view_layer.update()
    for key, (label, _, _) in FITTINGS.items():
        if label not in bpy.data.collections:
            continue
        points = np.concatenate([coords(o) for o in bpy.data.collections[label].objects])*1000
        width, depth, height = np.ptp(points, axis=0)
        print(key, width, depth, height)
        if key == 'cuirass':
            lip = np.ptp(coords(bpy.data.objects['Breast collar lip'])[:, 0])*1000
            assert .39 < lip/width < .42 and 1.55 < height/width < 1.72
            assert np.ptp(coords(bpy.data.objects['Breast plate'])[:, 2])*1000 > 256
        else:
            assert 150 < width < 157
    bpy.ops.wm.save_as_mainfile(filepath=str(dest), compress=True)


if __name__ == '__main__':
    key, base, target = sys.argv[sys.argv.index('--')+1:][:3]
    build(key, base, Path(target))
