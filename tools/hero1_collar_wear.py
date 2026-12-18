"""Run in background Blender on the Hero1 cape V4 working copy."""
from pathlib import Path

import bpy
import numpy as np


work = Path(__file__).resolve().parents[1] / 'production/.local/hero1/build'
assert Path(bpy.data.filepath).samefile(work.parent / 'cape/v4/model.blend')
mantle = bpy.data.objects['Cape | Folded mantle']
mesh = mantle.data
assert len(mesh.vertices) == 65 * 192
rise, angle = np.meshgrid(np.linspace(0, 1, 65), np.arange(192) * np.pi / 96, indexing='ij')
exposure = np.zeros_like(rise)
for center, width, strength in [(0, .035, .85), (.126, .068, .93), (.445, .064, 1), (.78, .072, .9)]:
    position = center + .024 * np.sin(5 * angle + 9 * center) + .012 * np.sin(13 * angle)
    exposure = np.maximum(exposure, strength * np.exp(-((rise - position) / (.72 * width))**2))
mask = mesh.attributes.new('Rubbed wool', 'FLOAT', 'POINT')
mask.data.foreach_set('value', exposure.astype('f').ravel())
material = mantle.active_material.copy()
mantle.active_material = material
material.name = 'Cape | Weathered collar'
tree = material.node_tree
link = tree.links.new
existing = {node.label: node for node in tree.nodes}
shader = tree.nodes['Principled BSDF']
base = shader.inputs['Base Color'].links[0].from_socket


def make_node(kind, label, horizontal, vertical):
    node = tree.nodes.new('ShaderNode' + kind)
    node.label = label
    node.location = (horizontal, vertical)
    return node


ridge = make_node('Attribute', 'Exposed folds', -730, -780)
ridge.attribute_name = mask.name
patches = make_node('TexNoise', 'Friction patches', -1110, -780)
patches.inputs['Scale'].default_value = 51
patches.inputs['Detail'].default_value = 3
link(existing['Wool'].outputs['Object'], patches.inputs['Vector'])
grain = make_node('MixRGB', 'Broken threads', -480, -540)
grain.inputs[0].default_value = .56
link(patches.outputs['Fac'], grain.inputs[1])
link(existing['Nap'].outputs['Fac'], grain.inputs[2])
contrast = make_node('MapRange', 'Exposed yarn', -250, -560)
contrast.inputs['From Min'].default_value = .546
contrast.inputs['From Max'].default_value = .74
contrast.interpolation_type = 'SMOOTHERSTEP'
link(grain.outputs[0], contrast.inputs[0])
wear = make_node('Math', 'Ridge abrasion', 30, -510)
wear.operation = 'MULTIPLY'
link(contrast.outputs[0], wear.inputs[0])
link(ridge.outputs['Fac'], wear.inputs[1])
tint = make_node('MixRGB', 'Undyed wool', 430, 150)
tint.inputs[2].default_value = (.62, .57, .51, 1)
link(wear.outputs[0], tint.inputs[0])
link(base, tint.inputs[1])
link(tint.outputs[0], shader.inputs['Base Color'])
mantle['evidence'] = ['hero1_cape_v4', '20261217-234441-hero1-collar-wear/v1',
                      '20261217-234842-hero1-collar-fibers/v1']
destination = work / 'hero1_cape_v6/Hero1-Cape.blend'
destination.parent.mkdir(exist_ok=True)
assert not destination.exists()
bpy.ops.wm.save_as_mainfile(filepath=str(destination), copy=True, compress=True)
