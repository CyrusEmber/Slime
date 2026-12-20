"""Match both waist chevrons to the sweep of the B design."""
import sys
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ashen_dawn_cuirass_v9 import CHEST, coords, snapshot

FITTINGS = {'cuirass': (CHEST, 'v15', 'v16')}


def shape(group):
    def smooth(t):
        t = np.clip(t, 0, 1)
        return t*t*(3-2*t)

    for obj in group.objects:
        if 'lame' not in obj.name and 'gusset' not in obj.name:
            continue
        a = coords(obj)
        x, y, z = a.T*1000
        r = abs(x)
        theta = np.arctan2(r, -y)
        front = smooth((2.05-theta)/.66)
        # Follow the middle chevron around the waist. All distances are in mm.
        mid = 974 + 56*np.sin(theta) + (1-front)*(27-21*np.sin(theta))
        d = z-mid
        band = np.exp(-(d/22)**2)
        lower = smooth((-d-3)/30)
        # Ease the step at the joint and pull the lower flare inward.
        dx = x*(.066*np.exp(-((d-1)/12)**2)-.076*smooth((r-79)/31))
        dx -= x*.046*np.exp(-((d+15)/13)**2)*smooth(r/85)
        dy = -(.055*lower*y)*smooth(r/72)
        dz = (front*5.6+(1-front)*7.2)*smooth(r/83)*band
        dz += lower*(3.7*np.sin(theta*2)**2 + front*(
            6*smooth((theta-.34)/.46) - 5*smooth((theta-.85)/.57)))
        delta = np.column_stack((dx,dy,dz))
        if 'pivot' in obj.name:
            # Mirrored rivets use reversed vertex order. Round the rigid offset in mm.
            delta = delta.mean(axis=0, dtype=np.float64).round(5)
        a += delta*.001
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
        assert parent == {'whole': 'v16', 'assembly': 'v17'}[part]
    bpy.ops.wm.open_mainfile(filepath=str(snapshot(part, parent)[0]), load_ui=False, use_scripts=False)
    scene = bpy.context.scene
    if part in FITTINGS:
        shape(bpy.data.collections[FITTINGS[part][0]])
    else:
        for key in FITTINGS:
            replace_fitting(scene, key)
    scene['shape_parent'] = f'ashen_dawn/{part}/{parent}'
    scene['review'] = 'Morning Wings B | V18 parallel waist chevrons | pending'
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
            assert 1054 <= level <= 1060 and 161 < waist < 164
            assert len(bpy.data.collections[CHEST].objects) == 53
            for prefix, rim in [('Abdominal', 'Breast'), ('Lumbar', 'Back')]:
                edges = [rim+' rim', prefix+' lame 1 roll', prefix+' lame 2 roll']
                steps = -np.diff([coords(bpy.data.objects[n])[:, 2].min()*1000 for n in edges])
                print(prefix, steps)
                assert np.all((steps > 33) & (steps < 41)) and np.ptp(steps) < 1
            # Check parallelism across the visible front, not just the tips.
            heights = []
            for i in (1, 2):
                rim = coords(bpy.data.objects[f'Abdominal lame {i} roll'])*1000
                line = rim[:-2].reshape(193, 12, 3).mean(axis=1)[96:164]
                heights.append(np.interp(np.arange(76), abs(line[:, 0]), line[:, 2]))
            gap = heights[0]-heights[1]
            print('Front trim separation (mm)', gap.min(), gap.max())
            assert gap.min() > 36 and gap.max() < 40 and np.ptp(gap) < 3
    bpy.ops.wm.save_as_mainfile(filepath=str(dest), compress=True)


if __name__ == '__main__':
    key, base, target = sys.argv[sys.argv.index('--')+1:][:3]
    build(key, base, Path(target))
