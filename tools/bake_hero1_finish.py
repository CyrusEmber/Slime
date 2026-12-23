"""Blender background worker. Bake a 128 mm swatch of V14's procedural steel, in linear space."""
import sys
from pathlib import Path

import bpy
import numpy as np


def bake(target, size=1024):
    material = next(m for m in bpy.data.objects['Breast.Shell'].data.materials
                    if 'Torso | Steel' in m.name).copy()
    # The group uses Object coordinates in metres. X and Z are horizontal and up.
    scene = bpy.data.scenes.new('Steel swatch')
    bpy.context.window.scene = scene
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 4
    mesh = bpy.data.meshes.new('Steel')
    mesh.from_pydata([(x, -.09, z) for x, z in
                      [(-.064, .78), (.064, .78), (.064, .908), (-.064, .908)]], [], [(0, 1, 2, 3)])
    mesh.update()
    uv = mesh.uv_layers.new()
    for loop, xy in zip(uv.data, [(0, 0), (1, 0), (1, 1), (0, 1)], strict=True):
        loop.uv = xy
    obj = bpy.data.objects.new('Sample', mesh)
    scene.collection.objects.link(obj)
    mesh.materials.append(material)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    tree = material.node_tree
    image = bpy.data.images.new('Linear bake', size, size, float_buffer=True, alpha=True)
    image.colorspace_settings.name = 'Non-Color'
    node = tree.nodes.new('ShaderNodeTexImage')
    node.image = image
    tree.nodes.active = node
    result = np.empty((size, size, 4), dtype='f')
    pixels = np.empty(result.size, dtype='f')
    for mode, channel in [('NORMAL', 0), ('ROUGHNESS', 2), ('DIFFUSE', 3)]:
        if mode == 'DIFFUSE':
            tree.nodes['Principled BSDF'].inputs['Metallic'].default_value = 0
        bpy.ops.object.bake(type=mode, margin=0, pass_filter={'COLOR'} if mode == 'DIFFUSE' else set())
        image.pixels.foreach_get(pixels)
        values = pixels.reshape(result.shape)
        if mode == 'NORMAL':
            result[:, :, :2] = values[:, :, :2]
        else:
            result[:, :, channel] = values[:, :, 0]
    print('Normal XY, roughness, pigment', np.percentile(result, [1, 50, 99], axis=(0, 1)))
    if not np.isfinite(result).all() or np.any(result.std(axis=(0, 1)) < 0.0001):
        raise ValueError('Missing material variation')
    # Fold the border into its opposite side so filtered repeats remain continuous.
    for axis in (0, 1):
        result = np.roll(result, size // 2, axis=axis)
        band = result.swapaxes(axis, 0)
        overlap = size // 16
        mix = np.linspace(0, 1, overlap, dtype='f')[:, None, None]
        band[:overlap] = band[-overlap:] * (1 - mix) + band[:overlap] * mix
        result = band[:-overlap].swapaxes(axis, 0)
    result[:, :, 3] /= .168
    with target.open('xb') as stream:
        stream.write(np.rint(np.clip(result[::-1], 0, 1) * 255).astype('u1').tobytes())


if __name__ == '__main__':
    bake(Path(sys.argv[-1]))
