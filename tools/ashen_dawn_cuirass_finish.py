"""Finish the reviewed Morning Wings V6 in background Blender, without moving any vertex.

blender -b --factory-startup --disable-autoexec --python-exit-code 1 \
    -P tools/ashen_dawn_cuirass_finish.py -- <fresh.blend>
"""
import sys
from pathlib import Path
from hashlib import sha256

import bpy
import numpy as np


HOME = Path(__file__).resolve().parents[1]
SOURCE = '5aaf53e6771317334fb3765ced6a87a53cd7c5566c3a1d58c84de7247ff4204c'
SILVER = (.268, .228, .213)
GOLD = (.595, .297, .106)


def metal(name, color, metallic, roughness, grain=0):
    m = bpy.data.materials.new('Morning Wings | '+name)
    m.use_nodes = True
    m.diffuse_color = (*color, 1)
    m.metallic, m.roughness = metallic, roughness
    tree = m.node_tree
    shader = next(n for n in tree.nodes if n.type == 'BSDF_PRINCIPLED')
    shader.inputs['Base Color'].default_value = m.diffuse_color
    shader.inputs['Metallic'].default_value = metallic
    shader.inputs['Roughness'].default_value = roughness
    if grain:
        coords = tree.nodes.new('ShaderNodeTexCoord')
        coords.location = (-1110, -370)
        scale = tree.nodes.new('ShaderNodeVectorMath')
        scale.operation = 'MULTIPLY'
        scale.inputs[1].default_value = (750, 910, 6350) if metallic else (4900, 4900, 4900)
        scale.location = (-900, -370)
        tree.links.new(coords.outputs['Object'], scale.inputs[0])
        noise = tree.nodes.new('ShaderNodeTexNoise')
        noise.location = (-680, -370)
        noise.inputs['Scale'].default_value = 1
        noise.inputs['Detail'].default_value = 2
        tree.links.new(scale.outputs[0], noise.inputs[0])
        bump = tree.nodes.new('ShaderNodeBump')
        bump.location = (-420, -370)
        bump.inputs['Distance'].default_value = grain*1e-6
        bump.inputs['Strength'].default_value = .22
        tree.links.new(noise.outputs['Fac'], bump.inputs['Height'])
        tree.links.new(bump.outputs['Normal'], shader.inputs['Normal'])
    return m


def sunrise(plate, silver, gold):
    # Interpolated in millimetres on the V6 surface. A burnished gold arc
    # between the two existing upper wings, with a fine chased border.
    xyz = np.empty((len(plate.vertices), 3), np.float32)
    plate.vertices.foreach_get('co', xyz.ravel())
    x, _, h = (xyz*[1000, -1000, -1000]+[0, 0, 1545]).T
    r = np.abs(x)
    arc = 22.2-np.hypot(x, h-332.3)
    wing = 332.7-h-.986*r+.006*r*r
    field = np.minimum(arc, wing).astype(np.float32)
    attr = plate.attributes.new('Dawn arc', 'FLOAT', 'POINT')
    attr.data.foreach_set('value', field)
    # Both slots shade continuously in Cycles. Assign the nearest swatch
    # per face as well for the texture-free board preview.
    for m in (silver, gold):
        tree = m.node_tree
        value = tree.nodes.new('ShaderNodeAttribute')
        value.attribute_name = attr.name
        value.location = (-1110, 190)
        distance = tree.nodes.new('ShaderNodeMapRange')
        distance.location = (-890, 190)
        distance.inputs['From Min'].default_value = -1.2
        distance.inputs['From Max'].default_value = 3
        tree.links.new(value.outputs['Fac'], distance.inputs[0])
        ramp = tree.nodes.new('ShaderNodeValToRGB')
        ramp.location = (-630, 190)
        colors = ramp.color_ramp
        colors.elements.remove(colors.elements[1])
        for j, (pos, color) in enumerate([(0, SILVER), (.16, SILVER), (.24, (.11,.045,.014)),
                                         (.30, (.78,.466,.18)), (.49, (.91,.606,.30)),
                                         (.57, (.29,.13,.032)), (.72, (.54,.231,.055)), (1, (.61,.284,.073))]):
            stop = colors.elements.new(pos) if j else colors.elements[0]
            stop.color = (*color, 1)
        tree.links.new(distance.outputs[0], ramp.inputs['Fac'])
        glint = tree.nodes.new('ShaderNodeMapRange')
        glint.location = (-890, 480)
        glint.inputs['From Min'].default_value = 1.85
        glint.inputs['From Max'].default_value = 8.1
        glint.interpolation_type = 'SMOOTHSTEP'
        tree.links.new(value.outputs['Fac'], glint.inputs[0])
        tint = tree.nodes.new('ShaderNodeMixRGB')
        tint.location = (-355, 380)
        tint.inputs[2].default_value = (.98, .625, .235, 1)
        tree.links.new(glint.outputs[0], tint.inputs[0])
        tree.links.new(ramp.outputs[0], tint.inputs[1])
        tree.links.new(tint.outputs[0], next(n for n in tree.nodes if n.type == 'BSDF_PRINCIPLED').inputs['Base Color'])
    faces = [f for f in plate.polygons if f.material_index == 0]
    indices = np.array([f.vertices[:] for f in faces])
    for i in np.flatnonzero(field[indices].mean(1) > 0):
        faces[i].material_index = 3


def build():
    source = HOME/'production/.local/ashen_dawn/cuirass/v6/model.blend'
    if not source.exists():
        source = HOME/'production/models/ashen_dawn/parts/cuirass/latest/model.blend'
    if not bpy.app.background or sha256(source.read_bytes()).hexdigest() != SOURCE:
        raise ValueError('Expected the approved V6 cuirass')
    bpy.ops.wm.open_mainfile(filepath=str(source), load_ui=False, use_scripts=False)
    scene = bpy.context.scene
    silver = metal('Satin silver', SILVER, .74, .433, 41)
    face = silver.copy()
    face.name = 'Morning Wings | Silver breast'
    sun = metal('Sun disc', GOLD, .74, .433, 41)
    gold = metal('Champagne gold', GOLD, .79, .307, 9)
    bright = metal('Polished bevel', (.81,.509,.226), .82, .265)
    satin = metal('Gilded wing', (.415, .208, .077), .81, .347, 12)
    pale = metal('Champagne shoulder', (.405,.256,.138), .8, .35, 13)
    bronze = metal('Antique gold return', (.33,.143,.043), .81, .361)
    lining = metal('Smoked leather', (.029,.018,.014), 0, .69, 35)
    gusset = metal('Umber gusset', (.056,.032,.021), 0, .64, 38)
    inside = metal('Blackened interior', (.046,.032,.024), .46, .5)
    for o in bpy.data.collections['03   Cuirass'].objects:
        name = o.name
        mesh = o.data
        if o['role'] == 'lining':
            mats = [lining]*4+[gusset]
        elif o['role'] == 'plate':
            mats = [silver, silver, inside, silver, inside]
            if name == 'Breast plate':
                mats[0], mats[3] = face, sun
                sunrise(mesh, face, sun)
        elif ' wing ' in name:
            main = 'Breast wing 2' in name
            mats = [silver, gold, bright, bronze, pale if main else satin]
            # Preserve the forged facets, polishing the cutting edge separately.
            for f in mesh.polygons:
                if f.index < 127*12:
                    band = f.index % 12
                    if band <= 3:
                        f.material_index = 0 if main and band < 3 else 4
                    else:
                        f.material_index = 2 if band == 5 else 3 if band == 9 else 1
        elif ' arm return' in name:
            mats = [gold, gold, inside, bronze, inside]
        elif o['role'] == 'mount':
            mats = [gold, bright, bronze, gold, bronze]
        else:
            mats = [silver, gold, bright, bronze, bronze]
        for i, mat in enumerate(mats):
            mesh.materials[i] = mat
    bpy.data.orphans_purge(do_recursive=True)
    scene.name = 'Morning Wings | Silver and gold'
    scene['review'] = 'cuirass_b | silver and gold | V6 geometry | pending'
    scene['finish_parent'] = 'ashen_dawn/cuirass/v6'
    bpy.context.view_layer.update()
    return scene


if __name__ == '__main__':
    target = Path(sys.argv[sys.argv.index('--')+1]).resolve()
    if target.exists() or target.suffix != '.blend':
        raise ValueError('Expected a new .blend file')
    build()
    bpy.ops.wm.save_as_mainfile(filepath=str(target), compress=True)
