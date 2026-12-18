"""Offline preview worker. Only load trusted local production files with autoexec disabled."""
import json
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

from hashlib import sha256

sys.path.insert(0, str(Path(__file__).resolve().parent))
from model_views import review_views


def capture(scene, meshes, settings, out):
    video = settings.get('video', False)
    studio = settings.get('lighting') == 'hero1_studio' and not video
    for obj in scene.objects:
        if studio and obj.type == 'LIGHT':
            continue
        obj.hide_render = obj not in meshes
    camera = bpy.data.objects.new('Catalog camera', bpy.data.cameras.new('Catalog camera'))
    scene.collection.objects.link(camera)
    scene.camera = camera
    camera.data.type = 'ORTHO'
    scale = settings.get('video_scale_mm', settings['scale_mm']) if video else settings['scale_mm']
    camera.data.ortho_scale = scale/1000
    center = Vector(settings['center_mm'])/1000
    scene.render.engine = 'CYCLES' if studio else 'BLENDER_WORKBENCH'
    if studio:
        scene.cycles.samples = settings['samples']
        scene.cycles.use_denoising = True
        scene.view_settings.exposure = settings['exposure']
        if settings.get('inner_fill_w'):
            # Light the underside through the arm opening without changing the saved rig.
            light = bpy.data.lights.new('Shoulder interior fill', 'AREA')
            light.energy = settings['inner_fill_w']
            light.size = .32
            fill = bpy.data.objects.new(light.name, light)
            scene.collection.objects.link(fill)
            fill.location = center + Vector((.22, 0, -.25))
            fill.rotation_euler = (center-fill.location).to_track_quat('-Z','Y').to_euler()
    scene.display.shading.color_type = 'MATERIAL'
    scene.display.shading.light = 'STUDIO'
    scene.display.shading.studio_light = 'paint.sl'
    scene.display.shading.show_cavity = True
    scene.display.render_aa = 'FXAA'
    scene.render.resolution_percentage = 100
    scene.render.use_border = False
    scene.render.use_sequencer = False
    scene.render.use_compositing = False
    scene.render.image_settings.file_format = 'PNG'
    scene.render.film_transparent = studio
    scene.render.pixel_aspect_x = scene.render.pixel_aspect_y = 1
    scene.render.use_file_extension = True
    scene.render.image_settings.color_mode = 'RGBA' if studio else 'RGB'
    scene.render.image_settings.color_depth = '8'
    # Cardinal stills only need the projected extents. A moving camera needs the full sphere.
    offsets = (o.matrix_world @ Vector(p)-center for o in meshes for p in o.bound_box)
    if any((max(map(abs, d)) if studio else d.length)*2 > camera.data.ortho_scale for d in offsets):
        raise ValueError('Outside pinned capture volume')

    def render(name, direction, size):
        camera.location = center + Vector(direction).normalized()*5
        # Tracking is ambiguous at the pole. Match the original Hero1 top camera.
        camera.rotation_euler = (0,0,0) if name == 'Top' else (center-camera.location).to_track_quat('-Z','Y').to_euler()
        scene.render.resolution_x = scene.render.resolution_y = size
        scene.render.filepath = str(out/(name+'.png'))
        bpy.ops.render.render(write_still=True)
        return [list(row) for row in camera.matrix_world.to_3x3().transposed()]

    poses = {view:render(view, axis, 640) for view,axis in review_views(settings).items()}
    (out/'poses.json').write_text(json.dumps(poses))
    if not settings.get('video'):
        return
    for i in range(72):
        t = i*math.tau/72
        render(f'frames/{i:03}', (math.sin(t),-math.cos(t),.18),480)


def export(job):
    source = Path(job['source'])
    if sha256(source.read_bytes()).hexdigest() != job['sha256']:
        raise ValueError(f'Changed input {source}')
    bpy.ops.wm.open_mainfile(filepath=str(source.resolve()), load_ui=False, use_scripts=False)
    # Appended Blender data carries provenance, even after it becomes fully local.
    weak={item.library_weak_reference.filepath for item in bpy.data.user_map() if item.library_weak_reference}
    external=set(bpy.utils.blend_paths(absolute=False,packed=False))-weak
    if job.get('require_packed') and (external or any(not lib.packed_file for lib in bpy.data.libraries)):
        raise ValueError('请先打包工程外部依赖')
    scene = bpy.context.scene
    scene.unit_settings.scale_length = 1
    layer = bpy.context.view_layer
    for obj in layer.objects:
        obj.select_set(False)
    profile = job['profile']
    for side, config in profile['objects'].items():
        collection = bpy.data.collections.get(config['collection'])
        if not collection:
            raise ValueError(config['collection'])
        meshes = [o for o in collection.all_objects if o.type in ('MESH', 'CURVE') and
                  o.name.startswith(tuple(config.get('prefix', ['']))) and o.name not in config.get('exclude', [])]
        if not meshes:
            raise ValueError(f'Empty selection {source} {side}')
        collection.hide_viewport = False
        layer.update()
        for obj in meshes:
            obj.hide_viewport = obj.hide_select = False
            obj.hide_set(False)
            obj.select_set(True)
        layer.update()
        if set(bpy.context.selected_objects) != set(meshes):
            raise ValueError('Unexpected mesh selection')
        points = [o.matrix_world @ Vector(corner) for o in meshes for corner in o.bound_box]
        bounds = [[fn(axis) for axis in zip(*points)] for fn in (min, max)]
        out = Path(job['out']) / (side+'.glb')
        out.parent.mkdir(parents=True, exist_ok=True)
        bpy.ops.export_scene.gltf(filepath=str(out.resolve()), export_format='GLB', use_selection=True,
                                  export_apply=True, export_animations=False, export_cameras=False,
                                  export_lights=False, export_skins=False, export_image_format='NONE',
                                  export_texcoords=False, export_yup=True)
        out.with_suffix('.json').write_text(json.dumps(dict(bounds=bounds, meshes=len(meshes),
                names=sorted(o.name for o in meshes), blender=bpy.app.version_string)), encoding='utf-8')
        if job.get('capture',{}).get('side') == side:
            capture(scene, meshes, job['capture'], out.parent)
        for obj in meshes:
            obj.select_set(False)


if __name__ == '__main__':
    for item in json.loads(Path(sys.argv[-1]).read_text(encoding='utf-8')):
        export(item)
