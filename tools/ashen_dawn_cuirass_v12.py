"""Balance the Morning Wings upper armor against the full figure in background Blender."""
import sys
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ashen_dawn_cuirass_v9 import CHEST, coords, snapshot, ease

FITTINGS = {
    'cuirass': (CHEST, 'v11', 'v12'),
    'gorget': ('02   Gorget', 'v6', 'v7'),
    'shoulder_l': ('04   Pauldron.L', 'v5', 'v6'),
    'shoulder_r': ('04   Pauldron.R', 'v5', 'v6'),
}


def shape(group):
    for obj in group.objects:
        a = coords(obj)
        x, y, z = a.astype(float).T*1000
        r = abs(x)
        # Keep the helmet seat and the waist fixed, lift the shoulder line.
        if group.name.startswith('04'):
            a[:, 0] -= .007*np.sign(x)*ease((r-194)/44)
            a[:, 2] += .011*ease((r-64)/40)
        elif group.name.startswith('02'):
            a[:, 2] += .016*ease((1325-z)/90)
            a[:, 1] += .002*ease((1300-z)/60)*ease((-y-40)/45)
        elif obj.name.startswith(('Breast ', 'Back ')):
            # Taper the added breadth before the sleeve gusset and shoulder cup.
            face = ease((-y-17)/35)
            side = ease((r-22)/70)
            main = ease((z-1080)/85)*ease((1242-z)/57)
            a[:, 0] *= 1+.132*main*face*side
            a[:, 1] -= .004*face*main
            a[:, 2] += .013*ease((z-1110)/100)*ease((1278-z)/85)*ease((-y-12)/55)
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
        assert parent == {'whole': 'v10', 'assembly': 'v11'}[part]
    bpy.ops.wm.open_mainfile(filepath=str(snapshot(part, parent)[0]), load_ui=False, use_scripts=False)
    scene = bpy.context.scene
    if part in FITTINGS:
        shape(bpy.data.collections[FITTINGS[part][0]])
    else:
        for key in FITTINGS:
            replace_fitting(scene, key)
    scene['shape_parent'] = f'ashen_dawn/{part}/{parent}'
    scene['review'] = 'Morning Wings B | V12 proportions | pending'
    bpy.data.orphans_purge(do_recursive=True)
    bpy.context.view_layer.update()
    for key, (label, _, _) in FITTINGS.items():
        if label not in bpy.data.collections:
            continue
        points = np.concatenate([coords(o) for o in bpy.data.collections[label].objects])*1000
        width, depth, height = np.ptp(points, axis=0)
        print(key, width, depth, height)
        if key == 'cuirass':
            assert 260 < width < 262
            hem = coords(bpy.data.objects['Breast rim'])
            assert np.isclose(hem[:, 2].min(), 1.038035, atol=.0001)
        elif key == 'gorget':
            assert 92 < height < 95
    if part in ('whole', 'assembly'):
        shoulders = np.concatenate([coords(o) for k, (label, _, _) in FITTINGS.items()
                                    if k.startswith('shoulder') for o in bpy.data.collections[label].objects])
        chest = np.concatenate([coords(o) for o in bpy.data.collections[CHEST].objects])
        ratio = np.ptp(chest[:, 0])/np.ptp(shoulders[:, 0])
        print('Breast / shoulders', ratio)
        assert .50 < ratio < .51
    bpy.ops.wm.save_as_mainfile(filepath=str(dest), compress=True)


if __name__ == '__main__':
    key, base, target = sys.argv[sys.argv.index('--')+1:][:3]
    build(key, base, Path(target))
