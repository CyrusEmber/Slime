"""Open the assembled Hero1 source in background Blender for an independent part build."""
import bpy
from mathutils import Vector

from model_records import Model


# Each entry is one rebuild unit. The right thigh is a preview owned by the skirt.
STAGES = {
    'knee': ('02 | Left knee',),
    'greave': ('04 | Greave.L',),
    'boot': ('05 | Boot.L',),
    'cuisse': ('06 | Cuisse.L',),
    'fauld': ('07 | Fauld', '08 | Fit preview.R'),
    'cuirass': ('09 | Cuirass',),
    'shoulders': ('10 | Pauldrons', '11 | Upper arms'),
}


def setup_studio(scene, stage):
    # The builders translate their input lights relative to the preceding study.
    shifts = {
        'knee': (0, 0, 0), 'greave': (0, 0, 0), 'boot': (0, 0, -.13),
        'cuisse': (0, 0, -.28), 'fauld': (-.059, .0225, .152),
        'cuirass': (-.146, .0205, .282), 'shoulders': (-.146, .0245, .496),
    }
    for obj in list(scene.objects):
        if obj.type == 'LIGHT':
            if (stage == 'knee' and obj.name == 'Area.003') or (
                    stage in ('knee', 'greave') and obj.name == 'Area.004'):
                bpy.data.objects.remove(obj, do_unlink=True)
                continue
            obj.location += Vector(shifts[stage]) - Vector((-.146, .0355, .575))
            if stage == 'knee':
                obj.data.energy /= 1.23
                obj.data.size /= .7
                obj.rotation_euler = (Vector((.1, -.026, .38))-obj.location).to_track_quat('-Z', 'Y').to_euler()
        elif obj.type == 'CAMERA' and (obj.name in ('View.Right', 'View.Top')
                                      or (stage == 'knee' and obj.name == 'Back')):
            bpy.data.objects.remove(obj, do_unlink=True)
    if stage == 'knee':
        scene.render.resolution_x = scene.render.resolution_y = 800
        target = Vector((.1, -.026, .38))
        for name, direction in [('Front', (0,-1,0)), ('Left', (1,0,0)), ('Oblique', (1,-1,0))]:
            cam = scene.objects[name]
            cam.location = target + Vector(direction)
            cam.rotation_euler = (target-cam.location).to_track_quat('-Z', 'Y').to_euler()
            cam.data.ortho_scale = .18


def open_armor(root, stage, *, keep_studio=False):
    if not bpy.app.background:
        raise RuntimeError('Use background Blender for part builds')
    path = root / 'assets/models/source/Hero1-Armor.blend'
    bpy.ops.wm.open_mainfile(filepath=str(path), load_ui=False, use_scripts=False)
    scene = bpy.context.scene
    cap = bpy.data.objects['Knee.Cap.L']
    if len(cap.data.vertices) != 37*55:
        raise ValueError('Incompatible knee loft')
    for unit in reversed(list(STAGES)[list(STAGES).index(stage):]):
        for label in STAGES[unit]:
            collection = bpy.data.collections[label]
            for obj in list(collection.objects):
                if obj == cap:
                    continue
                if len(obj.users_collection) != 1:
                    raise ValueError(f'Shared armor object: {obj.name}')
                bpy.data.objects.remove(obj, do_unlink=True)
            if unit != 'knee':
                bpy.data.collections.remove(collection)
    if stage == 'knee':
        # The knee builder copies this shader and assigns the canonical material names.
        cap.data.materials[0].name = 'Knee loft base'
    if not keep_studio:
        setup_studio(scene, stage)
    bpy.data.orphans_purge(do_recursive=True)
    bpy.context.view_layer.update()
    return scene


def show_original(root, reference):
    """Import the pinned GLB only for the original-model passes, after saving the study."""
    if reference.all_objects:
        raise ValueError('Expected an empty source reference collection')
    path = Model.load(root, 'hero1').source(root, 'original')
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(path))
    added = set(bpy.data.objects) - before
    if not any(o.type == 'MESH' and o.data.polygons for o in added):
        raise ValueError('Missing original Hero1 mesh')
    for obj in added:
        for collection in list(obj.users_collection):
            collection.objects.unlink(obj)
        reference.objects.link(obj)
    reference.hide_viewport = reference.hide_render = False
    bpy.context.view_layer.update()
