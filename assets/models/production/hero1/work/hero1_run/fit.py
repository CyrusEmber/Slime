from pathlib import Path
import bpy

out = Path(__file__).resolve().parent
with bpy.data.libraries.load(str(out.parent / 'hero1_arms_v4/Hero1-Arms.blend')) as (src, dst):
    dst.collections = [n for n in src.collections if n.startswith('12 | Vambrace')]
for collection in dst.collections:
    bpy.context.scene.collection.children.link(collection)


def metal(name, color, metallic):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    shader = m.node_tree.nodes['Principled BSDF']
    shader.inputs['Base Color'].default_value = (*color, 1)
    shader.inputs['Metallic'].default_value = metallic
    shader.inputs['Roughness'].default_value = .39 if metallic else .68
    return m


steel = metal('Bronze', (.205, .14, .102), .74)
gilt = metal('Border', (.64, .34, .107), .68)
lining = metal('Lining', (.023, .012, .01), 0)
parts = []
for name, groups in [('Torso', [7, 9, 10]), ('Visor', [13]), ('Thigh', [6]), ('Knee', [2]),
                     ('Shin', [4]), ('Boot', [5]), ('Upper', [11]), ('Forearm', [12])]:
    bpy.ops.object.select_all(action='DESELECT')
    for c in bpy.data.collections:
        if not c.name[:2].isdigit() or int(c.name[:2]) not in groups or c.name == '12 | Cape':
            continue
        for o in c.objects:
            if name == 'Upper' and not o.name.startswith('L.'):
                continue
            if name == 'Forearm' and not c.name.endswith('.L'):
                continue
            if o.data.users > 1:
                o.data = o.data.copy()
            o.select_set(True)
            bpy.context.view_layer.objects.active = o
    bpy.ops.object.convert(target='MESH')
    bpy.ops.object.parent_clear(type='CLEAR_KEEP_TRANSFORM')
    bpy.ops.object.join()
    obj = bpy.context.object
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    obj.name = name
    for slot in obj.material_slots:
        label = slot.material.name.lower()
        slot.material = gilt if 'border' in label or 'glint' in label else (
            lining if 'lining' in label or 'recess' in label or 'smoked' in label else steel)
    dec = obj.modifiers.new('Preview', 'DECIMATE')
    dec.ratio = .15
    bpy.ops.object.modifier_apply(modifier=dec.name)
    print(name, len(obj.data.vertices))
    parts.append(obj)
for obj in parts:
    obj.select_set(True)
bpy.ops.export_scene.gltf(filepath=str(out / 'Runner.glb'), use_selection=True, export_animations=False)
