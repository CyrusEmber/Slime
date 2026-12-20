"""Morning Wings V11. Run in background Blender with part, parent and new output path."""
import sys
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ashen_dawn_cuirass_v9 import CHEST, coords, ease, snapshot


def shape(group):
    for obj in group.objects:
        if obj.name == 'Recessed doublet':
            a = coords(obj)
            x, y, z = a.astype(float).T*1000
            a[:, 0] *= 1-.04*ease((abs(x)-57)/31)*np.exp(-((z-1153)/31)**2)
            obj.data.vertices.foreach_set('co', a.ravel())
            obj.data.update()
            continue
        if not obj.name.startswith(('Breast ', 'Back ')):
            continue
        a = coords(obj)
        x, y, z = a.astype(float).T*1000
        r = abs(x)
        # Lift only the lower arc and taper the hem offset to zero at the V.
        side = ease((r-44)/40)
        span = np.exp(-((y-6)/52)**2)
        t = ease((z-1108+.72*(r-93))/24)
        lift = 22*t*ease((1204-z)/80)
        drop = 11*(1-t)*ease((z-1050)/40)
        a[:, 2] += .001*side*(lift-drop)*span
        inset = ease((z-1116)/24)*ease((1200-z)/53)
        a[:, 0] -= .001*np.sign(x)*side*inset*10.6*np.exp(-((y-17)/40)**2)
        ramp = np.exp(-((y+35)/24)**2-((z-1121)/21)**2)
        a[:, 0] += .001*np.sign(x)*side*11*ramp
        if 'side pin' in obj.name:
            # Translate the fastener rigidly to avoid stretching its dome.
            a = coords(obj)
            a[:, 0] += .0039*np.sign(x)
            a[:, 2] -= .0065
        obj.data.vertices.foreach_set('co', a.ravel())
        obj.data.update()
    bpy.context.view_layer.update()


def build(part, parent, dest):
    if not bpy.app.background or dest.exists() or dest.suffix != '.blend':
        raise ValueError('Expected new background output')
    assert {'cuirass':'v10', 'assembly':'v10', 'whole':'v9'}[part] == parent
    bpy.ops.wm.open_mainfile(filepath=str(snapshot(part, parent)[0]), load_ui=False, use_scripts=False)
    scene = bpy.context.scene
    group = bpy.data.collections[CHEST]
    before = {o.name: coords(o) for o in group.objects}
    if part == 'cuirass':
        shape(group)
    else:
        path, fingerprint = snapshot('cuirass', 'v11')
        assert group['source_version'] == 'ashen_dawn/cuirass/v10'
        for o in list(group.objects):
            bpy.data.objects.remove(o, do_unlink=True)
        bpy.data.collections.remove(group)
        with bpy.data.libraries.load(str(path), link=False) as (_, dst):
            dst.collections = [CHEST]
        group = dst.collections[0]
        scene.collection.children.link(group)
        group['source_version'] = scene['cuirass'] = 'ashen_dawn/cuirass/v11'
        group['source_sha256'] = fingerprint
    scene['review'] = 'Morning Wings | B | longer underarm transition | rest | pending'
    scene['shape_parent'] = f'ashen_dawn/{part}/{parent}'
    bpy.data.orphans_purge(do_recursive=True)
    bpy.context.view_layer.update()
    after = {o.name: coords(o) for o in group.objects}
    assert len(after) == 65 and before.keys() == after.keys()
    for name in after:
        if 'collar' in name or 'lame' in name:
            assert np.array_equal(before[name], after[name])
    for hand in 'LR':
        key = 'Breast arm return.'+hand
        gap = after[key][:, 2].min()-after['Breast rim'][:, 2].max()
        assert .044 < gap < .047
        print(hand, 'side height mm', gap*1000)
    for region in (before, after):
        print('width mm', np.ptp(np.concatenate(list(region.values()))[:, 0])*1000)
    assert abs(np.ptp(np.concatenate(list(after.values()))[:, 0]) -
               np.ptp(np.concatenate(list(before.values()))[:, 0])) < .0005
    assert after['Breast rim'][:, 2].min() == before['Breast rim'][:, 2].min()
    bpy.ops.wm.save_as_mainfile(filepath=str(dest), compress=True)


if __name__ == '__main__':
    key, base, target = sys.argv[sys.argv.index('--')+1:][:3]
    build(key, base, Path(target))
