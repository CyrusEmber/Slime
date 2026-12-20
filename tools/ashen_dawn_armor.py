"""Build the two local Ashen Dawn armor studies from the selected Blender files.

Run in the project root with Blender -b --factory-startup --disable-autoexec
--python-exit-code 1 -P tools/ashen_dawn_armor.py -- <1|2> <new.blend>.
For a portable review use -- compare <01.blend> <02.blend> <new.blend>.
"""
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ashen_dawn_form import Armor, SOURCES, collection


def finish(name, color, metal, roughness, grain=0):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1)
    mat.metallic, mat.roughness = metal, roughness
    mat.use_nodes = True
    tree = mat.node_tree
    bsdf = next(n for n in tree.nodes if n.type == 'BSDF_PRINCIPLED')
    bsdf.inputs['Base Color'].default_value = mat.diffuse_color
    bsdf.inputs['Metallic'].default_value = metal
    bsdf.inputs['Roughness'].default_value = roughness
    if not grain:
        return mat

    def node(kind, title, pos, *links, **inputs):
        n = tree.nodes.new('ShaderNode'+kind)
        n.label, n.location = title, pos
        for key, socket in links:
            tree.links.new(socket, n.inputs[key])
        for key, value in inputs.items():
            n.inputs[key].default_value = value
        return n

    p = node('TexCoord', 'Local metres', (-1300, 0)).outputs['Object']
    m = node('Mapping', 'Brushing', (-1070, -100), ('Vector', p),
             Scale=(.16, .18, 1.0) if metal else (1, 1, 1), Rotation=(.06, .08, -.14))
    scratch = node('TexNoise', 'Satin grain', (-810, -180), ('Vector', m.outputs[0]),
                   Scale=2300 if metal else 680, Detail=2.1, Roughness=.53, Distortion=.21).outputs['Fac']
    temper = node('TexNoise', 'Temper', (-810, 245), ('Vector', p),
                  Scale=42, Detail=3.3, Roughness=.54).outputs['Fac']
    tint = node('ValToRGB', 'Alloy variation', (-535, 425), ('Fac', temper))
    for e, pos, k in zip(tint.color_ramp.elements, (.26, .74), (1-grain, 1+grain)):
        e.position, e.color = pos, (*[c*k for c in color], 1)
    tree.links.new(tint.outputs['Color'], bsdf.inputs['Base Color'])
    polish = node('MixRGB', 'Polish', (-530, 95), ('Color1', temper), ('Color2', scratch), Fac=.68)
    spread = node('MapRange', 'Lustre', (-260, 120), ('Value', polish.outputs[0]))
    for key, value in [('From Min', .20), ('From Max', .8),
                       ('To Min', roughness-grain*.45), ('To Max', roughness+grain*.45)]:
        spread.inputs[key].default_value = value
    tree.links.new(spread.outputs[0], bsdf.inputs['Roughness'])
    bump = node('Bump', 'Brushed finish', (-260, -225), ('Height', scratch),
                Strength=.20, Distance=.000068 if metal else .00032)
    tree.links.new(bump.outputs[0], bsdf.inputs['Normal'])
    return mat


def palette(fine):
    return [
        finish('01   Moon silver', (.388, .362, .344), .89, .327 if fine else .37, .087*fine),
        finish('02   Dawn gold', (.96, .545, .162), .84, .277, .11*fine),
        finish('03   Polished bevel', (.97, .687, .326), .88, .215, .05*fine),
        finish('04   Bronze recess', (.27, .103, .022), .77, .365, .13*fine),
        finish('05   Plate underside', (.166, .136, .117), .68, .405, .12*fine),
        finish('06   Joint leather', (.048, .033, .026), 0, .54, .24*fine),
        finish('07   Visor shadow', (.008, .006, .005), 0, .94),
        finish('08   Satin bevel', (.68, .641, .585), .90, .265, .075*fine),
        finish('09   Recessed steel', (.321, .277, .237), .85, .373, .1*fine),
    ]


# The same lens, aim and azimuth in both studies, independent of mesh bounds.
# Centres are in left / forward / down millimetres. A positive azimuth is left.
VIEWS = [
    ('Front', 0, 0, 772, 0, 0, 1660),
    ('Right quarter', 0, 0, 772, -39, 6, 1660),
    ('Right', 0, 0, 772, -90, 0, 1660),
    ('Rear quarter', 0, 0, 772, -135, 7, 1660),
    ('Back', 0, 0, 772, 180, 0, 1660),
    ('Left', 0, 0, 772, 90, 0, 1660),
    ('Left quarter', 0, 0, 772, 37, 5, 1660),
    ('High', 0, 0, 772, -28, 32, 1660),
    ('Low', 0, 0, 772, 29, -18, 1660),
    ('Helm', 0, 15, 154, 13, 3, 383),
    ('Gorget', 0, 8, 255, 17, -12, 386),
    ('Cuirass', 0, 15, 440, -8, 2, 625),
    ('Pauldron.L', 146, -4, 310, 25, 11, 495),
    ('Pauldron.R', -173, -8, 245, -18, 7, 678),
    ('Rerebrace.L', 188, -19, 492, 61, 3, 496),
    ('Rerebrace.R', -188, -19, 492, -61, 3, 496),
    ('Fauld', 15, 6, 684, 9, 3, 771),
    ('Cuisse.L', 79, 0, 844, 6, 6, 485),
    ('Cuisse.R', -79, 0, 844, -6, 6, 485),
    ('Knee.L', 104, 18, 1021, 22, 0, 371),
    ('Knee.R', -104, 18, 1021, -22, 0, 371),
    ('Greave.L', 116, 0, 1223, 33, 2, 553),
    ('Greave.R', -116, 0, 1223, -33, 2, 553),
    ('Sabaton.L', 140, 27, 1467, 42, 23, 436),
    ('Sabaton.R', -140, 27, 1467, -42, 23, 436),
    ('Tassets.L', 116, 0, 766, 25, 1, 526),
    ('Tassets.R', -116, 0, 766, -25, 1, 526),
    ('Vambrace.L', 243, -14, 630, 29, 6, 366),
    ('Vambrace.R', -243, -14, 630, -29, 6, 366),
    ('Gauntlet.L', 283, 19, 783, 73, 3, 269),
    ('Gauntlet.R', -283, 19, 783, -73, 3, 269),
    ('Rear crest', 0, -15, 163, 161, 19, 445),
    ('Right return', -163, -21, 229, -142, 19, 640),
    ('Back plates', 0, -10, 569, 180, 0, 929),
    ('Wrist and palm', 289, 11, 756, -45, -20, 330),
    ('Knee and calf', 107, 0, 1103, 108, 0, 535),
    ('Heel and sole', 139, 38, 1466, 134, -16, 480),
]


def cameras(scene, rig, paired):
    for index, (name, x, d, h, az, el, scale) in enumerate(VIEWS):
        a, b = np.radians((az, el))
        axis = Vector((np.sin(a)*np.cos(b), -np.cos(a)*np.cos(b), np.sin(b)))
        data = bpy.data.cameras.new(f'{index+1:02d} | {name}')
        data.type, data.ortho_scale = 'ORTHO', scale*.001
        data.passepartout_alpha = .95
        cam = bpy.data.objects.new(data.name, data)
        rig.objects.link(cam)
        cam.location = Vector((x*.001, -d*.001, 1.545-h*.001))+3*axis
        cam.rotation_euler = (-axis).to_track_quat('-Z', 'Y').to_euler()
        marker = scene.timeline_markers.new(name, frame=1+index*(2 if paired else 1))
        marker.camera = cam
        if not index:
            scene.camera = cam
    scene.frame_end = len(VIEWS)*(2 if paired else 1)
    scene.frame_start = 1
    scene.frame_set(1)


def studio(scene, paired=False):
    rig = collection('00   Studio')
    scene.world = bpy.data.worlds.new('Pearl grey')
    scene.world.color = (.089, .083, .08)
    scene.view_settings.view_transform = 'AgX'
    scene.view_settings.look = 'AgX - Medium High Contrast'
    scene.view_settings.exposure = -.79
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 32
    scene.cycles.max_bounces = 4
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 1080, 2160
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.render.filepath = '//Ashen-Dawn-'
    target = Vector((0, 0, .7725))

    def place(data, position):
        ob = bpy.data.objects.new(data.name, data)
        rig.objects.link(ob)
        ob.location = position
        ob.rotation_euler = (target-ob.location).to_track_quat('-Z', 'Y').to_euler()
        return ob

    for name, pos, energy, w, h, color in [
        ('Silk', (-1.10, -1.45, 2.25), 86, 1.15, 2.35, (1, .931, .854)),
        ('Window', (1.55, -.82, 1.35), 62, .77, 2.5, (.879, .924, 1)),
        ('Crown', (.12, .34, 2.87), 81, 1.15, .98, (1, .968, .916)),
        ('Sunrise', (-1.14, 1.2, 1.66), 91, .72, 2.5, (1, .793, .61)),
        ('Rim', (.98, 1.1, 1.03), 54, .43, 2.15, (.87, .946, 1)),
        ('Bounce', (.21, -1.31, -.45), 40, 1.72, .81, (1, .843, .72)),
        ('Heel', (-.22, 1.31, -.28), 36, 1.34, .72, (1, .902, .82)),
    ]:
        light = bpy.data.lights.new(name, 'AREA')
        light.energy, light.color = energy, color
        light.shape, light.size, light.size_y = 'RECTANGLE', w, h
        place(light, pos)
    cameras(scene, rig, paired)
    rig.hide_select = True
    for area in bpy.context.screen.areas:
        if area.type == 'VIEW_3D':
            space = area.spaces.active
            space.overlay.show_overlays = False
            space.overlay.show_extras = False
            space.shading.color_type = 'MATERIAL'
            space.shading.studio_light = 'paint.sl'
            space.shading.show_cavity = True
            space.shading.cavity_type = 'WORLD'
            space.shading.curvature_ridge_factor = .75
            space.region_3d.view_location = target
            space.region_3d.view_distance = 2.32
            space.region_3d.view_rotation = scene.camera.rotation_euler.to_quaternion()
            space.region_3d.view_perspective = 'CAMERA'
            space.region_3d.view_camera_zoom = 0


def start(stage):
    if not bpy.app.background or stage not in (1, 2):
        raise ValueError('Use background Blender and choose round 1 or 2')
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.name = f'Ashen Dawn | Study {stage:02d}'
    scene['working_sources'] = ', '.join(f'{k} {v[0]}' for k, v in SOURCES.items())
    scene['review'] = 'Silver-HD / A pose / draft'
    scene['armor_study'] = stage
    studio(scene)
    return Armor(stage, palette(stage == 2))


def build(stage):
    import ashen_dawn_lower as lower
    import ashen_dawn_shoulders as shoulders
    import ashen_dawn_upper as upper

    suit = start(stage)
    upper.helmet(suit)
    upper.gorget(suit)
    upper.cuirass(suit)
    shoulders.left(suit)
    shoulders.right(suit)
    upper.upper_arms(suit)
    lower.fauld(suit)
    lower.cuisses(suit)
    lower.knees(suit)
    lower.greaves(suit)
    lower.boots(suit)
    lower.tassets(suit)
    upper.forearms(suit)
    upper.hands(suit)
    bpy.context.view_layer.update()


def review_display():
    """Use a bright solid view for inspection. Cycles still reads the original nodes."""
    for area in bpy.context.screen.areas:
        if area.type != 'VIEW_3D':
            continue
        shading = area.spaces.active.shading
        shading.light = 'MATCAP'
        shading.studio_light = 'pearl.exr'
        shading.show_specular_highlight = False
        shading.show_object_outline = False
    for mat in bpy.data.materials:
        if mat.name.startswith('01   Moon silver'):
            mat.diffuse_color = (.72, .686, .646, 1)
        elif mat.name.startswith('02   Dawn gold'):
            mat.diffuse_color = (.96, .44, .088, 1)


def compare(studies):
    """Pack both studies into an independent camera-matched inspection copy."""
    if not bpy.app.background or len(studies) != 2:
        raise ValueError('Two studies are required in background Blender')
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.name = 'Ashen Dawn | 01 odd - 02 even'
    scene.render.fps = 1
    scene.sync_mode = 'NONE'
    studio(scene, paired=True)
    for index, path in enumerate(studies, 1):
        tag = f'{index:02d} | '
        group = bpy.data.collections.new(tag+'Armor')
        with bpy.data.libraries.load(str(Path(path).resolve()), link=False) as (src, dst):
            dst.collections = [s for s in src.collections if not s.startswith('00 ')]
        if len(dst.collections) != 22:
            raise ValueError('Expected all 22 armor regions')
        for c in dst.collections:
            c.name = tag+c.name
            group.children.link(c)
            for ob in c.objects:
                ob.name = tag+ob.name
                ob.data.name = ob.name
                if 'seat' in ob:
                    ob['seat'] = tag+ob['seat']
        root = bpy.data.objects.new(tag+('Form' if index == 1 else 'Finish'), None)
        root.instance_type = 'COLLECTION'
        root.instance_collection = group
        root.empty_display_size = .01
        scene.collection.objects.link(root)
        for frame in range(1, scene.frame_end+1):
            root.hide_render = root.hide_viewport = (frame-index) % 2 != 0
            root.keyframe_insert(data_path='hide_viewport', frame=frame)
            root.keyframe_insert(data_path='hide_render', frame=frame)
    scene.frame_set(2)
    review_display()
    bpy.context.view_layer.update()


def save(destination):
    path = Path(destination).resolve()
    if path.suffix.lower() != '.blend' or path.exists():
        raise ValueError('A new .blend path is required')
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.data.orphans_purge(do_recursive=True)
    status = bpy.ops.wm.save_as_mainfile(filepath=str(path), compress=True)
    if 'FINISHED' not in status:
        raise ValueError(f'Could not save {path}')


if __name__ == '__main__':
    task, *inputs, output = sys.argv[sys.argv.index('--')+1:]
    if task == 'compare':
        compare(inputs)
    elif not inputs:
        build(int(task))
    else:
        raise ValueError('Expected a study number and a new output path')
    save(output)
