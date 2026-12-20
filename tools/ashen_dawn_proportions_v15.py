"""Lower the Morning Wings waist and re-arc the right pauldron in background Blender."""
import sys
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ashen_dawn_cuirass_v9 import CHEST, coords, snapshot, ease

FITTINGS = {
    'cuirass': (CHEST, 'v12', 'v13'),
    'shoulder_r': ('04   Pauldron.R', 'v6', 'v7'),
}


def shape(group):
    for obj in group.objects:
        a = coords(obj)
        x, y, z = a.astype(float).T*1000
        r = abs(x)
        if group.name.startswith('03'):
            # Follow the chevron to hold the bottom seat and the gorget fixed.
            seam = z-.72*r-35*ease((y-15)/39)
            side = ease((r-48)/30)
            waist = ease((seam-937)/105)*(1-side)+side*ease((z-1010)/56)
            chest = ease((1240-z)/65)
            a[:, 2] -= .001*waist*chest*(23+4*ease((1150-z)/80))
            h = a[:, 2]*1000
            a[:, 0] *= 1-.014*np.exp(-((h-1032)/15)**2)*side*ease((h-1018)/11)
        else:
            # Bend the two tips independently, clearing the breast under the cup.
            horn = ease((z-1295)/90)*ease((172-r)/32)
            crest = ease((z-1330)/120)*ease((r-145)/36)
            a[:, 2] -= .001*(15+5*horn-3*crest)
            a[:, 0] += .001*(horn*(10-19*ease((z-1352)/36))-8*crest-5*ease((r-165)/59))
            seat = ease((168-r)/43)*ease((-y-20)/32)*ease((1290-z)/65)
            a[:, 0] -= .011*seat*ease((r-73)/30)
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
        assert parent == {'whole': 'v13', 'assembly': 'v14'}[part]
    bpy.ops.wm.open_mainfile(filepath=str(snapshot(part, parent)[0]), load_ui=False, use_scripts=False)
    scene = bpy.context.scene
    if part in FITTINGS:
        shape(bpy.data.collections[FITTINGS[part][0]])
    else:
        for key in FITTINGS:
            replace_fitting(scene, key)
    scene['shape_parent'] = f'ashen_dawn/{part}/{parent}'
    scene['review'] = 'Morning Wings B | V15 proportions | pending'
    bpy.data.orphans_purge(do_recursive=True)
    bpy.context.view_layer.update()
    for key, (label, _, _) in FITTINGS.items():
        if label not in bpy.data.collections:
            continue
        points = np.concatenate([coords(o) for o in bpy.data.collections[label].objects])*1000
        width, depth, height = np.ptp(points, axis=0)
        print(key, width, depth, height)
        if key == 'cuirass':
            plate = coords(bpy.data.objects['Breast plate'])*1000
            hem = coords(bpy.data.objects['Breast rim'])*1000
            assert 260 < width < 262
            assert 1144 < plate[plate[:, 1].argmin(), 2] < 1146
            assert 1010 < hem[:, 2].min() < 1012
            assert 932 < points[:, 2].min() < 933
            widths = [(np.ptp(points[abs(points[:, 2]-z)<2, 0]), z) for z in range(1010, 1110)]
            waist, level = min(widths)
            print('Waist width and elevation (mm)', waist, level)
            assert 1028 <= level <= 1033
        else:
            crescent = coords(bpy.data.objects['Crescent.R'])*1000
            assert 1455 < crescent[:, 2].max() < 1457
            assert 1366 < crescent[crescent[:, 0] > -152, 2].max() < 1368
    bpy.ops.wm.save_as_mainfile(filepath=str(dest), compress=True)


if __name__ == '__main__':
    key, base, target = sys.argv[sys.argv.index('--')+1:][:3]
    build(key, base, Path(target))
