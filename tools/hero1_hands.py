"""Build the paired Hero1 gauntlets in background Blender."""
import json
from math import cos, sin, pi, copysign, exp
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

work = Path(__file__).resolve().parents[1] / 'production/.local/hero1/build'
out = work / 'hero1_hands_v5'
out.mkdir(exist_ok=True)
bpy.ops.wm.open_mainfile(filepath=str(work.parent / 'arms/v7/model.blend'),
                         load_ui=False, use_scripts=False)
scene = bpy.context.scene
materials = [bpy.data.materials[name] for name in
             ('Cuirass | brushed steel', 'Satin border', 'Recess', 'Edge glint', 'Cuisse | dark lining')]
groups = [bpy.data.collections.new('13 | Gauntlet.' + side) for side in 'LR']
for group in groups:
    scene.collection.children.link(group)


def solid(name, rings, bands):
    count = len(rings[0])
    vertices = [Vector(point)*.001 for ring in rings for point in ring]
    faces = []
    colors = []
    for row, band in enumerate(bands):
        for col in range(count):
            start = row*count + col
            end = row*count + (col+1) % count
            faces.append((start, end, end+count, start+count))
            colors.append(band[col] if isinstance(band, list) else band)
    faces.extend([tuple(reversed(range(count))), tuple(range(len(vertices)-count, len(vertices)))])
    mesh = bpy.data.meshes.new(name+'.L')
    mesh.from_pydata(vertices, [], faces)
    for material in materials:
        mesh.materials.append(material)
    mesh.polygons.foreach_set('material_index', colors+[2, 0 if name == 'Palm.Boss' else 2])
    for face in mesh.polygons:
        face.use_smooth = len(face.vertices) == 4
    surface = bmesh.new()
    surface.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(surface, faces=list(surface.faces))
    assert all(edge.is_manifold for edge in surface.edges), name
    assert surface.calc_volume(signed=True) > 0, name
    surface.to_mesh(mesh)
    surface.free()
    mesh.update()
    groups[0].objects.link(bpy.data.objects.new(mesh.name, mesh))
    mirror = mesh.copy()
    mirror.name = name+'.R'
    for vertex in mirror.vertices:
        vertex.co.x *= -1
    mirror.flip_normals()
    mirror.update()
    groups[1].objects.link(bpy.data.objects.new(mirror.name, mirror))


def power(value, exponent=.76):
    return copysign(abs(value)**exponent, value)


angles = [index*pi/20 for index in range(40)]
stations = [
        ((270,-1,641),16,18,.63), ((280,-5,625),18,20,.52),
        ((286,-7,612),18,23,.36), ((291,-9,600),17,29,.21),
        ((295,-9,585),15.5,34,.1), ((296,-9,574),13,35,0),
        ((296,-9,567),9,32,0), ((296,-9,565),6,27,0)]
palm = []
for row in range(71):
    station = min(row//10, 6)
    weight = row/10-station
    first, second = stations[station:station+2]
    center = Vector(first[0]).lerp(Vector(second[0]), weight)
    depth, width, slope = [low+(high-low)*weight for low,high in zip(first[1:],second[1:])]
    ring = []
    for sample in range(96):
        angle = sample*pi/48
        across = power(sin(angle))
        inward = max(0, -cos(angle))
        height = center.z+slope*depth*power(cos(angle))+4*sin(angle)**2
        thenar = exp(-((across+.54+(height-599)*.012)/.43)**2-((height-599)/15)**2)
        heel = exp(-((across-.56)/.38)**2-((height-598)/17)**2)
        hollow = exp(-(across/.34)**2-((height-590)/10)**2)
        pads = (.65-.35*cos(4*pi*across))*exp(-((height-575)/6)**2)
        relief = inward*(6*thenar+3*heel-3*hollow+3*pads)
        ring.append((center.x+depth*power(cos(angle))*(.68 if cos(angle)>0 else 1)-relief,
                     center.y+width*across, height))
    palm.append(ring)
solid('Glove', palm, [4]*(len(palm)-1))


def palm_plate(name, center, normal, width, height, profile):
    outward = Vector(normal).normalized()
    horizontal = outward.cross(Vector((0,0,1))).normalized()
    vertical = horizontal.cross(outward)
    rings = []
    for reach, radius, color in profile:
        rings.append([Vector(center)+outward*reach+radius*(width*cos(angle)*horizontal+
                      height*sin(angle)*vertical) for angle in angles])
    solid(name, rings, [entry[2] for entry in profile[1:]])


palm_plate('Palm.Heel', (269,5,597), (-1,.28,-.52), 14,15,
           [(-10,.65,4),(-5,.97,4),(-2,1,0),(1,.96,0),(2,.91,3),(2.2,.84,1),
            (2.1,.8,2),(1.8,.74,2),(1.9,.12,2)])
palm_plate('Palm.Boss', (269,5,597), (-1,.28,-.52), 10,10,
           [(1,.92,2),(2,1,2),(2.6,.98,1),(3.2,.91,3),(4.3,.76,0),(5.4,.5,0),
            (6,.25,0),(6.2,.05,0)])

bridge = []
bridge_bands = []
for offset, bevel, color in [(0,-1,2),(.04,0,1),(.105,.45,3),(.15,.22,2),(.2,.42,0),
                             (.54,.86,0),(.82,.46,0),(.86,.24,2),(.91,.5,3),(.97,.22,1),(1,-.6,1)]:
    edge = []
    for sample in range(65):
        lateral = sample/32-1
        height = 580-13*offset+6*lateral**2+1.6*lateral
        depth = 276+4*offset+17*lateral**4-2.5*lateral**2-bevel
        edge.append(Vector((depth,-9+35.6*lateral,height)))
    bridge.append(edge+[point+Vector((9,0,0)) for point in reversed(edge)])
    if offset:
        bridge_bands.append(color)
solid('Palm.Grip', bridge, bridge_bands)

web = []
for center, thickness, spread in [((280,-14,618),8,9),((277,-17,612),12,14),
                                  ((274,-21,605),13,16),((273,-23,599),13,16),
                                  ((275,-24,593),11,14),((279,-24,588),8,11),
                                  ((284,-25,583),5,7)]:
    web.append([Vector(center)+Vector((3+.78*thickness*cos(angle),.84*spread*sin(angle),0)) for angle in angles])
solid('Palm.ThumbWeb', web, [4]*6)

saddle = []
for offset, width, depth, color in [(-.24,10,10,4),(-.12,13,12,0),(.05,14.5,14,0),
                                    (.36,15,15,0),(.64,14,14,0),(.72,13.5,13.5,2),
                                    (.77,13.7,13.8,3),(.84,13.5,13.5,1),(.89,12,12,2)]:
    center = Vector((275,-17,609)).lerp(Vector((269,-38,595)),offset)
    axis = Vector((-8,-20,-14)).normalized()
    outward = Vector((-1,0,0))
    across = axis.cross(outward).normalized()
    radial = across.cross(axis)
    saddle.append([center+depth*radial*cos(angle)+width*across*sin(angle) for angle in angles])
solid('Palm.ThumbSaddle', saddle, [0,0,0,0,2,3,1,2])


def shell_point(progress, lateral, relief):
    crest = (.5+.5*cos(4*pi*lateral))**5
    width = 21+16*progress
    depth = 300+24*progress-11*progress**2-9*lateral**2
    height = 626-56*progress+progress*(6*lateral**2+2.4*abs(lateral))+1.6*progress**3*crest
    return Vector((depth+relief+crest*(.7+1.4*progress), -8+width*lateral, height))


plate = []
bands = []
for progress, relief, color in [(0,-.7,2),(.02,0,0),(.34,.05,0),(.65,.1,0),(.79,.4,0),
                                (.805,.1,2),(.82,1,3),(.84,1.4,1),(.939,2,1),(.953,1.65,1),
                                (.966,1.6,2),(.98,1.8,3),(1,.9,1)]:
    edge = [shell_point(progress, index/48, relief) for index in range(-48,49)]
    plate.append(edge+[point-Vector((6,0,0)) for point in reversed(edge)])
    if progress:
        bands.append([1 if index < 3 or index >= 93 else color for index in range(96)]+[1]+[4]*96+[1])
solid('Metacarpal', plate, bands)


for ridge in (-.5, 0, .5):
    rings = []
    for step in range(25):
        progress = .18+.61*step/24
        width = .018*(.22+.78*step/24)
        center = shell_point(progress, ridge, .05+.35*(step/24)**4)
        rings.append([center+Vector((.36*cos(angle), width*(21+16*progress)*sin(angle), 0))
                      for angle in angles])
    solid(f'Flute.{ridge}', rings, [1]*24)

for index in range(8):
    lateral = (index-3.5)/4
    center = shell_point(.742, lateral, .24)
    normal = Vector((1, .54*lateral, .15)).normalized()
    tangent = normal.cross(Vector((0,0,1))).normalized()
    vertical = normal.cross(tangent)
    rings = [[center+normal*height+radius*(cos(angle)*tangent+sin(angle)*vertical)
              for angle in angles] for height,radius in
             [(-.6,1.14),(.14,1.14),(.24,.98),(.28,.83),(.64,.64),(.79,.32),(.82,.08)]]
    solid(f'Rivet.{index}', rings, [2,2,1,1,3,1])


def segment(name, start, end, radius, profile):
    axis = end-start
    lateral = axis.normalized().cross(Vector((1,0,0))).normalized()
    dorsal = lateral.cross(axis).normalized()
    rings = []
    for offset, size, color in profile:
        rings.append([start+axis*offset+radius*size*(lateral*power(sin(angle),.82)
                      +dorsal*(power(cos(angle),.82)*1.09+.085*max(0,cos(angle))**18))
                      for angle in angles])
    solid(name, rings, [row[2] for row in profile[1:]])


joint = [(-.49,.12,4),(-.42,.52,4),(-.25,.85,4),(0,1,4),(.25,.85,4),(.42,.52,4),(.49,.12,4)]
link = [(-.04,.59,2),(.015,.83,0),(.09,.94,0),(.15,.95,0),(.18,.935,2),(.21,.94,0),
        (.54,.88,0),(.83,.98,0),(.85,.97,2),(.87,1,3),(.918,1.01,1),(.95,.94,1),(.99,.76,2)]
tip = [(-.035,.61,2),(.025,.85,0),(.1,.94,0),(.21,.96,0),(.65,.91,0),
       (.79,.84,0),(.91,.66,0),(.98,.38,0),(1,.12,0)]
for finger, radius, points in [
        ('Index',9.1,[(295,-36,578),(300,-38,554),(296,-39,536),(286,-40,521)]),
        ('Middle',9.3,[(298,-18,573),(302,-18,548),(297,-18,529),(286,-18,513)]),
        ('Ring',8.9,[(297,0,574),(300,2,550),(294,3,532),(280,4,519)]),
        ('Little',7.65,[(294,17,579),(296,20,559),(289,23,544),(275,24,534)]),
        ('Thumb',10.7,[(285,-21,611),(272,-37,596),(265,-46,581),(259,-49,563)])]:
    nodes = list(map(Vector, points))
    if finger != 'Thumb':
        cap = []
        for offset, size in [(-4,.85),(1,1),(6,1),(8,.99),(8.6,.96),(9,.9)]:
            edge = []
            for step in range(-16,17):
                lateral = step/16
                edge.append(nodes[0]+Vector((radius*(1.32-.56*lateral**2)+.12*offset,
                                             radius*.945*size*lateral, -offset+2*lateral**2)))
            cap.append(edge+[point-Vector((3.8,0,0)) for point in reversed(edge)])
        solid(f'{finger}.Knuckle', cap, [0,0,0,3,2])
    for index, (start,end) in enumerate(zip(nodes,nodes[1:])):
        width = radius*(1-.074*index)
        stem = f'{finger}.{index+1}'
        extent = (end-start).normalized()*width*.83
        segment(stem+'.Joint', start-extent, start+extent, width*.72, joint)
        segment(stem, start, end, width, tip if index == 2 else link)

assert len(groups[0].objects) == len(groups[1].objects) == 52
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type == 'VIEW_3D':
            region = area.spaces.active.region_3d
            region.view_location = (.288,-.013,.582)
            region.view_distance = .20
            region.view_rotation = Vector((1,-.16,.32)).to_track_quat('-Z','Y')
scene.camera = scene.objects['Arms.Detail']
bpy.ops.wm.save_as_mainfile(filepath=str(out / 'Hero1-Hands.blend'), compress=True)
evidence = ['tripo_v5/01-front','tripo_v5/02-left','tripo_v5/03-right','tripo_v5/04-back',
            'b_581a7581a37a65533332','body_6e4fc3ec4e59284d0f55:wrist_l',
            'body_6e4fc3ec4e59284d0f55:wrist_r','hero1_arms_v7/sections.csv:740,635,625,615',
            'hero1_arms_v7/Hero1-Arms.blend','20261217-224827-hero1-hands/Reference.png']
evidence.extend(['hero1_hands_v3/Hero1-Hands.blend','20261217-230919-hero1-gauntlet-detail/v2/Palm.png',
                 '20261217-232338-hero1-palm/v1/Inside.png','20261217-232338-hero1-palm/GLB.png',
                 'b_581a7581a37a65533332:world:565-620:5'])
evidence.extend(['hero1_hands_v4/Hero1-Hands.blend','20261217-232338-hero1-palm/v2/Inside.png'])
(out/'fit-evidence.json').write_text(json.dumps(dict(version='v5', parent='v4', status='candidate', evidence=evidence,
    mirrored='R', parts_per_hand=len(groups[0].objects), pose='relaxed, unrigged'), indent=2), encoding='utf-8')
