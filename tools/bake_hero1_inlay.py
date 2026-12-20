"""Bake the right pauldron's Blender gold factor independently of GLB simplification.

Run inside tools/with-temp.ps1 with Blender -b --factory-startup --disable-autoexec
production/models/hero1/assembly/latest/model.blend --python-exit-code 1
-P tools/bake_hero1_inlay.py -- <scratch>. The source blend is never saved.
"""
import sys
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from hero1_runtime import OUTPUT, decode, read_array


def unwrap(obj):
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    mesh = obj.data
    # The packed paint image still reads the original UV channel during baking.
    source = mesh.uv_layers.active
    tree = mesh.materials[0].node_tree
    paint = tree.nodes['Image Texture']
    if not paint.inputs['Vector'].is_linked:
        uv = tree.nodes.new('ShaderNodeUVMap')
        uv.uv_map = source.name
        tree.links.new(uv.outputs['UV'], paint.inputs['Vector'])
    atlas = mesh.uv_layers.new(name='GoldAtlas')
    mesh.uv_layers.active = atlas
    source.active_render = True
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=np.radians(60), island_margin=0.002,
                             margin_method='FRACTION', correct_aspect=False)
    bpy.ops.object.mode_set(mode='OBJECT')
    return mesh.uv_layers['GoldAtlas']


def export_streams(mesh, atlas, folder):
    doc, binary = decode((OUTPUT / 'assembly.glb').read_bytes())
    node = next(n for n in doc['nodes'] if n['name'] == 'Pauldron.R')
    p = doc['meshes'][node['mesh']]['primitives'][0]
    pos, normal = [read_array(doc, binary, p['attributes'][k]) for k in ('POSITION', 'NORMAL')]
    ids = read_array(doc, binary, p['indices']).ravel()
    triangles = [t for t in mesh.loop_triangles if t.material_index == 0]
    verts = np.asarray([t.vertices[:] for t in triangles]).ravel()
    loops = np.asarray([t.loops[:] for t in triangles]).ravel()
    xyz = np.asarray([v.co[:] for v in mesh.vertices])[:, [0, 2, 1]]
    xyz[:, 2] *= -1
    if not np.allclose(xyz[verts], pos[ids], rtol=0, atol=1e-7):
        raise ValueError('Runtime triangle order differs from the assembly. Rebuild before baking.')
    uv = np.asarray([item.uv[:] for item in atlas.data], dtype='<f4')[loops]
    uv[:, 1] = 1 - uv[:, 1]
    if not np.isfinite(uv).all() or uv.min() < -1e-5 or uv.max() > 1.00001:
        raise ValueError('Invalid bake atlas')
    # Split only UV seams. Every corner keeps the exact game position and normal.
    _, keep, inverse = np.unique(np.column_stack([ids, uv]), axis=0, return_index=True, return_inverse=True)
    pos[ids[keep]].tofile(folder / 'positions.bin')
    normal[ids[keep]].tofile(folder / 'normals.bin')
    uv[keep].tofile(folder / 'uv.bin')
    inverse.reshape(-1, 3)[:, [0, 2, 1]].astype('<i4').tofile(folder / 'indices.bin')
    print('Inlay geometry', len(triangles), 'triangles', len(pos), '->', len(keep), 'vertices', flush=True)
    return loops, normal[ids]


def bake(folder, size=4096, detail=False):
    scene = bpy.context.scene
    obj = bpy.data.objects['Pauldron.R']
    mesh = obj.data
    mat = mesh.materials[0]
    if 'Fluted steel and gold' not in mat.name or obj.modifiers:
        raise ValueError('Unexpected shoulder source')
    atlas = unwrap(obj)
    loops, normals = export_streams(mesh, atlas, folder)
    image = bpy.data.images.new('Gold factor', width=size, height=size, alpha=False, float_buffer=True)
    image.colorspace_settings.name = 'Non-Color'
    for material in mesh.materials:
        tree = material.node_tree
        target = tree.nodes.new('ShaderNodeTexImage')
        target.image = image
        tree.nodes.active = target
        emission = tree.nodes.new('ShaderNodeEmission')
        emission.inputs[0].default_value = (0, 0, 0, 1)
        if material == mat:
            # Route the exact mix factor used by the metal finish to emission.
            group = tree.nodes['Group.001']
            finish = group.node_tree
            factor = finish.nodes['Mix (Legacy).001'].inputs[0].links[0].from_socket
            finish.interface.new_socket(name='GoldMask', in_out='OUTPUT', socket_type='NodeSocketFloat')
            finish.links.new(factor, finish.nodes['Group Output'].inputs['GoldMask'])
            tree.links.new(group.outputs['GoldMask'], emission.inputs[0])
            main_emission = emission
        output = next(n for n in tree.nodes if n.type == 'OUTPUT_MATERIAL' and n.is_active_output)
        tree.links.new(emission.outputs[0], output.inputs['Surface'])
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 1
    scene.cycles.device = 'CPU'
    if 'FINISHED' not in bpy.ops.object.bake(type='EMIT', margin=6, margin_type='EXTEND',
                                              use_selected_to_active=False, uv_layer=atlas.name):
        raise RuntimeError('Cycles failed to bake the inlay')
    pixels = np.empty(size * size * 4, dtype=np.float32)
    image.pixels.foreach_get(pixels)
    mask = pixels.reshape(size, size, 4)[::-1, :, 0]
    if detail:
        # A small separable tent filter retains subpixel coverage at full resolution.
        for axis in (0, 1):
            mask = (np.roll(mask, 1, axis) + 2 * mask + np.roll(mask, -1, axis)) * 0.25
        np.rint(np.clip(mask, 0, 1) * 255).astype('uint8').tofile(folder / 'gold4k.bin')
        # Bake interpolated runtime split normals in Godot object space. This rigid
        # plate needs no tangent basis and follows the bone with its model matrix.
        color = mesh.color_attributes.new(name='InlayNormals', type='FLOAT_COLOR', domain='CORNER')
        values = np.ones((len(mesh.loops), 4), dtype=np.float32)
        values[loops, :3] = normals * 0.5 + 0.5
        color.data.foreach_set('color', values.ravel())
        tree = mat.node_tree
        attr = tree.nodes.new('ShaderNodeVertexColor')
        attr.layer_name = color.name
        tree.links.new(attr.outputs['Color'], main_emission.inputs[0])
        tree.nodes.active = next(n for n in tree.nodes if n.type == 'TEX_IMAGE' and n.image == image)
        if 'FINISHED' not in bpy.ops.object.bake(type='EMIT', margin=6, margin_type='EXTEND',
                                                 use_selected_to_active=False, uv_layer='GoldAtlas'):
            raise RuntimeError('Failed to bake high mesh normals')
        image.pixels.foreach_get(pixels)
        field = pixels.reshape(size, size, 4)[::-1, :, :3]
        field = field.reshape(size // 2, 2, size // 2, 2, 3).mean(axis=(1, 3))
        np.rint(np.clip(field, 0, 1) * 255).astype('uint8').tofile(folder / 'normal2k.bin')
        return
    # Average four coverage samples per texel to smooth narrow inlays.
    mask = mask.reshape(size // 2, 2, size // 2, 2).mean(axis=(1, 3))
    if not np.isfinite(mask).all() or mask.max() < 0.8 or mask.min() > 0.1:
        raise ValueError('Empty or invalid gold mask')
    print('Inlay mask', mask.shape, 'atlas coverage', float((mask > 0.5).mean()), flush=True)
    np.rint(np.clip(mask, 0, 1) * 255).astype('uint8').tofile(folder / 'mask.bin')


if __name__ == '__main__':
    bake(Path(sys.argv[-1]), detail='--detail' in sys.argv)
