from pathlib import Path
import math
import sys

import bpy
from mathutils import Vector

root = Path(__file__).resolve().parents[1]
work = root / 'production/.local/hero1'
source, destination = sys.argv[-2:]
out = root / destination
bpy.ops.wm.open_mainfile(filepath=str(work / source), load_ui=False, use_scripts=False)
scene = bpy.context.scene
camera = scene.camera
camera.data.type = 'ORTHO'
camera.data.shift_x = camera.data.shift_y = 0
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = 'PNG'
scene.render.film_transparent = False
scene.cycles.samples = 8
scene.cycles.use_denoising = True


def capture(name, direction, width=768, height=1080, scale=1.40, center=(0,.015,.61)):
    target = Vector(center)
    camera.location = target+Vector(direction).normalized()*3
    camera.rotation_euler = (target-camera.location).to_track_quat('-Z','Y').to_euler()
    camera.data.ortho_scale = scale
    scene.render.resolution_x, scene.render.resolution_y = width,height
    scene.render.filepath = str(out / (name+'.png'))
    bpy.ops.render.render(write_still=True)


for name, direction in [('Front',(0,-1,0)),('Left',(1,0,0)),('Back',(0,1,0)),
                        ('Portrait',(-.56,-1,.16)),('Rear',(.68,1,.12))]:
    capture(name,direction)
capture('Collar',(-.5,-1,.12),800,800,.75,(0,0,.94))
capture('Legs',(0,-1,0),720,800,.70,(0,0,.32))
scene.render.engine = 'BLENDER_WORKBENCH'
scene.display.render_aa = 'FXAA'
scene.display.shading.color_type = 'MATERIAL'
scene.display.shading.show_cavity = True
for frame in range(90):
    angle = math.tau*frame/90
    capture(f'frames/{frame:03}', (math.sin(angle),-math.cos(angle),.10),576,800)
