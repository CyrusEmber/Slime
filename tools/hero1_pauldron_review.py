from pathlib import Path
import json
import math
import sys

import bpy
from mathutils import Vector

root = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(root / 'tools'))
from model_preview_blender import capture as capture_stills

part = json.loads((root/'production/models/hero1/parts/shoulder_r/part.json').read_text(encoding='utf-8'))
version, dest = sys.argv[-2:]
out = root / dest
out.mkdir(exist_ok=True, parents=True)
work = root / 'production/.local/hero1/build'
bpy.ops.wm.open_mainfile(filepath=str(work.parent / f'shoulder_r/{version}/model.blend'), load_ui=False, use_scripts=False)
scene = bpy.context.scene
camera = scene.camera
camera.data.type = 'ORTHO'
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = 'PNG'
scene.render.image_settings.color_mode = 'RGBA'
scene.render.film_transparent = True
scene.cycles.samples = 8
scene.cycles.use_denoising = True
for collection in scene.collection.children:
    if collection.name.startswith(('02','04','05','06','07','08')):
        collection.hide_render = True

def capture(name, direction, size, scale):
    center = Vector((-.162,-.005,.976))
    camera.location = center + Vector(direction)
    camera.rotation_euler = (center-camera.location).to_track_quat('-Z','Y').to_euler()
    camera.data.ortho_scale = scale
    scene.render.resolution_x = scene.render.resolution_y = size
    scene.render.filepath = str(out / (name+'.png'))
    bpy.ops.render.render(write_still=True)

capture('Fit',(-.55,-1,.25),640,.38)
profile = part['preview']['objects'][part['capture']['side']]
meshes = [obj for obj in bpy.data.collections[profile['collection']].all_objects
          if obj.type in ('MESH','CURVE') and obj.name.startswith(tuple(profile['prefix']))
          and obj.name not in profile['exclude']]
if not meshes:
    raise ValueError('Empty shoulder selection')
exposure = scene.view_settings.exposure
capture_stills(scene, meshes, part['capture'], out)
scene.camera = camera
scene.view_settings.exposure = exposure
scene.render.engine = 'BLENDER_WORKBENCH'
scene.display.render_aa = 'FXAA'
scene.display.shading.color_type = 'MATERIAL'
scene.display.shading.show_cavity = True
scene.render.film_transparent = False
for frame in range(72):
    angle = math.tau*frame/72
    capture(f'frames/{frame:03}',(-math.cos(angle),math.sin(angle),.36-.28*math.cos(2*angle)),480,.301)
