"""Capture a Hero01 assembly and its isolated left greave in background Blender."""
from pathlib import Path
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from model_part_capture import PROFILES, capture


def isolate(scene, profile):
    target = Vector(profile['center_mm']) / 1000
    for collection in list(scene.collection.children):
        if collection.name != '04 | Greave.L':
            for obj in list(collection.objects):
                bpy.data.objects.remove(obj, do_unlink=True)
            bpy.data.collections.remove(collection)
    for obj in scene.objects:
        if obj.type == 'LIGHT':
            obj.location += target - Vector((0, .015, .95))
            obj.rotation_euler = (target - obj.location).to_track_quat('-Z', 'Y').to_euler()
    bpy.data.orphans_purge(do_recursive=True)
    bpy.context.view_layer.update()
    assert len([obj for obj in scene.objects if obj.type == 'MESH']) == len(bpy.data.collections['04 | Greave.L'].objects)
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == 'VIEW_3D':
                region = area.spaces.active.region_3d
                region.view_location = target
                region.view_distance = .43
                region.view_rotation = scene.camera.rotation_euler.to_quaternion()
                region.view_perspective = 'ORTHO'


def review(output, encoder, isolated):
    scene = bpy.context.scene
    camera = scene.camera
    profile = PROFILES['hero1/greave_l']
    scene.render.engine = 'CYCLES'
    scene.cycles.use_denoising = True
    scene.cycles.seed = 0
    scene.cycles.samples = 12
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.render.film_transparent = False
    camera.data.shift_x = camera.data.shift_y = 0
    camera.data.type = 'ORTHO'
    if output.exists() or isolated.exists():
        raise FileExistsError((output, isolated))
    isolated.parent.mkdir(parents=True, exist_ok=True)
    for label, direction, center, scale, size in [
        ('Whole', (0, -1, 0), (0, .015, .575), 1.26, (768, 1280)),
        ('Legs', (0, -1, 0), (0, .015, .23), .49, (960, 1120)),
        ('Fit', (1, -.38, .06), (.115, .015, .23), .46, (640, 1120)),
    ]:
        camera.location = Vector(center) + Vector(direction).normalized() * 2
        camera.rotation_euler = (Vector(center) - camera.location).to_track_quat('-Z', 'Y').to_euler()
        camera.data.ortho_scale = scale
        scene.render.resolution_x, scene.render.resolution_y = size
        scene.render.filepath = str(isolated.parent / (label + '.png'))
        bpy.ops.render.render(write_still=True)
    isolate(scene, profile)
    capture(output, profile, encoder)
    for label in ('Whole', 'Legs', 'Fit'):
        (isolated.parent / (label + '.png')).rename(output / (label + '.png'))
    scene.render.resolution_percentage = 100
    scene.cycles.samples = 24
    scene.render.filepath = '//Greave.png'
    bpy.ops.wm.save_as_mainfile(filepath=str(isolated), compress=True)


if __name__ == '__main__':
    destination, ffmpeg, blend = sys.argv[-3:]
    review(Path(destination).resolve(), ffmpeg, Path(blend).resolve())
