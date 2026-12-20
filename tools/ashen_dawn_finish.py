"""Apply the reviewed V7 palette in background Blender, preserving clay meshes."""
from hashlib import sha256
import json
from pathlib import Path
import sys

import bpy
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
MODEL = ROOT/'production/models/ashen_dawn'
STORE = ROOT/'production/.local/ashen_dawn'
PREFIX = 'Morning Wings | '
CHEST = '5e4eefaf722b7eb13e904560c3084aeb1cf230111460b11c7d40cd2389b30a0b'


def pinned(part, version):
    home = MODEL/'assembly' if part == 'assembly' else MODEL/'parts'/part
    path = STORE/part/version/'model.blend'
    if not path.exists():
        path = home/'latest/model.blend'
    info = json.loads((home/'history'/version/'version.json').read_text(encoding='utf8'))
    fingerprint = sha256(path.read_bytes()).hexdigest()
    if fingerprint != info['inputs']['blend_sha256'] or (part == 'cuirass' and fingerprint != CHEST):
        raise ValueError(f'Unexpected source {part} {version}')
    return path, fingerprint


def finish(scene):
    path, _ = pinned('cuirass', 'v7')
    with bpy.data.libraries.load(str(path), link=False) as (src, dst):
        dst.materials = [n for n in src.materials if n.startswith(PREFIX)]
    palette = {m.name.removeprefix(PREFIX): m for m in dst.materials}
    silver, gold, light, bronze, inside, leather, inset, wing, pale = (
        palette[n] for n in ('Satin silver', 'Champagne gold', 'Polished bevel',
                             'Antique gold return', 'Blackened interior', 'Smoked leather',
                             'Umber gusset', 'Gilded wing', 'Champagne shoulder'))
    for obj in scene.objects:
        if obj.type != 'MESH':
            continue
        mesh = obj.data
        if len(mesh.materials) != 9 or not mesh.materials[0].name.startswith('Clay |'):
            raise ValueError(obj.name)
        slots = [silver, gold, light, bronze, inside, inset, leather, pale, silver]
        if obj['role'] == 'lining':
            slots = [leather]*9
            if obj.name.startswith(('Sleeve', 'Knee gusset', 'Armhole', 'Hip foundation')):
                slots[5] = inset
        elif obj['role'] == 'sole':
            slots[8] = leather
        elif obj['role'] == 'inlay':
            # Keep the broad raised flutes silver with a narrow gilded crest.
            if obj.name.startswith(('Daybreak', 'Vesper')):
                slots[0] = gold
            elif all(f.material_index == 0 for f in mesh.polygons):
                slots[7] = wing
                for f in mesh.polygons:
                    if f.index < len(mesh.polygons)-2 and f.index % 12 in (4, 5, 6):
                        f.material_index = 7
            elif 'keel' in obj.name.lower() and not obj.name.startswith('Brow'):
                slots[1], slots[2] = pale, silver
        for i, m in enumerate(slots):
            mesh.materials[i] = m


def assemble(scene, sources):
    for group in list(scene.collection.children):
        if not any(o.type == 'MESH' for o in group.objects):
            continue
        region = group.name
        part = group['source_version'].split('/')[1]
        version = sources[part]
        path, fingerprint = pinned(part, version)
        for o in list(group.objects):
            bpy.data.objects.remove(o, do_unlink=True)
        bpy.data.collections.remove(group)
        with bpy.data.libraries.load(str(path), link=False) as (src, dst):
            dst.collections = [n for n in src.collections if n == region or
                               (part == 'greave_l' and n.endswith('Greave plates.L'))]
        group, = dst.collections
        group.name = region
        scene.collection.children.link(group)
        group['source_version'] = f'ashen_dawn/{part}/{version}'
        group['source_sha256'] = fingerprint
    scene['cuirass'] = 'ashen_dawn/cuirass/v7'


def geometry():
    table = {}
    for o in bpy.context.scene.objects:
        if o.type != 'MESH':
            continue
        m = o.data
        h = sha256(np.array(o.matrix_world).tobytes())
        assert not o.modifiers
        for elements, prop, n, dtype in [(m.vertices, 'co', 3, np.float32),
                                         (m.polygons, 'loop_start', 1, np.int32),
                                         (m.loops, 'vertex_index', 1, np.int32),
                                         (m.polygons, 'use_smooth', 1, np.bool_)]:
            buf = np.empty(len(elements)*n, dtype)
            elements.foreach_get(prop, buf)
            h.update(buf.tobytes())
        table[o.name] = h.hexdigest()
    return table


def build(part, parent, dest, sources):
    if not bpy.app.background or dest.exists() or dest.suffix != '.blend':
        raise ValueError('Expected a fresh background output')
    path, _ = pinned(part, parent)
    bpy.ops.wm.open_mainfile(filepath=str(path), load_ui=False, use_scripts=False)
    scene = bpy.context.scene
    before = geometry()
    if part in ('leg_l', 'whole', 'assembly'):
        assemble(scene, sources)
    else:
        finish(scene)
    scene.name = PREFIX+part
    scene['review'] = 'Morning Wings | silver and gold | rest | pending'
    scene['finish_parent'] = f'ashen_dawn/{part}/{parent}'
    scene['finish_palette'] = 'ashen_dawn/cuirass/v7'
    bpy.data.orphans_purge(do_recursive=True)
    bpy.context.view_layer.update()
    bpy.ops.wm.save_as_mainfile(filepath=str(dest), compress=True)
    bpy.ops.wm.open_mainfile(filepath=str(dest), load_ui=False, use_scripts=False)
    assert before and geometry() == before
    assert all(m.name.startswith(PREFIX) for o in bpy.context.scene.objects
               if o.type == 'MESH' for m in o.data.materials)
    print('VERIFIED', part, len(before))


if __name__ == '__main__':
    key, base, target, manifest = sys.argv[sys.argv.index('--')+1:]
    build(key, base, Path(target), json.loads(Path(manifest).read_text(encoding='utf8')))
