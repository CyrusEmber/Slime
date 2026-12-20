"""Fair the middle edge and equalize exposed heights of the two waist tiers."""
import sys
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ashen_dawn_cuirass_v9 import CHEST, coords, snapshot

FITTINGS = {'cuirass': (CHEST, 'v14', 'v15')}


def shape(group):
    # Measure the middle welt around each half of the waist, in mm.
    profiles = []
    for prefix, sign in [('Abdominal', -1), ('Lumbar', 1)]:
        roll = group.objects[prefix+' lame 1 roll']
        line = coords(roll)[:-2].reshape(193, 12, 3).mean(axis=1)[96:]*1000
        x, y, z = line.T
        x = abs(x)
        theta = np.arctan2(x, -y)
        if sign < 0:
            target = 974 + .55*x + .00045*x*x
            fade = np.clip((y+62)/65, 0, 1)
            target += (1027+.18*y-target)*fade*fade*(3-2*fade)
        else:
            target = 1001 + .56*x - .00255*x*x
        # The returns overlap at the side seam. Leave the join fixed.
        end = np.clip((theta-1.55)/.32 if sign < 0 else (1.98-theta)/.18, 0, 1)
        mask = theta < 1.9 if sign < 0 else theta >= 1.9
        profiles.extend(zip(theta[mask], z[mask], ((target-z)*(1-end*end*(3-2*end)))[mask]))
    angles, heights, offsets = np.array(sorted(profiles)).T
    # Use one smooth displacement for the shell, returns, rivets and lining.
    for obj in group.objects:
        if 'lame' not in obj.name and 'gusset' not in obj.name:
            continue
        a = coords(obj)
        x, y, z = a.T*1000
        angle = np.arctan2(abs(x), -y)
        distance = abs(z-np.interp(angle, angles, heights))
        weight = np.clip((distance-2)/24, 0, 1)
        dz = .001*np.interp(angle, angles, offsets)*(1-weight*weight*(3-2*weight))
        a[:, 2] += dz.mean() if 'pivot' in obj.name else dz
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
        assert parent == {'whole': 'v15', 'assembly': 'v16'}[part]
    bpy.ops.wm.open_mainfile(filepath=str(snapshot(part, parent)[0]), load_ui=False, use_scripts=False)
    scene = bpy.context.scene
    if part in FITTINGS:
        shape(bpy.data.collections[FITTINGS[part][0]])
    else:
        for key in FITTINGS:
            replace_fitting(scene, key)
    scene['shape_parent'] = f'ashen_dawn/{part}/{parent}'
    scene['review'] = 'Morning Wings B | V17 balanced waist tiers | pending'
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
            assert 1031 <= level <= 1035 and 157 < waist < 159
            assert len(bpy.data.collections[CHEST].objects) == 53
            for prefix, rim in [('Abdominal', 'Breast'), ('Lumbar', 'Back')]:
                edges = [rim+' rim', prefix+' lame 1 roll', prefix+' lame 2 roll']
                steps = -np.diff([coords(bpy.data.objects[n])[:, 2].min()*1000 for n in edges])
                print(prefix, steps)
                assert np.all((steps > 33) & (steps < 41)) and np.ptp(steps) < 1
    bpy.ops.wm.save_as_mainfile(filepath=str(dest), compress=True)


if __name__ == '__main__':
    key, base, target = sys.argv[sys.argv.index('--')+1:][:3]
    build(key, base, Path(target))
