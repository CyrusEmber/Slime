"""Morning Wings V8. Run in background Blender with part, parent and new output path."""
import sys
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ashen_dawn_finish import pinned

CHEST = '03   Cuirass'


def coords(obj):
    points = np.empty((len(obj.data.vertices), 3), np.float32)
    obj.data.vertices.foreach_get('co', points.ravel())
    return points


def widen(group):
    for obj in group.objects:
        if obj.name == 'Recessed doublet':
            continue
        a = coords(obj)
        z = a[:, 2].astype(float)*1000
        t = np.clip(np.minimum((z-1118)/47, (1234-z)/51), 0, 1)
        weight = t*t*(3-2*t)
        # Fade out at the posterior armhole to clear the fitted sleeve.
        side = np.clip((np.abs(a[:, 0])*1000-60)/42, 0, 1)
        rear = np.clip((a[:, 1]*1000+8)/40, 0, 1)
        weight *= 1-side*side*(3-2*side)*rear*rear*(3-2*rear)
        a[:, 0] *= 1+.08*weight
        a[:, 1] *= 1+.05*weight
        obj.data.vertices.foreach_set('co', a.ravel())
        obj.data.update()
    bpy.context.view_layer.update()


def build(part, parent, dest):
    if not bpy.app.background or dest.exists() or dest.suffix != '.blend':
        raise ValueError('Expected new background output')
    assert {'cuirass':'v7', 'assembly':'v7', 'whole':'v6'}[part] == parent
    bpy.ops.wm.open_mainfile(filepath=str(pinned(part, parent)[0]), load_ui=False, use_scripts=False)
    scene = bpy.context.scene
    group = bpy.data.collections[CHEST]
    before = {o.name: coords(o) for o in group.objects}
    if part == 'cuirass':
        widen(group)
    else:
        from hashlib import sha256
        import json
        home = Path(__file__).resolve().parents[1]/'production/models/ashen_dawn/parts/cuirass'
        path = home/'latest/model.blend'
        fingerprint = sha256(path.read_bytes()).hexdigest()
        assert fingerprint == json.loads((home/'history/v8/version.json').read_text())['inputs']['blend_sha256']
        assert group['source_version'] == 'ashen_dawn/cuirass/v7'
        for o in list(group.objects):
            bpy.data.objects.remove(o, do_unlink=True)
        bpy.data.collections.remove(group)
        with bpy.data.libraries.load(str(path), link=False) as (_, dst):
            dst.collections = [CHEST]
        group = dst.collections[0]
        scene.collection.children.link(group)
        group['source_version'] = scene['cuirass'] = 'ashen_dawn/cuirass/v8'
        group['source_sha256'] = fingerprint
    scene['review'] = 'Morning Wings | widened breastplate | rest | pending'
    scene['shape_parent'] = f'ashen_dawn/{part}/{parent}'
    bpy.data.orphans_purge(do_recursive=True)
    bpy.context.view_layer.update()
    for obj in group.objects:
        a, b = before[obj.name], coords(obj)
        assert np.array_equal(a[:, 2], b[:, 2])
        fixed = (a[:, 2] <= 1.118) | (a[:, 2] >= 1.234)
        assert np.array_equal(a[fixed], b[fixed])
    assert len(before) == len(group.objects) == 65
    a, b = before['Breast plate'], coords(group.objects['Breast plate'])
    band = (a[:, 2] > 1.165) & (a[:, 2] < 1.183) & (a[:, 1] < -.008)
    print('width and projection mm', [(np.ptp(p[band, 0])*1000, -p[band, 1].min()*1000) for p in (a,b)])
    assert np.allclose(b[band,:2], a[band,:2]*[1.08,1.05], atol=1e-7)
    bpy.ops.wm.save_as_mainfile(filepath=str(dest), compress=True)


if __name__ == '__main__':
    key, base, target = sys.argv[sys.argv.index('--')+1:][:3]
    build(key, base, Path(target))
