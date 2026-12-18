"""Build the back-panel wear candidate from the Hero1 cape V6 Blender file."""
from pathlib import Path

import bpy
import numpy as np


work = Path(__file__).resolve().parents[1] / 'production/.local/hero1/build'
assert Path(bpy.data.filepath).samefile(work.parent / 'cape/v6/model.blend')
destination = work / 'hero1_cape_v8/Hero1-Cape.blend'
assert not destination.exists()
cape, mantle = bpy.data.collections['12 | Cape'].objects
collar = {node.label: node for node in mantle.active_material.node_tree.nodes}
collar['Undyed wool'].inputs[2].default_value = (.155, .026, .018, 1)
collar['Undyed wool'].label = 'Faded collar yarn'
mantle['evidence'] = ['hero1_cape_v6', '20261218-000845-hero1-faded-yarn/v1']
mesh = cape.data
points = np.empty((len(mesh.vertices), 3), dtype=np.float32)
normals = np.empty_like(points)
mesh.vertices.foreach_get('co', points.ravel())
mesh.vertices.foreach_get('normal', normals.ravel())
edges = np.empty((len(mesh.edges), 2), dtype=np.int32)
mesh.edges.foreach_get('vertices', edges.ravel())
start, end = edges.T
delta = points[end] - points[start]
bend = np.sum((normals[end] - normals[start]) * delta, axis=1)
bend /= np.maximum(np.sum(delta**2, axis=1), 1e-9)
bend *= np.sign(np.median(normals[:, 1]))
curvature = np.bincount(edges.ravel(), weights=np.repeat(bend, 2)) / np.bincount(edges.ravel())
ridge = np.clip(curvature / 34, 0, 1)
singe = np.empty(len(points), dtype=np.float32)
mesh.attributes['Singe'].data.foreach_get('value', singe)
tears = singe**.14 * (1 - singe)
lower = np.clip((.75 - points[:, 2]) / .57, 0, 1)
exposure = np.clip(.035 + .095 * lower + (.09 + .24 * lower) * ridge + .94 * tears, 0, 1)
mask = mesh.attributes.new('Back abrasion', 'FLOAT', 'POINT')
mask.data.foreach_set('value', exposure.astype('f'))
tree = cape.active_material.node_tree
link = tree.links.new
existing = {node.label: node for node in tree.nodes}


def make_node(kind, label, horizontal, vertical):
    node = tree.nodes.new('ShaderNode' + kind)
    node.label = label
    node.location = (horizontal, vertical)
    return node


stretch = make_node('VectorMath', 'Along the drape', -1390, -830)
stretch.operation = 'MULTIPLY'
stretch.inputs[1].default_value = (1, 1, .35)
link(existing['Wool'].outputs['Object'], stretch.inputs[0])
scuffs = make_node('TexNoise', 'Snagged yarn', -1160, -830)
scuffs.inputs['Scale'].default_value = 205
scuffs.inputs['Detail'].default_value = 3
scuffs.inputs['Distortion'].default_value = .28
link(stretch.outputs[0], scuffs.inputs[0])
grain = make_node('MixRGB', 'Broken nap', -900, -720)
grain.inputs[0].default_value = .36
link(scuffs.outputs['Fac'], grain.inputs[1])
link(existing['Nap'].outputs['Fac'], grain.inputs[2])
threads = make_node('MapRange', 'Exposed threads', -660, -720)
threads.interpolation_type = 'SMOOTHERSTEP'
threads.inputs['From Min'].default_value = .545
threads.inputs['From Max'].default_value = .742
link(grain.outputs[0], threads.inputs[0])
rub = make_node('Attribute', 'Folds and tears', -650, -1040)
rub.attribute_name = mask.name
wear = make_node('Math', 'Friction', -370, -710)
wear.operation = 'MULTIPLY'
link(threads.outputs[0], wear.inputs[0])
link(rub.outputs['Fac'], wear.inputs[1])
tint = make_node('MixRGB', 'Faded crimson yarn', 225, -110)
tint.inputs[2].default_value = (.215, .043, .021, 1)
link(wear.outputs[0], tint.inputs[0])
link(existing['Burnished edge'].outputs[0], tint.inputs[1])
link(tint.outputs[0], existing['Last Ember'].inputs[1])
existing['Dry pigment'].color_ramp.elements[0].position = .409
cape['evidence'] = ['cloth_v3/cape/back/76a8a1e3e12fe57ea930', '20261218-000845-hero1-faded-yarn/v1']
assert np.isfinite(exposure).all() and exposure[lower == 1].mean() > exposure[lower == 0].mean()
print('Upper / lower / torn edge exposure', exposure[lower == 0].mean(),
      exposure[lower == 1].mean(), exposure[tears > .5].mean())
destination.parent.mkdir(exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=str(destination), copy=True, compress=True)
