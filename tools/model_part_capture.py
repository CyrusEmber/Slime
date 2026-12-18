"""Background Blender capture for isolated parts in a fixed local frame."""
import argparse
import json
import math
import subprocess
import sys
import tempfile
from pathlib import Path

import bpy
from mathutils import Matrix, Vector


PROFILES = {
    'hero1/greave_l': dict(
        reference='hero1_assembly_v1',
        center_mm=(116, 17, 214),
        up=(-.099, -.041, .994),
        front=(.168, -.985, -.024),
        scale_mm=352,
    ),
    'ashen_dawn/greave_l': dict(
        reference='v5',
        center_mm=(118.7, 27.4, 301.8),
        up=(-.1090, -.1320, .9852),
        front=(.0334, -.9911, -.1290),
        scale_mm=480,
    ),
}


ANGLES = {'Front': 0, 'Oblique': 45, 'Side': 90, 'Inner': -90, 'Back': 180}


def capture(folder, profile, encoder=None, views=None):
    scene = bpy.context.scene
    camera = scene.camera
    center = Vector(profile['center_mm']) / 1000
    up = Vector(profile['up']).normalized()
    right = up.cross(Vector(profile['front'])).normalized()
    front = right.cross(up)
    if not right.length:
        raise ValueError('Invalid local camera frame')
    camera.data.type = 'ORTHO'
    camera.data.ortho_scale = profile['scale_mm'] / 1000
    scene.render.resolution_x, scene.render.resolution_y = 480, 960
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = False
    scene.render.image_settings.file_format = 'PNG'
    scene.render.use_persistent_data = True
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 8
    scene.cycles.seed = 0
    prefs = bpy.context.preferences.addons['cycles'].preferences
    if 'OPTIX' in {item[0] for item in prefs.get_device_types(bpy.context)}:
        prefs.compute_device_type = 'OPTIX'
        prefs.refresh_devices()
        if any(device.type == 'OPTIX' for device in prefs.devices):
            for device in prefs.devices:
                device.use = device.type == 'OPTIX'
            scene.cycles.device = 'GPU'

    def render(angle, path):
        direction = front * math.cos(angle) + right * math.sin(angle)
        camera.matrix_world = Matrix((up.cross(direction), up, direction)).transposed().to_4x4()
        camera.location = center + direction
        scene.render.filepath = str(path)
        bpy.ops.render.render(write_still=True)

    folder.mkdir(parents=True, exist_ok=False)
    (folder / 'camera.json').write_text(json.dumps(profile, indent=2), encoding='utf-8')
    for label, degrees in ANGLES.items():
        if views is not None and label not in views:
            continue
        render(math.radians(degrees), folder / (label + '.png'))
    if encoder is None:
        return
    scene.render.resolution_percentage = 60
    scene.cycles.samples = 4
    with tempfile.TemporaryDirectory() as temporary:
        frames = Path(temporary)
        for index in range(72):
            render(math.tau * index / 72, frames / f'{index:03}.png')
        subprocess.run([encoder, '-loglevel', 'error', '-framerate', '18', '-i', str(frames / '%03d.png'),
                        '-c:v', 'libx264', '-crf', '15', '-pix_fmt', 'yuv420p', '-movflags', '+faststart',
                        str(folder / 'motion.mp4')], check=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('profile', choices=PROFILES)
    parser.add_argument('folder', type=Path)
    parser.add_argument('--view', action='append', type=str.title, choices=ANGLES,
                        help='Render only this view (repeatable, default all five)')
    parser.add_argument('--ffmpeg', nargs='?', const='ffmpeg', metavar='PATH',
                        help='Also render a turntable using FFmpeg (defaults to PATH lookup)')
    args = parser.parse_args(sys.argv[sys.argv.index('--') + 1:])
    if not bpy.app.background or not bpy.data.filepath:
        parser.error('Open the isolated part .blend in background Blender')
    capture(args.folder.resolve(), PROFILES[args.profile], args.ffmpeg, args.view)
