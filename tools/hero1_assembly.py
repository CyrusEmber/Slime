"""Build Hero01 from pinned local Blender parts in a background process."""
import hashlib
import json
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

root = Path(__file__).resolve().parents[1]
work = root / 'production/.local/hero1'
out = work / 'assembly'
out.mkdir(parents=True,exist_ok=True)
if (out/'draft.blend').exists():
    raise FileExistsError('Existing assembly draft')
def manifest(path):
    return json.loads(path.read_text(encoding='utf8'))
pinned = manifest(root/'production/models/hero1/assembly/history/v1/version.json')['dependencies']
def project(part):
    item = manifest(root/'production/models/hero1/parts'/part/'part.json')
    version = item.get('current') or pinned[part]
    record = manifest(root/'production/models/hero1/parts'/part/'history'/version/'version.json')
    source = work/part/version/'model.blend'
    if item.get('current') and not source.is_file():
        source = root/'production/models/hero1/parts'/part/'model.blend'
    if hashlib.sha256(source.read_bytes()).hexdigest()!=record['inputs']['blend_sha256']:
        raise ValueError(f'Stale part {part}')
    return str(source.relative_to(root))
source = project('hands')
parts = {
    project('shoulder_r'): ['10 | Pauldrons', '11 | Upper arms'],
    project('helmet'): ['13 | Helmet'],
    project('cape'): ['12 | Cape'],
}
inputs = {path: hashlib.sha256((root/path).read_bytes()).hexdigest() for path in [source, *parts]}
bpy.ops.wm.open_mainfile(filepath=str(root/source), load_ui=False, use_scripts=False)
scene = bpy.context.scene
for group in list(scene.collection.children):
    if group.name[:2] in ('01','03','08','10','11'):
        for obj in list(group.objects):
            bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.collections.remove(group)
for path, names in parts.items():
    with bpy.data.libraries.load(str(root/path), link=False) as (available, loaded):
        assert set(names).issubset(available.collections)
        loaded.collections = names
    for group in loaded.collections:
        scene.collection.children.link(group)

reflection = Matrix.Diagonal((-1,1,1,1))
for group in list(scene.collection.children):
    if group.name[:2] not in ('02','04','05','06'):
        continue
    other = bpy.data.collections.new(group.name.replace('Left knee','Right knee').replace('.L','.R'))
    scene.collection.children.link(other)
    for obj in group.objects:
        mesh = obj.data.copy()
        mesh.transform(reflection @ obj.matrix_world)
        mesh.flip_normals()
        mesh.update()
        mesh.name = obj.name.removesuffix('.L')+'.R'
        other.objects.link(bpy.data.objects.new(mesh.name,mesh))

hero = bpy.data.objects.new('Hero01',None)
scene.collection.objects.link(hero)
hero.empty_display_size = .08
inventory = {}
meshes = []
for group in scene.collection.children:
    group.hide_viewport = group.hide_render = False
    inventory[group.name] = len(group.objects)
    for obj in group.objects:
        assert obj.type == 'MESH' and obj.parent is None, obj.name
        obj.hide_render = obj.hide_viewport = False
        obj.hide_set(False)
        obj.parent = hero
        meshes.append(obj)
assert len(meshes) == 665, inventory
assert set(meshes) == {obj for obj in scene.objects if obj.type == 'MESH'}
bpy.context.view_layer.update()
camera = scene.camera
camera.data.type = 'ORTHO'
camera.data.ortho_scale = 1.33
camera.location = (-1.15,-3,1.04)
target = Vector((0,.015,.58))
camera.rotation_euler = (target-camera.location).to_track_quat('-Z','Y').to_euler()
scene.render.resolution_x, scene.render.resolution_y = 1200, 1600
scene.render.resolution_percentage = 100
scene.render.filepath = '//Hero01.png'
scene.render.film_transparent = False
scene.cycles.samples = 32
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type == 'VIEW_3D':
            space = area.spaces.active
            space.overlay.show_overlays = False
            space.shading.color_type = 'MATERIAL'
            space.shading.show_cavity = True
            region = space.region_3d
            region.view_location = target
            region.view_distance = 1.65
            region.view_rotation = camera.rotation_euler.to_quaternion()
            region.view_perspective = 'ORTHO'
bpy.ops.object.select_all(action='DESELECT')
hero.select_set(True)
bpy.context.view_layer.objects.active = hero
bpy.ops.wm.save_as_mainfile(filepath=str(out/'draft.blend'),compress=True)

for obj in meshes:
    obj.select_set(True)
hero.select_set(False)
bpy.context.view_layer.objects.active = scene.objects['Breast.Shell']
bpy.ops.object.convert(target='MESH')
triangles = sum(len(obj.data.loops)-2*len(obj.data.polygons) for obj in bpy.context.selected_objects)
assert len(bpy.context.selected_objects) == len(meshes)
bpy.ops.object.join()
model = bpy.context.object
model.parent = None
model.name = model.data.name = 'Hero01.Full'
for material in model.data.materials:
    if not material or not material.name.startswith('Cape |'):
        continue
    shader = next(node for node in material.node_tree.nodes if node.type == 'BSDF_PRINCIPLED')
    for socket in shader.inputs:
        for link in list(socket.links):
            material.node_tree.links.remove(link)
    shader.inputs['Base Color'].default_value = material.diffuse_color
    shader.inputs['Roughness'].default_value = .86
    shader.inputs['Metallic'].default_value = 0
glb = out/'Hero01.glb'
bpy.ops.export_scene.gltf(filepath=str(glb), export_format='GLB', use_selection=True,
                          export_animations=False, export_cameras=False, export_lights=False)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(glb))
imported = [obj for obj in bpy.context.scene.objects if obj.type == 'MESH']
assert len(imported) == 1
result = imported[0]
assert len(result.data.polygons) == triangles, (len(result.data.polygons),triangles)
assert 1.13 < result.dimensions.z < 1.15 and .62 < result.dimensions.x < .65
evidence = ['b_581a7581a37a65533332','body_6e4fc3ec4e59284d0f55','fdc7031c4536f75465fa',
            '7a44e6fbf19d69ea6459','hero1/shoulder_r/v22/front','hero1/shoulder_r/v23/front',
            'shoulder_r_world_8ba7b16e140743c5c1c5/935.0','tripo_v5/01-front','tripo_v5/02-left',
            'tripo_v5/04-back','20261218-000152-hero1-assembly/v1/Front.png']
report = dict(version=None, status='draft', inputs=inputs, evidence=evidence, collections=inventory,
              mirrored='right leg', triangles=triangles, dimensions_m=list(result.dimensions),
              glb_sha256=hashlib.sha256(glb.read_bytes()).hexdigest())
(out/'fit-evidence.json').write_text(json.dumps(report,indent=2), encoding='utf-8')
print(report)
