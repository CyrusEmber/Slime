"""Run with Blender -b assets/models/source/Hero1-Cape.blend -P tools/hero1_cloth.py."""
from pathlib import Path
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

root = Path(__file__).resolve().parents[1]
assert Path(bpy.data.filepath).samefile(root / 'assets/models/source/Hero1-Cape.blend')
out = root / 'assets/models/production/hero1/work/hero1_cloth_v3'
out.mkdir(parents=True,exist_ok=True)
scene = bpy.context.scene
cloth = bpy.data.collections['12 | Cape']
cape, mantle = cloth.objects
with bpy.data.libraries.load(str(root / 'assets/models/production/hero1/work/hero1_helmet_v1/Hero1-Helmet.blend')) as (src, dst):
    dst.collections = ['13 | Helmet']
helmet = dst.collections[0]
scene.collection.children.link(helmet)


def hood_mesh():
    # Height, half width, front, nape and half opening, in millimetres.
    rings = np.array([
        [989, 62, -81, 78, 17], [996, 70, -89, 84, 31], [1004, 77, -95, 88, 43],
        [1016, 79, -99, 93, 52], [1025, 80, -99, 96, 53], [1034, 76, -98, 86, 51],
        [1041, 72, -98, 80, 47], [1057, 69, -99, 77, 41], [1076, 65, -100, 73, 35],
        [1095, 60, -97, 66, 27], [1114, 51, -89, 55, 15], [1128, 41, -80, 42, 1],
        [1137, 30, -62, 31, 0], [1148, 16, -41, 16, 0], [1155, 6, -25, 0, 0]])
    count = 72
    vertices, faces = [], []
    last = []
    for index, (height, width, front, back, gap) in enumerate(rings):
        ring = []
        start = np.arcsin(gap / width)
        for j in range(count + 1):
            if gap == 0 and j == count:
                ring.append(ring[0])
                continue
            t = j / count
            angle = start + (2 * np.pi - 2 * start) * t
            s, c = np.sin(angle), np.cos(angle)
            gather = np.exp(-((height - 1022) / 34)**2)
            crown = min(width / 50, 1)
            edge = min(j, count - j)
            roll = (5 * np.exp(-((edge - 1) / 1.2)**2) - 2 * np.exp(-((edge - 3) / 1.2)**2)) * min(gap / 8, 1)
            ridge = 2.8 * np.exp(-((j - count / 2) / .85)**2)
            crease = (abs(angle - np.pi) - .47 - (1100 - height) * .008 - .05 * s) / .19
            folds = 5.8 * np.exp(-((crease - 1.2) / 1.2)**2) - 3.6 * np.exp(-crease**2)
            tuck = 6.5 * np.cos((height - 1021 + 14 * s**2 + 3 * s) / 5.4) * gather
            fold = crown * (ridge + roll + folds + tuck + 1.4 * np.sin(7 * angle + height / 19))
            x = (width + fold) * s
            y = front + (back - front) * (np.cos(start) - c) / (1 + np.cos(start)) - c * fold
            z = height + gather * (4 * np.sin(3 * angle + height / 14) - 4 * c)
            ring.append(len(vertices))
            vertices.append((x, y, z))
        if last:
            for j in range(count):
                faces.append((last[j], last[j + 1], ring[j + 1], ring[j]))
            if not gap and last[-1] != last[0]:
                faces.append((last[-1], last[0], ring[0]))
        last = ring
    tip = len(vertices)
    vertices.append((0, -12, 1159))
    faces.extend((last[j], last[j + 1], tip) for j in range(count))
    mesh = bpy.data.meshes.new('Hood')
    mesh.from_pydata((np.array(vertices) * .001).tolist(), [], faces)
    assert not mesh.validate()
    obj = bpy.data.objects.new('Hood', mesh)
    cloth.objects.link(obj)
    mesh.materials.append(mantle.data.materials[0])
    obj.modifiers.new('Fold smoothing', 'SUBSURF').levels = 1
    obj.modifiers.new('Turned edge', 'SOLIDIFY').thickness = .0018
    return obj


def apply(obj, mod):
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=mod.name)


hood = hood_mesh()
apply(hood, hood.modifiers[0])
for obj, ratio in [(cape, .126), (mantle, .24)]:
    obj.modifiers.clear()
    dec = obj.modifiers.new('Skin topology', 'DECIMATE')
    dec.ratio = ratio
    apply(obj, dec)
for obj, label in [(cape, 'Cape'), (mantle, 'Mantle'), (hood, 'Hood')]:
    obj.name = label
    obj.data.polygons.foreach_set('use_smooth', np.ones(len(obj.data.polygons), bool))
    print(label, len(obj.data.vertices), 'vertices')
bpy.context.view_layer.update()
graph = bpy.context.evaluated_depsgraph_get()
outer = BVHTree.FromObject(hood, graph)
for item in [*helmet.objects, *bpy.data.collections['10 | Pauldrons'].objects,
             *bpy.data.collections['09 | Cuirass'].objects]:
    assert not outer.overlap(BVHTree.FromObject(item, graph)), item.name
assert outer.overlap(BVHTree.FromObject(mantle, graph))

rig = bpy.data.objects.new('Pilgrim', bpy.data.armatures.new('Pilgrim'))
cloth.objects.link(rig)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode='EDIT')


def bone(name, head, tail, parent=None):
    b = rig.data.edit_bones.new(name)
    b.head, b.tail = Vector(head) * .001, Vector(tail) * .001
    if parent:
        b.parent = rig.data.edit_bones[parent]
    return name


bone('Chest', (0, 0, 715), (0, 0, 941))
bone('Neck', (0, 0, 941), (0, 0, 995), 'Chest')
bone('Head', (0, 0, 995), (0, 0, 1125), 'Neck')
bone('Nape0', (0, 60, 1090), (0, 75, 1050), 'Head')
bone('Nape1', (0, 75, 1050), (0, 86, 1018), 'Nape0')
bone('Nape2', (0, 86, 1018), (0, 88, 1005), 'Nape1')
bpy.ops.object.mode_set(mode='OBJECT')


def bind(obj, weights):
    groups = {}
    for v in obj.data.vertices:
        values = weights(*(v.co * 1000))
        assert abs(sum(values.values()) - 1) < 1e-5 and len(values) <= 4
        for name, weight in values.items():
            if weight > 0:
                if name not in groups:
                    groups[name] = obj.vertex_groups.new(name=name)
                groups[name].add([v.index], float(weight), 'REPLACE')
    obj.parent = rig
    obj.modifiers.new('Skin', 'ARMATURE').object = rig


def hood_weights(x, y, z):
    neck = np.clip((1044 - z) / 65, 0, 1)
    nape = .6 * np.clip((y - 30) / 45, 0, 1) * np.clip((1090 - z) / 44, 0, 1)
    lower = np.clip((1050 - z) / 32, 0, 1)
    return {'Head': (1 - neck) * (1 - nape), 'Neck': neck * (1 - nape),
            'Nape0': nape * (1 - lower), 'Nape1': nape * lower}


def collar_weights(x, y, z):
    neck = .52 * np.clip((z - 960) / 50, 0, 1)
    return {'Chest': 1 - neck, 'Neck': neck}


cape.parent = rig
bind(mantle, collar_weights)
bind(hood, hood_weights)
for obj in helmet.objects:
    world = obj.matrix_world.copy()
    obj.parent, obj.parent_type, obj.parent_bone = rig, 'BONE', 'Head'
    obj.matrix_world = world
bpy.context.view_layer.update()
rig.show_in_front = False
rig.data.display_type = 'STICK'
bpy.ops.object.select_all(action='DESELECT')
rig.select_set(True)
bpy.context.view_layer.objects.active = rig
scene.camera.data.ortho_scale = 1.27
scene.camera.location.z = .58
bpy.ops.wm.save_as_mainfile(filepath=str(out / 'Hero1-Cloth.blend'), copy=True, compress=True)


def material(name, rgb, metal=0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    shader = m.node_tree.nodes['Principled BSDF']
    shader.inputs['Base Color'].default_value = (*rgb, 1)
    shader.inputs['Metallic'].default_value = metal
    shader.inputs['Roughness'].default_value = .43 if metal else .9
    return m


def cape_pigment(uv, colors, width, height):
    mesh = cape.data
    vertices = np.array([loop.vertex_index for loop in mesh.loops])
    pigment = np.ones((height, width, 3), np.float32)
    points = uv * [width, height] - .5
    for tri in mesh.loop_triangles:
        indices = list(tri.loops)
        q = points[indices]
        left, bottom = np.floor(q.min(0)).astype(int)
        right, top = np.ceil(q.max(0)).astype(int)
        a, b, c = q
        dx, dy = b - a
        ex, ey = c - a
        det = dx * ey - ex * dy
        if abs(det) < 1e-8:
            continue
        y, x = np.ogrid[bottom:top + 1, left:right + 1]
        u = ((x - a[0]) * ey - (y - a[1]) * ex) / det
        v = ((y - a[1]) * dx - (x - a[0]) * dy) / det
        rows, cols = np.nonzero((u >= 0) & (v >= 0) & (u + v <= 1))
        ca, cb, cc = colors[vertices[indices], :3]
        pigment[bottom + rows, left + cols] = ca + u[rows, cols, None] * (cb - ca) + v[rows, cols, None] * (cc - ca)
    return pigment


def wool_map(name, width, height, pigment=None):
    rng = np.random.default_rng(76)
    y, x = np.ogrid[:height, :width]

    def grain(span):
        field = rng.standard_normal((height // span + 2, width // span + 2), dtype=np.float32)
        a, b = x // span, y // span
        u, v = (x % span) / span, (y % span) / span
        return ((field[b, a] * (1 - u) + field[b, a + 1] * u) * (1 - v)
                + (field[b + 1, a] * (1 - u) + field[b + 1, a + 1] * u) * v)

    nap = grain(1)
    dye = grain(27) * .055 + grain(7) * .06 + grain(3) * .055 + nap * .095
    pixels = np.ones((height, width, 4), np.float32)
    rgb = pixels[:, :, :3]
    rgb[:] = np.clip(1 + dye, .52, 1.65)[:, :, None] * [.248, .044, .055]
    if pigment is not None:
        image = bpy.data.images['Last Ember | A']
        ink = np.empty(len(image.pixels), np.float32)
        image.pixels.foreach_get(ink)
        ix = np.rint((.5 + ((x + .5) / width - .5) * 560 / 244) * 887).astype(int)
        iy = np.rint(710 - 404 + ((y + .5) / height * 980 - 795) / .317).astype(int)
        mask = ink.reshape(710, 887, 4)[iy.clip(0, 709), ix.clip(0, 886), 0]
        wear = np.clip(.81 + grain(5) * .17 + nap * .28, 0, 1)
        coverage = (mask * wear)[:, :, None]
        rgb[:] = rgb * (1 - coverage) + coverage * [.69, .43, .145]
        rgb *= pigment**(1 / 2.2)
        np.clip(rgb, 0, 1, out=rgb)
    tex = bpy.data.images.new(name, width, height, alpha=False)
    tex.pixels.foreach_set(pixels.ravel())
    tex.pack()
    mat = material(name, (1, 1, 1))
    node = mat.node_tree.nodes.new('ShaderNodeTexImage')
    node.image = tex
    mat.node_tree.links.new(node.outputs[0], mat.node_tree.nodes['Principled BSDF'].inputs[0])
    return mat


def shade_folds(obj):
    mesh = obj.data
    xyz = np.array([v.co[:] for v in mesh.vertices]) * 1000
    x, y, z = xyz.T
    loops = np.empty(len(mesh.loops), np.int32)
    mesh.loops.foreach_get('vertex_index', loops)
    colors = np.ones((len(x), 4), np.float32)
    tree = BVHTree.FromPolygons(xyz, [p.vertices[:] for p in mesh.polygons])
    rays = [Vector((np.cos(a), np.sin(a), h)).normalized()
            for h in (-.65, 0, .65) for a in np.arange(12) * np.pi / 6]
    for v in mesh.vertices:
        n = v.normal
        start = Vector(xyz[v.index]) + n * .15
        occluded = sum(n.dot(d) for d in rays if n.dot(d) > 0 and tree.ray_cast(start, d, 42)[0] is not None)
        colors[v.index, :3] *= max(.10, 1 - occluded * .145)
    if obj == cape:
        uv = np.column_stack((.5 - x / 560, z / 980))[loops]
        singe = np.array([t.value for t in mesh.attributes['Singe'].data])
        fibre = np.random.default_rng(74).random(len(x))
        colors[:, :3] *= (1 - .84 * singe**.30)[:, None]
        colors[:, :3] += (singe**3 * fibre**2)[:, None] * [5.4, 22, .1]
    else:
        mesh.uv_layers.new(name='Wool')
        uv = np.column_stack((.5 + np.arctan2(x, -y) / (2 * np.pi), (z - 880) / 310))[loops]
        for face in mesh.polygons:
            u = uv[face.loop_start:face.loop_start + face.loop_total, 0]
            if np.ptp(u) > .5:
                u[u < .5] += 1
        if obj == hood:
            seam = np.exp(-((abs(x) - 4) / 2.6)**2) * (y > 0)
            colors[:, :3] *= (1 - .6 * seam)[:, None]
    mesh.uv_layers.active.data.foreach_set('uv', uv.astype(np.float32).ravel())
    if obj == cape:
        return wool_map('LastEmber', 1024, 1792, cape_pigment(uv, colors, 1024, 1792))
    color = mesh.color_attributes.new(name='Fold shade', type='FLOAT_COLOR', domain='POINT')
    color.data.foreach_set('color', colors.ravel())
    mesh.color_attributes.active_color = color
    return red


red = wool_map('Garnet', 1024, 512)
for obj in (hood, mantle, cape):
    obj.data.materials.clear()
    obj.data.materials.append(shade_folds(obj))
apply(hood, hood.modifiers[0])
for obj in (cape, mantle, hood):
    obj.select_set(True)
bpy.ops.export_scene.gltf(filepath=str(out / 'Cloth.glb'), use_selection=True, export_animations=False,
                          export_vertex_color='ACTIVE', export_skins=True, export_leaf_bone=False, export_yup=True)

# Separate fitting mannequin, excluded from the clothing asset.
steel = material('Bronzed steel', (.22, .16, .119), .72)
gold = material('Old gold', (.60, .314, .095), .68)
black = material('Recess', (.018, .012, .012), .18)
parts = []
for name, indices in [('Visor', [13]), ('Torso', [7, 9, 10, 11]), ('Leg', [2, 4, 5, 6])]:
    bpy.ops.object.select_all(action='DESELECT')
    for group in bpy.data.collections:
        if not group.name[:2].isdigit() or int(group.name[:2]) not in indices:
            continue
        for obj in group.objects:
            if obj.data.users > 1:
                obj.data = obj.data.copy()
            obj.select_set(True)
            bpy.context.view_layer.objects.active = obj
    bpy.ops.object.convert(target='MESH')
    bpy.ops.object.parent_clear(type='CLEAR_KEEP_TRANSFORM')
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = name
    for slot in obj.material_slots:
        label = slot.material.name.lower()
        slot.material = gold if 'border' in label or 'glint' in label else (
            black if 'lining' in label or 'recess' in label else steel)
    dec = obj.modifiers.new('Preview', 'DECIMATE')
    dec.ratio = .105
    apply(obj, dec)
    parts.append(obj)
for obj in parts:
    obj.select_set(True)
bpy.ops.export_scene.gltf(filepath=str(out / 'Fitting.glb'), use_selection=True, export_animations=False)
