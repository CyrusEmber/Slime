"""Build the Hero1 armor candidates to match greave_l/v9, preserving each part's rig.

Run from the Slime root, in a fresh output folder (no drafts or releases are written):
    blender -b --factory-startup --disable-autoexec --python-exit-code 1 \
        -P tools/hero1_armor_finish.py -- <output-folder> [part ...]

The paths below refer to vertex rows on these specific lofts. A later retopology
needs new landmarks. Check the pinned snapshot digests before using any indices.
"""
import hashlib
import json
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/'tools'))
from hero1_armor_detail import (Marks, Plate, Surface, crest, distance, fade, points, put,
                                tie_in, tree, wear_mesh, widen)


BASE = {'helmet': 'v9', 'cuirass': 'v2', 'shoulder_r': 'v44', 'arms': 'v14',
        'hands': 'v7', 'fauld': 'v3', 'cuisse': 'v2', 'knee': 'v3', 'boot': 'v2'}
MODEL = ROOT/'production/models/hero1/parts'


def source(part, version):
    home = MODEL.parent/'assembly' if part == 'assembly' else MODEL/part
    file = ROOT/'production/.local/hero1'/part/version/'model.blend'
    if not file.exists():
        file = home/'latest/model.blend'
    record = json.loads((home/'history'/version/'version.json').read_text('utf8'))
    if hashlib.sha256(file.read_bytes()).hexdigest() != record['inputs']['blend_sha256']:
        raise ValueError(f'Expected the {part}/{version} snapshot')
    return file


def satin(mat, color, metallic, roughness, variation, spread):
    nodes = mat.node_tree.nodes
    nodes['Principled BSDF'].inputs['Metallic'].default_value = metallic
    mat.metallic = metallic
    mat.roughness = roughness
    mat.diffuse_color = (*color, 1.)
    ramp = nodes['Color Ramp'].color_ramp.elements
    for stop, gain in zip(ramp, [1-variation, 1+variation], strict=True):
        stop.color = (*(c*gain for c in color), 1.)
    nodes['Map Range'].inputs['To Min'].default_value = roughness-spread
    nodes['Map Range'].inputs['To Max'].default_value = roughness+spread


def pauldron_metal(mat):
    # Keep the two custom normals, inlay masks, and rolled return of the double wing.
    nodes = mat.node_tree.nodes
    mat.diffuse_color = (.084, .061, .046, 1.)
    mat.metallic, mat.roughness = .881, .485
    finish = nodes['Group.001'].node_tree.nodes
    for name, low, high in [('Map Range', .296, .65), ('Map Range.001', .061, .101),
                            ('Map Range.003', .881, .903), ('Map Range.004', .485, .337),
                            ('Map Range.005', -.072, .072)]:
        offset = 'From ' if name == 'Map Range' else 'To '
        finish[name].inputs[offset+'Min'].default_value = low
        finish[name].inputs[offset+'Max'].default_value = high
    finish['Mix (Legacy)'].inputs[1].default_value = (.69, .313, .081, 1.)
    finish['Math'].inputs[1].default_value = .061/.084
    finish['Math.001'].inputs[1].default_value = .046/.084
    # The signed distances for the chased ribs are painted on the continuous shell.
    for group in [nodes, nodes['Group'].node_tree.nodes]:
        for node in group:
            if node.type == 'MATH' and node.operation == 'SUBTRACT':
                a = node.inputs[0]
                if not a.is_linked and 1.5 < a.default_value < 7:
                    a.default_value *= 1.13 if a.default_value > 4 else 1.21


def finish_materials():
    # Append, never link. The working file must also open without the greave library.
    names = ['Joint shadow', 'Honed lip', 'Burnished joint', 'Oxidised inset']
    with bpy.data.libraries.load(str(source('greave_l', 'v9')), link=False) as (_, dst):
        dst.materials = ['H1 · Greave.L | '+name for name in names]
        dst.node_groups = ['H1 | Greave.L satin grain']
    grain = dst.node_groups[0]
    grain.name = 'H1 | V9 satin grain'
    for m, name in zip(dst.materials, names):
        m.name = 'H1 | '+name
    for mat in bpy.data.materials:
        if not mat.users or not mat.node_tree:
            continue
        name = mat.name.split(' | ')[-1]
        nodes = mat.node_tree.nodes
        if name == 'Fluted steel and gold':
            pauldron_metal(mat)
            wear = nodes['Group.002']
        elif name == 'Steel':
            satin(mat, (.084, .061, .046), .881, .485, .206, .072)
            nodes['Mapping'].inputs['Rotation'].default_value = (.11, .19, .075)
            nodes['Mapping'].inputs['Scale'].default_value = (1, 1, .088)
            nodes['Noise Texture'].inputs['Scale'].default_value = 1050
            nodes['Noise Texture'].inputs['Distortion'].default_value = .145
            nodes['Noise Texture.001'].inputs['Scale'].default_value = 50
            nodes['Mix (Legacy)'].inputs[0].default_value = .64
            nodes['Bump'].inputs['Distance'].default_value = .00016
            nodes['Bump.001'].inputs['Strength'].default_value = .176
            wear = nodes['Group']
        elif name == 'Inlay':
            satin(mat, (.764, .350, .081), .91, .343, .155, .056)
            continue
        elif name == 'Rolled gold':
            satin(mat, (.69, .313, .081), .903, .337, .138, .060)
            continue
        elif name == 'Bevel':
            satin(mat, (.924, .568, .234), .906, .284, .069, .039)
            continue
        else:
            continue
        wear.node_tree = grain
        wear.inputs['Wear'].default_value = .72 if 'Knee' in mat.name else 1.
        if not all(s.is_linked for s in wear.inputs[:3]) or not wear.outputs[0].is_linked:
            raise ValueError(f'Disconnected material {mat.name}')
    return dst.materials


def helmet(objects, metals):
    rays = []
    for obj in objects:
        key = obj.name.split('.')[1] if obj.name.startswith('Helm.') else ''
        if key in ('Crest', 'Flare', 'Temple', 'BrowRay', 'CrownRay', 'Nape',
                   'Occiput', 'Spur', 'Hook'):
            main = key in ('Temple', 'Flare', 'CrownRay')
            width = 1.09 if key == 'Crest' else 1.32 if main else 1.19
            widen(obj, 7, width, 1+(width-1)*.84)
            if key not in ('Spur', 'Hook'):
                rays.append(obj)
    i, j = np.indices((101, 201))
    arc = abs(j-100)
    shell = Plate(bpy.data.objects['Helm.Crown'], 101, 201)
    # Nape joint sweeps from the cheek opening around the occiput.
    seam = np.interp(arc, [0, 14, 32, 49, 62, 74, 88, 100],
                          [84.2, 82.7, 79, 74, 68, 59, 43, 28])
    shell.add(distance(shell.grid, i-seam), .83, fade((98-arc)/7))
    # The cap panel meets the two temples above the face opening.
    brow = np.interp(arc, [0, 22, 42, 57, 72, 80, 96], [22, 23.7, 28, 34, 44, 52, 65])
    shell.add(distance(shell.grid, i-brow), .69, fade((seam-i+1)/3))
    shell.apply(metals, rays)


def cuirass(objects, metals):
    for side in ('Breast', 'Back'):
        shell = bpy.data.objects[side+'.Shell']
        # Return to the original centerline height under the lower gorget.
        crest(shell, 96, 161, 80, 1.23, .30, 10)
        pins = [o for o in objects if o.name.startswith(side+'.InlayPin')]
        ribs = [o for o in objects if o.name.startswith(
            tuple(side+'.'+kind for kind in ('Ray', 'Branch', 'Sweep')))]
        for obj in ribs:
            last = obj.name.split('.')[-1]
            ray = int(last) % 7 if last.isdigit() else 0
            main = 'Sweep' in obj.name or ('Ray' in obj.name and ray < 3)
            widen(obj, 5, 1.33 if main else 1.19, 1.37 if main else 1.26, pins=pins)
        i, j = np.indices((123, 161))
        x = abs(j-80)
        plate = Plate(shell, 123, 161)
        # Plackart to breast and lumbar joint. Return into the side closure.
        waist = np.interp(x, [0, 9, 21, 36, 51, 64, 74, 80],
                            [22.4, 24.8, 28.9, 34.3, 36, 34, 30.2, 28])
        if side == 'Back':
            waist = waist-3.8+5.6*fade((x-44)/34)
        plate.add(distance(plate.grid, i-waist), 1.03, fade((80-x)/2))
        # Scapular and clavicle returns end at the armhole binding.
        saddle = np.interp(x, [0, 9, 22, 38, 55, 68, 80],
                            [72.6, 76, 81.4, 84.1, 80.2, 72, 62] if side == 'Breast' else
                            [86.8, 86.3, 84.5, 79.2, 71.3, 64, 59])
        plate.add(distance(plate.grid, i-saddle), .88, fade((77-x)/3))
        plate.apply(metals, ribs)


def shoulder(objects, metals):
    obj = bpy.data.objects['Pauldron.R']
    p = Plate(obj, len(obj.data.vertices), 1)
    x, y, z = p.p.T
    # Join the flying wing to the saddle, continuing over the crown to the back.
    outward = np.sum(p.n*np.stack([np.zeros_like(x), y-2, z-926], axis=1), axis=1)
    hinge = np.interp(z, [899, 914, 940, 958, 980, 1001, 1025, 1060],
                         [224, 214, 193, 182, 172, 168, 172, 189])
    exposed = fade((outward-9)/22)*fade((z-927-1.3*np.sign(y))/4.5)
    p.add(((-x-hinge)*.91)[:, None], .83, exposed[:, None])
    p.apply(metals)


def arms(objects, metals):
    for side in ('.L', '.R'):
        for name in ('Dorsal', 'Volar'):
            dorsal = name == 'Dorsal'
            plate = Plate(bpy.data.objects['Vambrace.'+name+side], 71, 87)
            ribs = []
            for obj in objects:
                if not obj.name.startswith('Vambrace.') or not obj.name.endswith(side):
                    continue
                if len(obj.data.vertices) != 567 or ('Volar' not in obj.name) != dorsal:
                    continue
                main = 'Spine' in obj.name
                widen(obj, 7, 1.46 if main else 1.26, 1.34 if main else 1.23)
                ribs.append(obj)
            if dorsal:
                for rib in ribs:
                    if rib.name.startswith(('Vambrace.Branch', 'Vambrace.Dorsal.Chevron')):
                        tie_in(rib, bpy.data.objects['Vambrace.Spine'+side])
            i, j = np.indices((71, 87))
            # Two mating half shells share the same height at the side closures.
            arch = np.interp(abs(j-43), [0, 6, 13, 22, 34, 43],
                             [47.4, 45, 41.8, 37, 32.5, 31.5] if dorsal else
                             [39.8, 39, 37.6, 35, 32.5, 31.5])
            plate.add(distance(plate.grid, i-arch), .78, fade((40-abs(j-43))/2))
            plate.apply(metals, ribs)
        elbow = bpy.data.objects['Couter'+side]
        crest(elbow, 70, 192, 103, 1.25, .19, 7)
        i, j = np.indices((70, 192))
        guard = Plate(elbow, 70, 192)
        # The side returns of the pointed elbow cap stop at its two rolled rims.
        field = abs(j-103) - (38.5+5.3*np.cos(np.pi*(i-7)/54))
        guard.add(distance(guard.grid, field), .69, fade((i-5)/3)*fade((64-i)/3))
        guard.apply(metals)


def return_caps(obj):
    # A single concave cap bridged across several knuckles. Pair the outside
    # and inside samples along their actual U-shaped edge without moving them.
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    for f in [f for f in bm.faces if len(f.verts) > 60]:
        count = len(f.verts)
        slot = f.material_index
        row = sorted(f.verts, key=lambda v: v.index)
        reverse = row[0] != f.verts[(list(f.verts).index(row[1])-1) % count]
        bm.faces.remove(f)
        for i in range(count//2-1):
            ring = [row[i], row[i+1], row[-2-i], row[-1-i]]
            face = bm.faces.new(ring[::-1] if reverse else ring)
            face.material_index = slot
            face.smooth = False
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def hands(objects, metals):
    # The stand-alone snapshot predates the leather clearance fixes in the suit.
    targets = [o for o in objects if o.name.startswith(
        ('Ring.3.Joint.', 'Little.2.Joint.', 'Little.3.Joint.', 'Thumb.3.Joint.'))]
    with bpy.data.libraries.load(str(source('assembly', 'v14')), link=False) as (_, dst):
        dst.objects = [o.name for o in targets]
    for obj, fitted in zip(targets, dst.objects, strict=True):
        xyz = points(fitted)
        if np.linalg.norm(points(obj)-xyz, axis=1).max() > .7:
            raise ValueError('Unexpected fit change on '+obj.name)
        put(obj, xyz)
    bpy.data.batch_remove(ids=dst.objects)
    for side in ('.L', '.R'):
        shell = bpy.data.objects['Metacarpal'+side]
        for o in objects:
            if o.name.endswith(side) and (o.name.startswith(('Metacarpal', 'Palm.Grip'))
                                          or '.Knuckle.' in o.name):
                return_caps(o)
        ribs = []
        for prefix in ('Flute.0', 'Flute.-0.5', 'Flute.0.5'):
            obj = bpy.data.objects[prefix+side]
            rows = points(obj).reshape(25, 40, 3)
            mid = rows.mean(axis=1, keepdims=True)
            t = np.linspace(0., 1., len(rows))
            width = .47 if prefix == 'Flute.0' else .29
            rows += (rows-mid)*[.26, width, 0]*fade(t/.25)[:, None, None]
            put(obj, rows)
            ribs.append(obj)
        i, j = np.indices((13, 194))
        plate = Plate(shell, 13, 194, j <= 96)
        # Just behind the rivets, following the knuckle rake. Leave the fingers free.
        u = abs(j-48)/48
        plate.add(plate.grid[:, :, 2] - (593.8+8.5*u**1.55), .59, fade((.95-u)/.045))
        plate.apply(metals, ribs)


def fauld(objects, metals):
    i, j = np.indices((49, 129))
    for side in ('Left.', 'Right.'):
        for layer in ('High', 'Low'):
            name = side+layer
            ribs = [o for o in objects if o.name.startswith(name+'.Etch')]
            pins = [o for o in objects if o.name.startswith(name+'.Pin')]
            for obj in ribs:
                widen(obj, 3, 1.52, 1.48, pins=pins)
            panel = Plate(bpy.data.objects[name], 49, 129)
            # The hip plate narrows at the belt. Tuck the lower split under it.
            sweep = 26 + .22*i-.0018*i*i if layer == 'High' else 21 + .34*i-.0025*i*i
            w = fade((i-4.7)/2.1)
            if layer == 'High':
                w *= fade((44.2-i)/2)
            else:
                w *= fade((48-i)/2)
            panel.add(distance(panel.grid, abs(j-64)-sweep), .94, w)
            panel.apply(metals, ribs)
    for direction in ('Front', 'Rear'):
        for layer in range(3):
            shell = bpy.data.objects[f'{direction}.Chevron.{layer}']
            crest(shell, 49, 129, 64, 1.24, .23, 8)
            if layer == 2:
                continue  # This belt already has two working clasp grooves.
            panel = Plate(shell, 49, 129)
            line = abs(j-64) - (23.5+2.5*layer+.08*i)
            panel.add(distance(panel.grid, line), .74, fade((i-5)/2)*fade((48-i)/2))
            panel.apply(metals)


def cuisse(objects, metals):
    for side in ('.L', '.R'):
        ribs = [o for o in objects if o.name.startswith(('Cuisse.Filigree.', 'Cuisse.Front',
                                                         'Cuisse.Rear')) and
                o.name.endswith('.R') == (side == '.R')]
        for obj in ribs:
            main = 'Filigree' not in obj.name
            widen(obj, 5, 1.43 if main else 1.26, 1.53 if main else 1.31)
        i, j = np.indices((160, 84))
        plate = Plate(bpy.data.objects['Cuisse.Shell'+side], 160, 84, (j >= 5) & (j <= 57))
        r = np.minimum(i, 160-i)
        z = plate.grid[:, :, 2]
        thigh = np.interp(r, [0, 4, 9, 14, 20, 27, 34, 40, 47, 56, 66, 80],
                             [496, 500, 508, 520, 538, 557, 571, 580, 569, 550, 542, 539])
        plate.add(distance(plate.grid, z-thigh), .99, fade((69-r)/7))
        flank = r - np.interp(z, [409, 432, 470, 520, 560, 580], [39, 37, 34, 33, 36, 40])
        plate.add(distance(plate.grid, flank), .91, fade((thigh-z+.7)/2)*fade((j-5)/2))
        plate.apply(metals, ribs)


def knee(objects, metals):
    for side in ('.L', '.R'):
        shell = bpy.data.objects['Knee.Cap'+side]
        crest(shell, 37, 55, 27, 1.48, .135, 4)
        plate = Plate(shell, 37, 55)
        # Follow the real horizontal break one bevel below the leading facet.
        lengths = np.linalg.norm(np.diff(plate.grid, axis=0), axis=-1)
        arc = np.vstack([np.zeros(55), np.cumsum(lengths, axis=0)])
        i, j = np.indices((37, 55))
        apex = 2.1+.9*np.cos((j-27)*np.pi/27)
        plate.add(arc-arc[18]-apex, .69, fade((25.8-abs(j-27))/2.3))
        plate.apply(metals)


def boot(objects, metals):
    for side in ('.L', '.R'):
        ribs = [o for o in objects if o.name.startswith(('Vine.', 'Toe.Midrib')) and
                o.name.endswith('.R') == (side == '.R')]
        for obj in ribs:
            main = 'Midrib' in obj.name
            widen(obj, 5, 1.36 if main else 1.24, 1.34 if main else 1.26, transpose=True)
        midrib = next(o for o in ribs if 'Midrib' in o.name)
        for rib in ribs:
            if rib.name.startswith(('Vine.-1.8', 'Vine.1.8')):
                tie_in(rib, midrib, toe=True)
        plate = Plate(bpy.data.objects['Sabatons.Vamp'+side], 117, 97)
        i, j = np.indices((117, 97))
        # Trace a toe cap ahead of the articulated instep, ending at the welt.
        line = i - np.interp(abs(j-48), [0, 7, 17, 28, 41, 48], [33, 34, 37, 42, 48, 49])
        plate.add(distance(plate.grid, line), .76, fade((48-abs(j-48))/3))
        plate.apply(metals, ribs)
        heel = Plate(bpy.data.objects['Sabatons.Counter'+side], 41, 129)
        i, j = np.indices((41, 129))
        field = abs(j-64) - np.interp(i, [0, 12, 18, 25, 32, 40], [31, 31, 29, 24, 17, 13])
        heel.add(distance(heel.grid, field), .73, fade((i-2)/3)*fade((38-i)/2))
        heel.apply(metals)


def wear(part, objects, target, seed):
    """Anchor scars on exposed ridges, overlapping plates and the striking faces.

    Scores use (row, column, angle, length, width), chips (row, column, span).
    In each case the final dimensions are mm. The pauldron uses signed X and Z.
    """
    marks = Marks(target, seed)
    right = '.R |' in target.name or 'Right knee' in target.name
    suffix = '.R' if right else '.L'
    alt = '.R' if right else ''
    obj = bpy.data.objects

    def trace(name, cols, strokes, chips, prefixes=(), up=(0, 0, 1)):
        ribs = [o for o in objects if o.name.startswith(prefixes)]
        marks.panel(obj[name], cols, strokes, chips, ribs, right, up)

    if part == 'helmet':
        trace('Helm.Crown', 201, [
            (15, 67, 28, 12, .69), (14, 65, 24, 6, .35), (27, 159, -42, 13, .74),
            (39, 39, -25, 17, .83), (57, 54, 48, 11, .62), (67, 165, 24, 16, .87),
            (71, 165, 20, 7, .37), (80, 32, -48, 9, .55), (87, 54, 32, 15, .71),
            (91, 111, -40, 9, .6), (75, 97, 23, 13, .8), (48, 119, -31, 9, .6)],
            [(23, 48, 2.2), (29, 51, 1.3), (16, 132, 1.7), (56, 160, 2.2),
             (48, 27, 1.7), (82, 128, 1.9), (91, 153, 1.7), (26, 80, 1.8),
             (70, 87, 1.6), (69, 82, 1.2), (94, 63, 2.25), (95, 110, 1.4)],
            ('Helm.Crest', 'Helm.Flare', 'Helm.Temple', 'Helm.CrownRay', 'Helm.BrowRay',
             'Helm.Occiput', 'Helm.Nape'))
    elif part == 'cuirass':
        trace('Breast.Shell', 161, [
            (33, 49, -42, 20, .87), (46, 98, 39, 17, .7), (56, 58, -39, 18, .97),
            (57, 56, -43, 8, .43), (61, 99, 20, 16, .88), (67, 76, -29, 15, .72),
            (74, 119, 54, 21, .89), (78, 121, 55, 7, .38), (83, 41, -32, 18, .92),
            (89, 67, 38, 13, .61), (87, 92, -41, 9, .64), (36, 125, 23, 24, .86),
            (17, 95, -28, 13, .82), (19, 79, 28, 13, .86), (21, 19, 33, 19, .84),
            (47, 135, -33, 17, .54), (60, 25, 27, 15, .77), (92, 127, 33, 10, .7)],
            [(80, 88, 2.5), (81, 90, 1.5), (63, 83, 1.6), (69, 87, 2.1), (75, 65, 2.3),
             (37, 90, 2.1), (50, 57, 1.7), (19, 114, 2.7), (16, 58, 2.5), (91, 112, 2),
             (67, 125, 2.2), (47, 142, 2.4), (29, 52, 2.1), (53, 23, 1.8), (34, 84, 1.6),
             (60, 72, 2.7), (95, 100, 2.1), (52, 94, 2.45), (77, 32, 2.4), (70, 34, 1.7)],
            ('Breast.Ray', 'Breast.Sweep', 'Breast.Branch', 'Filigree | Torso'))
        trace('Back.Shell', 161, [
            (24, 51, 28, 15, .71), (40, 100, -49, 21, .78), (55, 65, 37, 18, .77),
            (56, 122, 55, 14, .71), (69, 81, 22, 15, .68), (83, 54, -31, 24, .93),
            (85, 52, -33, 11, .48), (89, 119, 27, 21, .79), (70, 29, 26, 13, .73)],
            [(86, 125, 2.45), (82, 121, 1.6), (52, 92, 2.26), (30, 74, 2.2),
             (41, 27, 2.4), (71, 48, 1.9), (65, 108, 1.6), (78, 28, 2.3), (43, 116, 1.6)],
            ('Back.Ray', 'Back.Sweep', 'Back.Branch', 'Filigree | Torso'))
        trace('Breast.Gorget.1', 161, [(11, 66, -32, 9.7, .54), (12, 94, 23, 12, .59)],
              [(9, 70, 1.7), (12, 57, 1.4), (9, 102, 1.9)])
        trace('Breast.Gorget.0', 161, [(12, 85, 40, 9.2, .68), (12, 57, -27, 7, .51)],
              [(10, 91, 1.9), (9, 96, 1.3), (13, 66, 1.5)])
    elif part == 'shoulder_r':
        trace('Pauldron.R', None, [
            (183, 966, -49, 19, .96), (187, 969, -51, 8, .43), (205, 986, 35, 13, .82),
            (223, 1010, -35, 11, .7), (198, 938, 34, 14, .81), (118, 962, 23, 16, .99),
            (148, 990, 43, 12, .78), (156, 968, -27, 11, .65), (170, 948, 38, 11, .64),
            (-177, 972, -43, 15, .86), (-203, 987, 35, 19, .9), (-203, 982, 39, 8, .43),
            (-151, 1002, 42, 16, .71), (-114, 961, 36, 9, .56), (-209, 941, -38, 12, .76)],
            [(117, 956, 2.3), (116, 960, 1.34), (133, 984, 2.3), (171, 988, 1.7),
             (213, 980, 2.5), (211, 962, 1.86), (229, 1004, 1.6), (150, 949, 2.25),
             (189, 948, 1.6), (172, 971, 2.25), (-132, 961, 1.9), (-164, 979, 2.36),
             (-209, 963, 1.65), (-206, 968, 2.35), (-117, 967, 2.49), (-202, 995, 1.9)])
    elif part == 'arms':
        trace('Vambrace.Dorsal'+suffix, 87, [
            (23, 51, 29, 12, .74), (30, 22, -43, 16, .87), (32, 21, -48, 7, .37),
            (37, 43, 17, 17, .82), (44, 64, 46, 13, .76), (51, 39, -37, 12, .62),
            (53, 18, 37, 8, .54)], [(19, 28, 1.8), (24, 30, 1.3), (34, 61, 1.9),
            (38, 31, 1.8), (49, 48, 2.2), (52, 55, 1.4), (45, 22, 1.7), (57, 36, 1.6)],
            ('Vambrace.Branch', 'Vambrace.Spine', 'Vambrace.Lancet'))
        trace('Vambrace.Volar'+suffix, 87, [
            (31, 61, 28, 13, .71), (46, 31, -42, 12, .65), (52, 63, 34, 8, .52)],
            [(24, 54, 1.85), (36, 29, 1.65), (43, 53, 2.1)], ('Vambrace.Volar.Line',))
        trace('Couter'+suffix, 192, [
            (24, 71, 33, 12, .7), (20, 96, -41, 13, .82), (22, 114, 18, 8, .71),
            (20, 43, -31, 9, .66), (52, 81, 43, 9, .61), (26, 133, 51, 9, .52)],
            [(22, 42, 2.2), (17, 86, 1.7), (39, 94, 1.6), (48, 115, 2),
             (27, 120, 2.4), (52, 69, 1.55), (13, 74, 1.9)])
    elif part == 'hands':
        trace('Metacarpal'+suffix, 194, [
            (2, 29, 24, 9, .59), (2, 57, -40, 11, .72), (2, 66, -46, 5, .34),
            (3, 76, 14, 8, .66), (3, 41, 25, 9, .56)],
            [(2, 18, 1.3), (2, 63, 1.55), (3, 25, 1.7), (3, 56, 1.4), (3, 83, 1.55)],
            ('Flute.',))
        for name in ('Index', 'Middle', 'Ring'):
            trace(name+'.1'+suffix, 40, [(6, 1, 30 if name != 'Ring' else -35, 5.3, .45)],
                  [(6, 37, 1.15)])
    elif part == 'fauld':
        for side in ('Left.', 'Right.'):
            flip = 1 if side == 'Left.' else -1
            trace(side+'High', 129, [
                (18, 21, -32*flip, 14, .7), (20, 55, 33*flip, 17, .87),
                (22, 55, 29*flip, 9, .42), (16, 84, -43*flip, 18, .83),
                (28, 102, 28, 12, .63), (32, 73, 48*flip, 11, .56)],
                [(23, 28, 2.3), (24, 68, 1.9), (13, 64, 2.3), (11, 69, 1.45),
                 (16, 102, 2.4), (31, 50, 1.5), (36, 58, 1.84), (10, 18, 1.65)],
                (side+'High.Etch', 'Filigree | Skirt'))
            trace(side+'Low', 129, [
                (16, 24, 51*flip, 17, .76), (26, 54, -27*flip, 21, .89),
                (12, 73, 37*flip, 12, .77), (26, 87, 29*flip, 13, .58),
                (17, 104, -39*flip, 13, .71)],
                [(14, 37, 2.1), (28, 78, 1.86), (24, 21, 1.5), (18, 31, 1.9),
                 (11, 50, 2.3), (13, 87, 1.85), (21, 109, 1.87)],
                (side+'Low.Etch', 'Filigree | Skirt'))
        for front in ('Front.', 'Rear.'):
            for layer in range(3):
                trace(front+'Chevron.'+str(layer), 129, [
                    (19, 62+layer, 23, 15, .78), (24, 80-layer, -43, 12, .64)],
                    [(15, 54, 1.6), (24, 72+layer, 1.9)])
    elif part == 'cuisse':
        trace('Cuisse.Shell'+suffix, 84, [
            (1, 18, 24, 17, .84), (146, 22, -47, 19, .93), (145, 24, -41, 8, .37),
            (8, 30, -38, 15, .73), (156, 40, 34, 17, .79), (18, 20, 49, 14, .86),
            (28, 27, -28, 19, .82), (41, 34, 36, 22, .94), (42, 33, 31, 10, .47),
            (51, 18, -43, 13, .72), (66, 33, 33, 19, .86), (73, 19, 53, 15, .67),
            (86, 34, -48, 13, .61), (111, 24, -51, 12, .71), (125, 16, 21, 17, .72),
            (132, 37, 42, 15, .69), (26, 46, -39, 10, .58)],
            [(151, 29, 2.2), (147, 21, 1.4), (155, 18, 2.27), (5, 31, 1.68),
             (7, 32, 1.3), (20, 36, 2.1), (18, 18, 2.3), (38, 16, 2), (43, 20, 1.6),
             (24, 44, 2.4), (39, 30, 2.48), (57, 31, 1.76), (62, 24, 2.1),
             (71, 15, 1.36), (89, 38, 1.9), (99, 29, 2.3), (98, 27, 1.5),
             (116, 23, 2.12), (129, 33, 2.3), (131, 19, 1.75), (12, 20, 2)],
            ('Cuisse.Front', 'Cuisse.Rear', 'Cuisse.Filigree', 'Filigree | Thigh'))
    elif part == 'knee':
        trace('Knee.Cap'+suffix, 55, [
            (10, 21, -42, 11, .66), (13, 34, 36, 12, .71), (15, 13, 29, 9, .48),
            (23, 27, -19, 13, .68), (26, 39, 25, 9, .63), (28, 20, 34, 11, .64)],
            [(9, 32, 1.66), (12, 16, 1.85), (15, 30, 1.56), (24, 22, 1.9),
             (23, 12, 1.4), (26, 34, 1.68), (24, 36, 1.16), (30, 28, 1.72)])
    elif part == 'boot':
        trace('Sabatons.Vamp'+suffix, 97, [
            (28, 46, 26, 14, .79), (30, 41, 34, 7, .37), (36, 68, -37, 11, .67),
            (46, 74, 23, 13, .85), (44, 29, 43, 12, .72), (34, 19, -42, 10, .68),
            (55, 81, 28, 9, .6)], [(24, 58, 1.79), (28, 43, 1.6), (34, 64, 1.75),
            (40, 78, 1.58), (51, 33, 1.6), (46, 15, 1.65), (29, 31, 1.39)],
            ('Toe.Midrib', 'Vine.'), (0, 1, 0))
        trace('Sabatons.Counter'+suffix, 129, [
            (17, 97, 28, 16, .85), (22, 94, 24, 8, .42), (16, 77, -36, 13, .63),
            (21, 57, 41, 12, .65), (23, 31, 27, 11, .61)],
            [(14, 100, 1.53), (25, 84, 2.1), (15, 82, 1.85), (18, 59, 1.7),
             (17, 37, 2), (28, 67, 1.4)])
        for layer in range(2):
            trace(f'Sabatons.Instep.{layer}'+alt, 97,
                  [(13, 58-18*layer, 29-62*layer, 9, .63)],
                  [(14, 34+23*layer, 1.65), (11, 71, 1.47)])

    marks.append()


BUILD = {'helmet': helmet, 'cuirass': cuirass, 'shoulder_r': shoulder, 'arms': arms,
         'hands': hands, 'fauld': fauld, 'cuisse': cuisse, 'knee': knee, 'boot': boot}


def verify_plate(obj, was_closed):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    if any((was_closed and not e.is_manifold) or
           (not e.is_boundary and not e.is_contiguous) for e in bm.edges):
        raise ValueError('Broken edge in '+obj.name)
    bm.free()
    hull, ids = tree(obj)
    a, b, c = points(obj)[ids].transpose(1, 0, 2)
    area = np.linalg.norm(np.cross(b-a, c-a), axis=1)
    if not np.all(np.isfinite(area) & (area > 1.e-7)):
        raise ValueError('Degenerate face in '+obj.name)
    if any(i < j and not set(ids[i]).intersection(ids[j]) for i, j in hull.overlap(hull)):
        raise ValueError('Self-intersection in '+obj.name)
    if obj.name.startswith(('Vambrace.Branch', 'Vambrace.Dorsal.Chevron')):
        parent = 'Vambrace.Spine'+obj.name[-2:]
    elif obj.name.startswith(('Vine.-1.8', 'Vine.1.8')):
        parent = 'Toe.Midrib'+('.R' if obj.name.endswith('.R') else '')
    else:
        return
    if not hull.overlap(tree(bpy.data.objects[parent])[0]):
        raise ValueError(f'{obj.name} misses {parent}')


def build(part, output):
    base = BASE[part]
    bpy.ops.wm.open_mainfile(filepath=str(source(part, base)), load_ui=False, use_scripts=False)
    objects = [o for o in bpy.context.scene.objects if o.type == 'MESH' and o.visible_get()
               and not o.hide_render]
    armor = [o for o in objects if not wear_mesh(o)]
    original = Surface(armor)
    closed = {}
    for o in armor:
        bm = bmesh.new()
        bm.from_mesh(o.data)
        closed[o] = all(e.is_manifold for e in bm.edges)
        bm.free()
    metals = finish_materials()
    BUILD[part](objects, metals)
    bpy.context.view_layer.update()
    for obj in armor:
        verify_plate(obj, closed[obj])
    finished = Surface(armor)
    traces = [o for o in objects if wear_mesh(o)]
    for obj in traces:
        finished.reseat(original, obj)
        if obj.name.endswith('Rubs and nicks'):
            side = [x for x in obj.users_collection[0].all_objects if x in objects]
            seed = 725+list(BASE).index(part)*100+int('.R |' in obj.name or 'Right knee' in obj.name)
            wear(part, side, obj, seed)
        gaps = finished.missed(obj)
        if gaps:
            raise ValueError(f'{obj.name}: detached wear at {[g[0] for g in gaps]}')
    bpy.context.view_layer.update()
    scene = bpy.context.scene
    scene['finish_reference'] = 'hero1/greave_l/v9'
    scene['finish_parent'] = f'hero1/{part}/{base}'
    scene['finish_joints'] = sum(metals[0].name in o.data.materials for o in armor)
    if not scene['finish_joints'] or not traces:
        raise ValueError(f'Incomplete finish on {part}')
    bpy.context.preferences.filepaths.save_version = 0
    result = bpy.ops.wm.save_as_mainfile(filepath=str(output.resolve()), compress=True, copy=True,
                                         relative_remap=False)
    if 'FINISHED' not in result:
        raise RuntimeError('Blender could not save '+part)
    print(part, 'joint meshes', scene['finish_joints'], 'checked', len(armor), flush=True)


def main():
    dest, *parts = sys.argv[sys.argv.index('--')+1:]
    path = Path(dest)
    path.mkdir(exist_ok=True, parents=True)
    for part in parts or BASE:
        out = path/(part+'.blend')
        if out.exists():
            raise FileExistsError(out)
        build(part, out)


if __name__ == '__main__':
    main()
