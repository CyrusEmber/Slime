"""Morning Wings V9. Run in background Blender with part, parent and new output path."""
import sys
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ashen_dawn_cuirass_v8 import CHEST, coords
from ashen_dawn_finish import MODEL, STORE
from hashlib import sha256
import json


def snapshot(part, version):
    home = MODEL/'assembly' if part == 'assembly' else MODEL/'parts'/part
    path = STORE/part/version/'model.blend'
    if not path.exists():
        path = home/'latest/model.blend'
    fingerprint = sha256(path.read_bytes()).hexdigest()
    info = json.loads((home/'history'/version/'version.json').read_text(encoding='utf8'))
    assert info['inputs']['blend_sha256'] == fingerprint
    return path, fingerprint


def ease(t):
    t = np.clip(t, 0, 1)
    return t*t*(3-2*t)


def widen(group):
    for obj in group.objects:
        if not obj.name.startswith(('Breast ', 'Back ')) or 'collar' in obj.name:
            continue
        a = coords(obj)
        x, y, z = a.astype(float).T*1000
        # Keep the rear gusset clear and the collar seat fixed at the throat.
        weight = ease((z-1104)/66)*ease((1233+34*ease((np.abs(x)-64)/36)-z)/55)*ease((9-y)/41)*ease((np.abs(x)-5)/65)
        a[:, 0] *= 1+(.16+.02*ease((z-1140)/28))*weight
        a[:, 2] -= .005*ease((-y-12)/53)*ease((1160-z)/52)
        obj.data.vertices.foreach_set('co', a.ravel())
        obj.data.update()
    bpy.context.view_layer.update()


def build(part, parent, dest):
    if not bpy.app.background or dest.exists() or dest.suffix != '.blend':
        raise ValueError('Expected new background output')
    assert {'cuirass':'v8', 'assembly':'v8', 'whole':'v7'}[part] == parent
    bpy.ops.wm.open_mainfile(filepath=str(snapshot(part, parent)[0]), load_ui=False, use_scripts=False)
    scene = bpy.context.scene
    group = bpy.data.collections[CHEST]
    before = {o.name: coords(o) for o in group.objects}
    if part == 'cuirass':
        widen(group)
    else:
        path, fingerprint = snapshot('cuirass', 'v9')
        assert group['source_version'] == 'ashen_dawn/cuirass/v8'
        for o in list(group.objects):
            bpy.data.objects.remove(o, do_unlink=True)
        bpy.data.collections.remove(group)
        with bpy.data.libraries.load(str(path), link=False) as (_, dst):
            dst.collections = [CHEST]
        group = dst.collections[0]
        scene.collection.children.link(group)
        group['source_version'] = scene['cuirass'] = 'ashen_dawn/cuirass/v9'
        group['source_sha256'] = fingerprint
    scene['review'] = 'Morning Wings | widened breastplate | rest | pending'
    scene['shape_parent'] = f'ashen_dawn/{part}/{parent}'
    bpy.data.orphans_purge(do_recursive=True)
    bpy.context.view_layer.update()
    for obj in group.objects:
        a, b = before[obj.name], coords(obj)
        assert np.array_equal(a[:, 1], b[:, 1])
        if 'collar' in obj.name or not obj.name.startswith(('Breast ', 'Back ')):
            assert np.array_equal(a, b)
    assert len(before) == len(group.objects) == 65
    a, b = before['Breast plate'], coords(group.objects['Breast plate'])
    band = (a[:, 2] > 1.165) & (a[:, 2] < 1.183) & (a[:, 1] < -.008)
    print('width and projection mm', [(np.ptp(p[band, 0])*1000, -p[band, 1].min()*1000) for p in (a,b)])
    assert 1.15 <= np.ptp(b[band, 0])/np.ptp(a[band, 0]) <= 1.181
    assert np.isclose(a[:, 2].min()-b[:, 2].min(), .005)
    bpy.ops.wm.save_as_mainfile(filepath=str(dest), compress=True)


if __name__ == '__main__':
    key, base, target = sys.argv[sys.argv.index('--')+1:][:3]
    build(key, base, Path(target))
