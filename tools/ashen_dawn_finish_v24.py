"""Morning Wings V24. Fit 05 materials and a lower-profile right pauldron."""
import json
from pathlib import Path
import sys

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ashen_dawn_check import check
from ashen_dawn_cuirass_v9 import coords, snapshot
from ashen_dawn_finish import MODEL, geometry
from ashen_dawn_finish_v23 import material_state
from ashen_dawn_cuirass_finish import metal

SHOULDER = '04   Pauldron.R'
SEAT_Z = 1.235
SHOULDER_RATIO = .85


def silver(group):
    # Isolated copies keep the V7 pauldron, trims and dark linings intact.
    satin = metal('V24 satin silver', (.325, .28, .255), .61, .50, 36)
    for obj in group.objects:
        slots = obj.data.materials
        for i, m in enumerate(slots):
            if m.name.split('| ')[-1].split('.')[0] in ('Dawn satin silver', 'Satin silver'):
                slots[i] = satin


def seat(group):
    for obj in group.objects:
        assert not obj.parent
        assert np.allclose(np.array(obj.matrix_world), np.eye(4))
        a = coords(obj)
        a[:, 2] = SEAT_Z + SHOULDER_RATIO*(a[:, 2]-SEAT_Z)
        obj.data.vertices.foreach_set('co', a.ravel())
        obj.data.update()
    bpy.context.view_layer.update()


def assemble(scene, sources):
    # Load the individually reviewed parts, including the V8 shoulder, at bind coordinates.
    used = set()
    for old in list(scene.collection.children):
        if 'source_version' not in old:
            continue
        model, key, parent = old['source_version'].split('/')
        name = old.name
        version = sources[key]
        assert model == 'ashen_dawn' and int(version[1:]) == int(parent[1:])+1
        # Older .blend snapshots can be rotated out of latest. Verify the
        # embedded source against its recorded hash, then compare actual meshes.
        record = MODEL/'parts'/key/'history'/parent/'version.json'
        assert old['source_sha256'] == json.loads(record.read_text(encoding='utf8'))['inputs']['blend_sha256']
        path, fingerprint = snapshot(key, version)
        for obj in list(old.objects):
            bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.collections.remove(old)
        with bpy.data.libraries.load(str(path), link=False) as (src, dst):
            dst.collections = [n for n in src.collections if n == name or
                               (key == 'greave_l' and n.endswith('Greave plates.L'))]
        group, = dst.collections
        group.name = name
        scene.collection.children.link(group)
        group['source_version'] = scene[key] = f'ashen_dawn/{key}/{version}'
        group['source_sha256'] = fingerprint
        used.add(key)
    assert used == set(sources)


def build(part, parent, dest, sources):
    if not bpy.app.background or dest.exists() or dest.suffix != '.blend':
        raise ValueError('Expected fresh background output')
    path, _ = snapshot(part, parent)
    bpy.ops.wm.open_mainfile(filepath=str(path), load_ui=False, use_scripts=False)
    scene = bpy.context.scene
    before = geometry()
    shoulder = bpy.data.collections.get(SHOULDER)
    fixed = set(before)
    if shoulder:
        original = {o.name:coords(o) for o in shoulder.objects}
        assert len(original) == 36
        shoulder_finish = material_state(shoulder)
        fixed.difference_update(original)
    if sources:
        assemble(scene, sources)
    elif part == 'shoulder_r':
        assert parent == 'v7'
        seat(shoulder)
    else:
        group, = [g for g in scene.collection.children if any(o.type=='MESH' for o in g.objects)]
        silver(group)
        if part == 'cuirass':
            from ashen_dawn_sun_v24 import filigree
            filigree(group)
    scene['finish_parent'] = f'ashen_dawn/{part}/{parent}'
    if part != 'shoulder_r':
        scene['finish_palette'] = 'Morning Wings | V24 satin silver'
    scene['review'] = 'Morning Wings | V24 | pending'
    bpy.data.orphans_purge(do_recursive=True)
    bpy.context.view_layer.update()
    bpy.ops.wm.save_as_mainfile(filepath=str(dest), compress=True)
    bpy.ops.wm.open_mainfile(filepath=str(dest), load_ui=False, use_scripts=False)
    scene = bpy.context.scene
    after = geometry()
    assert before and before.keys() == after.keys()
    assert all(after[name] == before[name] for name in fixed)
    if part in ('whole', 'assembly', 'shoulder_r'):
        shoulder = bpy.data.collections[SHOULDER]
        assert material_state(shoulder) == shoulder_finish
        for obj in shoulder.objects:
            old = original[obj.name]
            new = coords(obj)
            assert np.array_equal(new[:,:2],old[:,:2])
            assert np.allclose(new[:,2], SEAT_Z+(old[:,2]-SEAT_Z)*SHOULDER_RATIO, atol=2.e-7, rtol=0)
        z0,z1 = (np.concatenate([coords(obj)[:,2] for obj in shoulder.objects]),
                 np.concatenate([v[:,2] for v in original.values()]))
        print('Right shoulder height in mm', np.ptp(z1)*1000, np.ptp(z0)*1000)
        assert np.isclose(np.ptp(z0)/np.ptp(z1),SHOULDER_RATIO)
    print('Unchanged meshes:',len(fixed),'of',len(before))
    if part == 'assembly':
        check(scene)


if __name__ == '__main__':
    key, base, target, manifest = sys.argv[sys.argv.index('--')+1:]
    build(key, base, Path(target), json.loads(Path(manifest).read_text(encoding='utf8')))
