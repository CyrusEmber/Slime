"""Reseat the Morning Wings abdominal and lumbar plates in two overlapping tiers."""
import sys
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ashen_dawn_cuirass_v9 import CHEST, coords, snapshot

FITTINGS = {'cuirass': (CHEST, 'v13', 'v14')}


def shape(group):
    for prefix in ('Abdominal lame ', 'Lumbar lame '):
        # Use the middle tier as a guide for both overlapping surfaces.
        # The top mounting ring and the bottom belt seat stay fixed.
        for old, amount in [('1', .59), ('3', .41)]:
            for obj in list(group.objects):
                if not obj.name.startswith(prefix+old):
                    continue
                suffix = obj.name[len(prefix)+1:]
                source = group.objects[prefix+'2'+suffix]
                a, b = coords(obj), coords(source)
                # Corresponding profile rings use the same parameter as their plate.
                if not suffix:
                    v = np.tile(np.repeat(np.linspace(0,1,51),193),2)
                elif 'return' in suffix:
                    steps = np.linspace(.105,.902,52)
                    v = np.r_[np.repeat(steps,12),steps[[0,-1]]]
                elif 'pivot' in suffix:
                    v = .57 if prefix.startswith('A') else .65
                else:
                    v = 1.
                w = amount*(v if old=='1' else 1-v)
                a += np.asarray(w).reshape(-1,1)*(b-a)
                obj.data.vertices.foreach_set('co',a.ravel())
                obj.data.update()
        for obj in list(group.objects):
            if obj.name.startswith(prefix+'2'):
                bpy.data.objects.remove(obj,do_unlink=True)
        for obj in group.objects:
            if obj.name.startswith(prefix+'3'):
                obj.name = obj.name.replace(prefix+'3',prefix+'2')
                if obj.get('seat'):
                    obj['seat'] = prefix+'2'
    for obj in group.objects:
        if 'lame' not in obj.name and 'gusset' not in obj.name:
            continue
        a = coords(obj)
        # Restore the V15 waistline without touching the belt.
        tuck = np.exp(-((a[:, 2]*1000-1033)/16)**2)
        foot = np.clip((a[:, 2]*1000-1017)/12, 0, 1)
        tuck *= foot*foot*(3-2*foot)
        a[:, 0] *= 1-.039*tuck
        a[:, 2] -= .004*tuck*np.clip((abs(a[:, 0])-.04)/.035, 0, 1)
        obj.data.vertices.foreach_set('co',a.ravel())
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
        assert parent == {'whole': 'v14', 'assembly': 'v15'}[part]
    bpy.ops.wm.open_mainfile(filepath=str(snapshot(part, parent)[0]), load_ui=False, use_scripts=False)
    scene = bpy.context.scene
    if part in FITTINGS:
        shape(bpy.data.collections[FITTINGS[part][0]])
    else:
        for key in FITTINGS:
            replace_fitting(scene, key)
    scene['shape_parent'] = f'ashen_dawn/{part}/{parent}'
    scene['review'] = 'Morning Wings B | V16 two waist tiers | pending'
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
                assert np.all((steps > 33) & (steps < 43))
    bpy.ops.wm.save_as_mainfile(filepath=str(dest), compress=True)


if __name__ == '__main__':
    key, base, target = sys.argv[sys.argv.index('--')+1:][:3]
    build(key, base, Path(target))
