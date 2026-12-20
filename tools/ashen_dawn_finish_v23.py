"""Restore Fit 05 materials on the approved V22 meshes in background Blender."""
from hashlib import sha256
import json
from pathlib import Path
import sys

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ashen_dawn_cuirass_v9 import CHEST, snapshot
from ashen_dawn_cuirass_finish import metal
from ashen_dawn_finish import geometry

PANELS = {
    'cuirass': (CHEST, 'v20', 'v21'),
    'fauld': ('06   Fauld', 'v8', 'v9'),
    'tassets_l': ('11   Tassets.L', 'v8', 'v9'),
    'tassets_r': ('11   Tassets.R', 'v8', 'v9'),
}
SHOULDER = '04   Pauldron.R'


def reveal(scene):
    for obj in scene.objects:
        if obj.type != 'MESH':
            continue
        for slot in obj.material_slots:
            assert slot.link == 'OBJECT' and slot.material.name.startswith('Fit 05 | ')
            slot.material = None
            slot.link = 'DATA'
            assert slot.material is not None and slot.material.name.startswith('Morning Wings | ')
    bpy.context.view_layer.update()


def finish(group):
    # Work on the Fit 05 panels only. The legacy materials may be shared across groups.
    satin = metal('Dawn satin silver', (.321, .274, .25), .71, .452, 39)
    border = metal('Dawn champagne', (.658, .349, .132), .80, .321, 9)
    bevel = metal('Dawn polished bevel', (.878, .566, .247), .80, .258)
    soft = metal('Dawn filigree', (.595, .263, .072), .81, .30, 9)
    core = metal('Dawn sun', (.97, .613, .22), .62, .245, 5)
    wing = metal('Dawn pale electrum', (.362, .286, .221), .79, .385, 16)
    for obj in group.objects:
        slots = obj.data.materials
        for i, m in enumerate(slots):
            key = m.name.split('| ')[-1].split('.')[0]
            if key == 'Satin silver':
                slots[i] = satin
            elif key == 'Champagne gold':
                slots[i] = border
            elif key == 'Polished bevel':
                slots[i] = bevel
        if obj.name.startswith('Breast wing '):
            slots[4] = wing
            slots[1] = soft
        elif obj.name.startswith(('Dawn ray', 'Sun axis')):
            slots[1] = soft
        elif obj.name == 'Solar clasp':
            slots[1] = core
        elif obj.name.startswith(('Leaf fillet', 'Waist fillet')):
            slots[7] = satin


def material_state(group):
    table = {}
    for obj in group.objects:
        indices = np.empty(len(obj.data.polygons), np.int32)
        obj.data.polygons.foreach_get('material_index', indices)
        palette = tuple((m.name.split('| ')[-1].split('.')[0], tuple(m.diffuse_color),
                         m.metallic, m.roughness) for m in obj.data.materials)
        table[obj.name] = (palette, sha256(indices.tobytes()).digest())
    return table


def replace_panels(scene, sources):
    for key, (name, base, version) in PANELS.items():
        group = bpy.data.collections[name]
        assert sources[key] == version and group['source_version'] == f'ashen_dawn/{key}/{base}'
        path, fingerprint = snapshot(key, version)
        for obj in list(group.objects):
            bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.collections.remove(group)
        with bpy.data.libraries.load(str(path), link=False) as (_, dst):
            dst.collections = [name]
        group = dst.collections[0]
        scene.collection.children.link(group)
        group['source_version'] = scene[key] = f'ashen_dawn/{key}/{version}'
        group['source_sha256'] = fingerprint
    for group in scene.collection.children:
        if 'source_version' in group:
            model, key, version = group['source_version'].split('/')
            assert model == 'ashen_dawn' and sources[key] == version
            assert group['source_sha256'] == snapshot(key, version)[1]


def load_part(key, version):
    path, _ = snapshot(key, version)
    bpy.ops.wm.open_mainfile(filepath=str(path), load_ui=False, use_scripts=False)


def build(part, parent, dest, sources):
    if not bpy.app.background or dest.exists() or dest.suffix != '.blend':
        raise ValueError('Expected a fresh background output')
    if part in PANELS:
        assert parent == PANELS[part][1]
    else:
        assert parent == {'whole':'v21', 'assembly':'v22'}[part]
        load_part('shoulder_r', 'v7')
        original_shoulder = geometry()
        shoulder_palette = material_state(bpy.data.collections[SHOULDER])
    load_part(part, parent)
    scene = bpy.context.scene
    before = geometry()
    reveal(scene)
    if part in PANELS:
        finish(bpy.data.collections[PANELS[part][0]])
    else:
        replace_panels(scene, sources)
    scene['finish_parent'] = f'ashen_dawn/{part}/{parent}'
    scene['finish_palette'] = 'Morning Wings | Fit 05 | satin silver and champagne'
    scene['review'] = 'Morning Wings | V23 materials | pending'
    bpy.data.orphans_purge(do_recursive=True)
    bpy.context.view_layer.update()
    bpy.ops.wm.save_as_mainfile(filepath=str(dest), compress=True)
    bpy.ops.wm.open_mainfile(filepath=str(dest), load_ui=False, use_scripts=False)
    after = geometry()
    assert before and after == before
    for obj in bpy.context.scene.objects:
        if obj.type != 'MESH':
            continue
        assert obj.material_slots
        for slot in obj.material_slots:
            assert slot.link == 'DATA' and slot.material.name.startswith('Morning Wings | ')
    if part not in PANELS:
        group = bpy.data.collections[SHOULDER]
        assert group['source_version'] == 'ashen_dawn/shoulder_r/v7'
        assert {o.name: after[o.name] for o in group.objects} == original_shoulder
        assert material_state(group) == shoulder_palette
        print('Right pauldron matches v7:', len(original_shoulder), 'meshes and material assignments')
    print(part, 'unchanged geometry:', len(after), 'meshes')


if __name__ == '__main__':
    part, parent, target, manifest = sys.argv[sys.argv.index('--')+1:]
    build(part, parent, Path(target), json.loads(Path(manifest).read_text(encoding='utf8')))
