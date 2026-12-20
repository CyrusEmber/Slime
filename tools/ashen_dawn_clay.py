"""Fit the two untextured Morning Wings armor studies in the saved A-pose studio.

Use make_part() for a single region or assemble() to load the reviewed meshes
verbatim. All authoring coordinates are millimetres left, forward and down.
"""
from hashlib import sha256
from math import pi
from pathlib import Path
import sys

import bpy
import numpy as np
from mathutils import Vector
from numpy import cos, exp, sin

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ashen_dawn_clay_head import helmet
from ashen_dawn_clay_skirt import fauld, tassets
from ashen_dawn_clay_wing import left, right
from ashen_dawn_clay_arm import upper_arms, forearms
from ashen_dawn_clay_hand import hands
from ashen_dawn_clay_leg import cuisses, knees
from ashen_dawn_clay_calf import greaves
from ashen_dawn_clay_foot import boots
from ashen_dawn_cuirass import clay
from ashen_dawn_form import Armor, ease, grid, mix, sample, unit, xyz
from model_views import AXES


ROOT = Path(__file__).resolve().parents[1]
STORE = ROOT/'production/.local/ashen_dawn'
STUDIO = 'a475fc776481065c01e20888ddc3763738b104d6a90fc717234edd18499207dc'
CHEST = '5aaf53e6771317334fb3765ced6a87a53cd7c5566c3a1d58c84de7247ff4204c'
REGIONS = {
    'helmet': '01   Helm', 'gorget': '02   Gorget', 'cuirass': '03   Cuirass',
    'shoulder_l': '04   Pauldron.L', 'shoulder_r': '04   Pauldron.R',
    'fauld': '06   Fauld',
    **{part+'_'+side.lower(): label+'.'+side for side in 'LR' for part, label in [
        ('rerebrace', '05   Rerebrace'), ('cuisse', '07   Cuisse'), ('knee', '08   Knee'),
        ('greave', '09   Greave'), ('boot', '10   Sabaton'), ('tassets', '11   Tassets'),
        ('vambrace', '12   Vambrace'), ('gauntlet', '13   Gauntlet')]},
}
SHIN = '11 | Ashen Dawn - Greave plates.L'


def pinned(part, version, expected):
    path = STORE/part/version/'model.blend'
    if not bpy.app.background or sha256(path.read_bytes()).hexdigest() != expected:
        raise ValueError(f'Expected pinned {part} {version} in background Blender')
    return path


def group_name(part):
    return SHIN if part == 'greave_l' else REGIONS[part]


def drop(group):
    for obj in list(group.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.collections.remove(group)


def studio(stage, remove):
    if stage not in (1, 2):
        raise ValueError('Expected clay pass 1 or 2')
    path = pinned('assembly', 'v2', STUDIO)
    bpy.ops.wm.open_mainfile(filepath=str(path), load_ui=False, use_scripts=False)
    for part in remove:
        drop(bpy.data.collections[REGIONS[part]])
    bpy.data.orphans_purge(do_recursive=True)
    scene = bpy.context.scene
    scene.name = f'Morning Wings | clay {stage}'
    scene['studio_parent'] = 'ashen_dawn/assembly/v2'
    scene['cuirass'] = 'ashen_dawn/cuirass/v6'
    scene['review'] = f'Silver-HD + Morning Wings | clay {stage} | rest | pending'
    scene['clay_pass'] = stage
    return scene


def include(part, version, expected):
    path = pinned(part, version, expected)
    with bpy.data.libraries.load(str(path), link=False) as (_, dst):
        dst.collections = [group_name(part)]
    group = dst.collections[0]
    group.name = REGIONS[part]
    bpy.context.scene.collection.children.link(group)
    group['source_version'] = f'ashen_dawn/{part}/{version}'
    group['source_sha256'] = expected
    return group


def materials():
    shell = clay('Clay | shell', .19, .29)
    turn = clay('Clay | turn', .255, .31)
    recess = clay('Clay | recess', .05, .76)
    inset = clay('Clay | side inset', .047, .78)
    shadow = clay('Clay | shadow', .018, .86)
    return [shell, turn, turn, shell, recess, inset, shadow, shell, shell]


class Study(Armor):
    def __init__(self, stage):
        super().__init__(2, materials())
        self.detail = stage == 2

    def sweep(self, skin, name, u, v, width, height, *, metal=0, fade=.14):
        """Tapered, low, chamfered relief. Only the feet enter the parent shell."""
        p, n = skin.at(u, v)
        along = np.gradient(p, axis=0)
        across = unit(np.cross(n, along))
        up = unit(np.cross(along, across))
        section = [(-.5, -.33), (-.495, .025), (-.46, .23), (-.37, .47),
                   (-.14, .89), (-.055, .98), (0, 1), (.075, .96),
                   (.4, .39), (.495, .045), (.5, -.33), (0, -.50)]
        t = np.linspace(0, 1, len(p))
        taper = .075 + .925*ease(np.minimum(t, 1-t)/fade)
        w, h = (width*taper)[:, None], (height*taper)[:, None]
        path = np.stack([p + across*(x*w) + up*(y*h) for x, y in section], axis=1)
        return self.solid(name, path, metal, 'inlay', skin)


def gorget(suit):
    suit.begin(REGIONS['gorget'])
    # Both lips follow the same angular field and tuck under the previous turn.
    t, u = grid(41, 192, True)
    a = (u-.5)*2*pi
    c, s = cos(a), sin(a)
    q = (np.sqrt(s*s+.0012)-np.sqrt(.0012))/(np.sqrt(1.0012)-np.sqrt(.0012))
    front = np.maximum(c, 0)
    rear = np.maximum(-c, 0)
    for j in range(2):
        v = j+t
        h = 218+29*v-8*j*(1-t)
        h = h+(1-q)*(np.where(c>0, 37+3.8*v, 15+1.8*v))-3.4*s*s*rear
        w = 55+8*v+2.2*v*v+2.6*t-5.0*j*(1-t)
        f = 70.7+10.5*v+1.2*v*v+2.4*t-5.6*j*(1-t)
        b = 69.8+10*v-1.4*v*v+2.4*t-4.9*j*(1-t)
        if suit.detail:
            h += 2.1*t*j*s*s + 1.4*(1-q)*front
            f -= 2.2*j*t
            b -= 1.9*j*t
        d = -1+f*front-b*rear+(3+v)*c*exp(-q*9)
        shell = suit.plate(f'Gorget {j+1}', xyz(w*s, d, h), 2.35)
        if not j:
            suit.edge(shell, 'Throat return', 0, 2.52)
        suit.edge(shell, f'Collar fold {j+1}', width=3.2+.32*j)
        if suit.detail:
            suit.edge(shell, f'Collar fillet {j+1}', .858, 1.13, height=.37, metal=7)
            for sign in (-1, 1):
                suit.stud(shell, f'Collar pin {sign} {j}', .5+sign*(.277+.01*j), .59, 2, 1.05)


BUILDERS = {'gorget': gorget, 'helmet': helmet, 'fauld': fauld, 'tassets': tassets, 'shoulder_l': left, 'shoulder_r': right, 'rerebrace': upper_arms, 'vambrace': forearms, 'gauntlet': hands, 'cuisse': cuisses, 'knee': knees, 'greave': greaves, 'boot': boots}


def study(stage, keys):
    """Build local fittings with adjacent pieces at their current positions."""
    chosen = [p for p in REGIONS if p in keys or p[:-2] in keys]
    scene = studio(stage, chosen+['cuirass'])
    suit = Study(stage)
    for obj in scene.objects:
        if obj.type == 'MESH':
            for i, m in enumerate(suit.materials):
                obj.data.materials[i] = m
    include('cuirass', 'v6', CHEST)
    for key in keys:
        BUILDERS[key](suit)
    bpy.context.view_layer.update()
    return scene


def frame(scene, part, capture):
    center = Vector(capture['center_mm'])/1000
    scale = capture['scale_mm']/1000
    for obj in list(scene.objects):
        if obj.type == 'CAMERA' and obj != scene.camera:
            bpy.data.objects.remove(obj, do_unlink=True)
    camera = scene.camera
    camera.name = 'Front'
    camera.location = center + Vector((0, -5, 0))
    camera.rotation_euler = (center-camera.location).to_track_quat('-Z', 'Y').to_euler()
    camera.data.type = 'ORTHO'
    camera.data.ortho_scale = scale
    scene.render.resolution_x, scene.render.resolution_y = capture['size']
    scene.render.resolution_percentage = 100
    scene.view_settings.exposure = capture['exposure']
    scene['armor_part'] = part
    for area in bpy.context.screen.areas:
        if area.type != 'VIEW_3D':
            continue
        space = area.spaces.active
        space.shading.type = 'SOLID'
        space.shading.color_type = 'MATERIAL'
        space.overlay.show_overlays = False
        space.clip_start = .001
        view = space.region_3d
        view.view_location = center
        view.view_rotation = Vector(AXES['Front']).to_track_quat('Z', 'Y')
        view.view_distance = 1.5*scale
        view.view_perspective = 'ORTHO'
    bpy.data.orphans_purge(do_recursive=True)
    bpy.context.view_layer.update()


def make_part(part, stage, capture):
    key = part if part in BUILDERS else part[:-2]
    scene = studio(stage, REGIONS)
    suit = Study(stage)
    BUILDERS[key](suit)
    for group in list(bpy.data.collections):
        if group.name in REGIONS.values() and group.name != REGIONS[part]:
            drop(group)
    group = bpy.data.collections[REGIONS[part]]
    group.name = group_name(part)
    scene.name = f'{part} | clay {stage}'
    scene['assembly_collection'] = REGIONS[part]
    frame(scene, part, capture)
    return scene


def assemble(stage, sources, capture, part='assembly'):
    if part in ('assembly', 'whole'):
        expected = set(REGIONS)
    elif part == 'leg_l':
        expected = {'cuisse_l', 'knee_l', 'greave_l', 'boot_l'}
    else:
        raise ValueError(part)
    if set(sources) != expected or ('cuirass' in sources and tuple(sources['cuirass']) != ('v6', CHEST)):
        raise ValueError('Incomplete or mixed assembly')
    scene = studio(stage, REGIONS)
    for region, (version, fingerprint) in sources.items():
        include(region, version, fingerprint)
    frame(scene, part, capture)
    return scene
