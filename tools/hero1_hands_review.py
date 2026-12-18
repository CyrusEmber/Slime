from pathlib import Path
import math
import sys

import bpy
from mathutils import Vector

root = Path(__file__).resolve().parents[1]
work = root / 'production/.local/hero1/build'
out = root / sys.argv[-1]
version = {'v1': 'v4', 'v2': 'v5'}[out.name]
source = f'hands/{version}/model.blend'
bpy.ops.wm.open_mainfile(filepath=str(work.parent / source), load_ui=False, use_scripts=False)
scene = bpy.context.scene
camera = scene.objects['Arms.Detail']
scene.camera = camera
camera.data.type = 'ORTHO'
camera.data.shift_x = camera.data.shift_y = 0
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = 'PNG'
scene.render.film_transparent = False
scene.cycles.samples = 8
scene.cycles.use_denoising = True
for obj in scene.objects:
    if obj.type in ('MESH', 'CURVE'):
        obj.hide_render = not any(group.name.startswith(('12 |', '13 |')) for group in obj.users_collection)


def capture(name, direction, size=640, scale=.208, center=(.295, -.017, .575)):
    center = Vector(center)
    camera.location = center + Vector(direction)
    camera.rotation_euler = (center-camera.location).to_track_quat('-Z', 'Y').to_euler()
    camera.data.ortho_scale = scale
    scene.render.resolution_x = scene.render.resolution_y = size
    scene.render.filepath = str(out / (name+'.png'))
    bpy.ops.render.render(write_still=True)


for view, direction in [('Angle', (1,-.68,.22)), ('Front',(0,-1,0)), ('Left',(1,0,0)),
                        ('Palm',(-1,-.38,-.38)), ('Back',(0,1,0))]:
    capture(view, direction)
capture('Inside', (-1,.16,-.32), 800, .141, (.288,-.013,.582))
capture('Web', (-.65,-1,-.48), 800, .126, (.283,-.02,.589))
capture('InsideR', (1,.16,-.32), 800, .141, (-.288,-.013,.582))
scene.render.engine = 'BLENDER_WORKBENCH'
scene.display.render_aa = 'FXAA'
scene.display.shading.color_type = 'MATERIAL'
scene.display.shading.show_cavity = True
for frame in range(72):
    angle = math.pi+math.tau*frame/72
    capture(f'frames/{frame:03}', (math.cos(angle), math.sin(angle), -.32), 480, .165)
