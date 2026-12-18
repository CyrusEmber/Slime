"""Build the cape in a copy of Hero1-Armor.blend with Blender MCP."""
from math import pi
from pathlib import Path
import sys

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

root = Path(__file__).resolve().parents[1]
source = root / 'production/.local/hero1/inputs'
assert Path(bpy.data.filepath).samefile(root / 'production/models/hero1/armor.blend')
scene = bpy.context.scene
armor = [o for o in scene.objects if o.visible_get() and o.type in {'MESH', 'CURVE'}]
collection = bpy.data.collections.new('12 | Cape')
scene.collection.children.link(collection)
rng = np.random.default_rng(74)


def loft(table, t):
    table = np.array(table, float)
    x, v = table[:, 0], table[:, 1:]
    m = np.gradient(v, x, axis=0)
    i = np.clip(np.searchsorted(x, t) - 1, 0, len(x) - 2)
    h = x[i + 1] - x[i]
    f = ((t - x[i]) / h)[..., None]
    a = (1 + 2 * f) * (1 - f)**2
    return (v[i] * a + v[i + 1] * (1 - a) + h[..., None] * f * (1 - f)
            * ((1 - f) * m[i] - f * m[i + 1]))


def collar(a, t):
    s, c = np.sin(a), np.cos(a)
    front = c < 0
    v = t + np.sin(t * pi) * (.028 * np.sin(3 * a + 4 * t) + .014 * np.sin(6 * a - 7 * t))
    left, right, rear, chest = np.moveaxis(loft([
        [0,    96, 82, 119, 113], [.048, 100, 84, 126, 118], [.124, 104, 86, 130, 121],
        [.216, 100, 83, 125, 117], [.30, 93, 79, 112, 105], [.35, 95, 81, 117, 109],
        [.445, 100, 85, 123, 115], [.53, 97, 84, 119, 111], [.628, 86, 77, 102, 93],
        [.68, 88, 80, 108, 98], [.78, 94, 85, 111, 101], [.875, 91, 81, 104, 94],
        [.95, 80, 75, 92, 85], [1, 68, 66, 78, 74],
    ], v), -1, 0)
    gather = (np.sin(5 * a - t * 3) + .55 * np.sin(11 * a + 5 * t))
    x = s * (np.where(s > 0, left, right) + 1.7 * gather)
    y = np.where(front, -chest * np.sqrt(1 - abs(s)**2.65), rear * np.sqrt(1 - abs(s)**3.6))
    y += c * (2.2 * gather + 2.7 * np.sin(2 * a - t * 4))
    azimuth = np.arctan2(x, y)
    low = 974 - np.where(front, 73 * (1 - abs(np.sin(azimuth))**1.27), 53 * np.abs(np.cos(azimuth))**1.56)
    low += 12 * np.exp(-((azimuth + 1.02) / .42)**2)
    high = 1013 - np.where(front, 26 * np.cos(azimuth)**2, 2 * abs(c)) + 3 * np.sin(3 * azimuth + .8)
    z = low + (high - low) * t + 1.45 * gather + 2.2 * np.sin(2 * a + 1) * np.sin(2 * pi * t)
    shoulder = np.exp(-((abs(azimuth) - 1.26) / .55)**2) * (1 - t)**1.6
    x += np.where(s > 0, 4, -6) * shoulder
    z -= np.where(s > 0, 3, 5) * shoulder
    y += 3.3 * np.minimum(c, 0)**2 * (1 - t)
    z -= 5 * np.sin(pi * t) * np.sin(2 * a + 5 * t) * abs(c)**2
    return shape_mantle(np.stack((x, y, z), axis=-1), a, t)


def shape_mantle(points, angle, rise):
    lateral = np.sin(angle)
    forward = -np.cos(angle)
    weight = np.clip((forward + .55) / .85, 0, 1)
    weight = weight**2 * (3 - 2 * weight)
    face = np.maximum(forward, 0)**2
    middle = np.exp(-((rise - .44) / .24)**2)
    tuck = np.exp(-((lateral - .66 + .38 * (rise - .45)) / .29)**2)
    pull = np.exp(-((lateral + .46 - .62 * rise) / .35)**2)
    sweep = np.sin(pi * rise)
    offset = face * (9 * middle - 7 * rise - 4)
    depth = sweep * (5 * pull - 7 * tuck * middle
                     + 2.6 * np.sin(13 * lateral + 6 * rise) * face)
    lift = face * (8 * (1 - rise) + 9 * lateral * sweep - 7 * middle * pull)
    lift += sweep * face * (6 * tuck - 4 * pull + 3 * np.sin(4 * angle + 5 * rise))
    delta = np.stack((offset + .45 * lateral * depth, -forward * depth, lift), axis=-1)
    return points + (weight * (.18 + .82 * face))[..., None] * delta


def drape(u, z):
    w, y, bow, depth = np.moveaxis(loft([
        [0, 312, 256, 117, 63], [175, 302, 215, 106, 61], [300, 265, 185, 87, 51],
        [475, 209, 155, 62, 41], [660, 168, 139, 35, 32], [785, 150, 126, 18, 25],
        [850, 142, 122, 12, 21], [900, 131, 119, 7, 18], [960, 77, 112, 7, 14],
    ], z), -1, 0)
    t = (950 - z) / 950
    x = -w * u + 6 * t * np.sin(z * .009 + 3 * u) + 5 * t * t
    y -= bow * abs(u)**2.55
    y += t * (6 * np.sin(5 * u - 4 * t) + 9 * np.sin(8 * u + 7 * t))
    f = u + .014 * np.sin(5 * t + 4 * u) + .009 * np.sin(12 * t - 2 * u) * t
    release = np.clip((800 - z) / 365, 0, 1)
    release = release**2 * (3 - 2 * release)
    pleats = [(-.94, -.88, .042, .62), (-.715, -.65, .065, .95),
              (-.51, -.40, .071, 1.10), (-.37, -.22, .039, .37),
              (-.225, -.095, .064, .94), (-.024, .002, .052, .54),
              (.045, .186, .070, 1.05), (.293, .416, .065, 1.07),
              (.47, .618, .067, 1.12), (.704, .804, .047, .75), (.904, .953, .05, .54)]
    fold_depth = depth * (1 - .49 * np.exp(-((z - 798) / 115)**2 - (u / .46)**4))
    for i, (top, bottom, radius, strength) in enumerate(pleats):
        drift = .015 * np.sin(7 * t + i * 1.4) + .012 * np.cos(11 * t - i)
        d = f - top - (bottom - top) * release + drift
        b = d / (radius * (1 + .18 * np.cos(i * 2.2 + t * 6)))
        weight = strength * (.94 + .13 * np.sin(i * 3.7 + t * 7))
        fold = .40 * np.exp(-((b + 1.42) / 1.24)**2) - .79 * np.exp(-b**2)
        y += depth * weight * fold
    y += (1.1 + 1.8 * t) * np.sin(71 * f + np.sin(11 * t)) * np.sin(9 * t + u * 5)
    y += 7 * np.exp(-((z - 900) / 55)**2) * np.maximum(0, u)
    return np.stack((x, y, z), axis=-1)


def hem(u):
    profile = [(-1, 287), (-.95, 358), (-.922, 321), (-.894, 200), (-.85, 249), (-.811, 156),
               (-.76, 195), (-.696, 136), (-.655, 166), (-.59, 103), (-.54, 135), (-.46, 111),
               (-.375, 59), (-.33, 114), (-.29, 94), (-.216, 202), (-.16, 171), (-.118, 119),
               (-.08, 163), (.018, 90), (.054, 48), (.127, 117), (.185, 86), (.258, 135),
               (.324, 81), (.435, 142), (.51, 110), (.581, 182), (.68, 142), (.74, 195),
               (.81, 221), (.85, 164), (.88, 238), (.911, 201), (.953, 372), (1, 297)]
    h = np.interp(u, *zip(*profile))
    for n, scale in [(40, 13), (82, 10), (174, 8), (355, 5)]:
        h += np.interp(u, np.linspace(-1, 1, n), rng.normal(0, scale, n))
    return h


def cape_grid():
    u = np.linspace(-1, 1, 401)
    seam = collar(np.arcsin(-u * .79), .04 + .145 * u**4)
    seam[:, 1] -= 5
    fall = np.r_[np.linspace(0, 1, 32, endpoint=False)[:, None] * (seam[:, 2] - 815),
                 seam[:, 2] - np.r_[np.arange(815, 420, -5), np.arange(420, 5, -2)][:, None]]
    z = seam[:, 2] - fall
    grid = drape(u, z)
    t = np.clip(fall / 105, 0, 1)
    delta = seam - grid[0]
    grid[:, :, 0] += delta[:, 0] * np.exp(-fall / 17)
    grid[:, :, 1] += delta[:, 1] * (1 - t)**2 * (1 + 2 * t)
    grid[:, :, 1] += 9 * u**4 * np.sin(pi * t)
    for _ in range(3):
        grid[:, 1:-1, 1] += .22 * (grid[:, 2:, 1] + grid[:, :-2, 1] - 2 * grid[:, 1:-1, 1])
    height = hem(u)
    damage = z - height
    wear = damage / np.sqrt(1 + (np.gradient(height) / 2)**2)
    cuts = [(-.941, 432, 6, 43), (-.83, 283, 3, 22), (-.664, 219, 6, 47), (-.56, 156, 4, 26),
            (-.232, 386, 3, 24), (-.197, 246, 5, 35), (-.093, 138, 2, 18), (.142, 123, 3, 24),
            (.31, 239, 4, 41), (.36, 288, 2, 17), (.512, 315, 4, 29), (.711, 199, 3, 18),
            (.842, 273, 5, 24), (.954, 401, 7, 47), (.985, 461, 3, 25)]
    for x, h, width, length in cuts:
        dy = (z - h) / length
        dx = (u - x) * 255 + dy * width * .49 + np.sin(z * .35) * .83
        tear = (abs(dx) + width * (abs(dy)**1.32 - 1) + rng.normal(0, .67, z.shape))
        damage = np.minimum(damage, tear)
        wear = np.minimum(wear, tear)
    connected = np.zeros_like(damage, dtype=bool)
    connected[0] = True
    for i in range(1, len(damage)):
        spans = np.flatnonzero(np.diff(np.r_[False, damage[i] >= 0, False]))
        for a, b in spans.reshape(-1, 2):
            connected[i, a:b] = connected[i - 1, a:b].any()
    damage[~connected] = -abs(damage[~connected])
    return grid, damage, np.maximum(0, wear)


def cut_cloth(grid, field, wear):
    rows, cols = field.shape
    p = np.arange(rows * cols).reshape(rows, cols)[:-1, :-1].ravel()
    quads = p[:, None] + [0, cols, cols + 1, 1]
    d = field.ravel()
    keep = d >= 0
    index = np.cumsum(keep) - 1
    points = grid.reshape(-1, 3)
    verts = list(points[keep])
    edge = wear.ravel()[keep].tolist()
    count = keep[quads].sum(axis=1)
    faces = index[quads[count == 4]].tolist()
    splits = {}
    for quad in quads[(count > 0) & (count < 4)]:
        for tri in [quad[[0, 1, 2]], quad[[2, 3, 0]]]:
            face = []
            for a, b in zip(tri, np.roll(tri, -1)):
                if keep[a]:
                    face.append(index[a])
                if keep[a] != keep[b]:
                    key = min(a, b), max(a, b)
                    if key not in splits:
                        k = np.clip(d[a] / (d[a] - d[b]), .12, .88)
                        splits[key] = len(verts)
                        verts.append(points[a] * (1 - k) + points[b] * k)
                        edge.append(0.)
                    face.append(splits[key])
            if face:
                faces.append(face)
    return np.array(verts), faces, np.array(edge)


def cloth(name, verts, faces, thickness):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata((verts * .001).tolist(), [], faces)
    assert not mesh.validate(), name
    mesh.update()
    mesh.polygons.foreach_set('use_smooth', np.ones(len(faces), dtype=bool))
    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    solid = obj.modifiers.new('Wool thickness', 'SOLIDIFY')
    solid.thickness = thickness * .001
    solid.offset = 0
    solid.material_offset = 1
    solid.thickness_clamp = .9
    solid.use_thickness_angle_clamp = True
    return obj


verts, faces, edge = cut_cloth(*cape_grid())
cape = cloth('Cape | Ashen Pilgrim', verts, faces, .52)
cols = 192
rows = 65
angles, rise = np.meshgrid(np.arange(cols) * 2 * pi / cols, np.linspace(0, 1, rows))
cowl = collar(angles, rise).reshape(-1, 3)
p = np.arange(rows * cols).reshape(rows, cols)[:-1].ravel()
q = p + np.where(p % cols == cols - 1, 1 - cols, 1)
wrap = cloth('Cape | Folded mantle', cowl, np.stack((p, p + cols, q + cols, q), axis=1).tolist(), 1.05)


def check():
    bpy.context.view_layer.update()
    graph = bpy.context.evaluated_depsgraph_get()
    pieces = {o: BVHTree.FromObject(o, graph) for o in (cape, wrap)}
    issues = []
    for o, tree in pieces.items():
        m = o.evaluated_get(graph).data
        hits = [(i, j) for i, j in tree.overlap(tree) if i < j and
                set(m.polygons[i].vertices).isdisjoint(m.polygons[j].vertices)]
        print(o.name, len(m.vertices), 'vertices, self intersections', len(hits))
        if hits:
            print('self', np.round([np.array(m.polygons[i].center) * 1000 for i, j in hits[:8]], 1))
            issues.append(o.name)
    for o in armor:
        m = o.evaluated_get(graph).to_mesh()
        pts = [o.matrix_world @ v.co for v in m.vertices]
        other = BVHTree.FromPolygons(pts, [p.vertices[:] for p in m.polygons])
        for item, tree in pieces.items():
            hits = tree.overlap(other)
            if hits:
                polygons = item.evaluated_get(graph).data.polygons
                where = np.array([polygons[i].center for i, j in hits]) * 1000
                print('Contact', o.name, item.name, len(hits), where.min(0).round(), where.max(0).round())
                issues.append(o.name)
        o.evaluated_get(graph).to_mesh_clear()
    hits = pieces[cape].overlap(pieces[wrap])
    print('Shoulder seam', len(hits), 'contacts')
    print('Hem', verts.min(0).round(), verts.max(0).round())
    assert hits and not issues, issues


check()


def crest_mask():
    path = root / 'ref/models/shared/artwork/last-ember/crest-standard-and-fractured.png'
    sheet = bpy.data.images.load(str(path))
    sheet.colorspace_settings.name = 'Non-Color'
    pixels = np.empty(len(sheet.pixels), dtype=np.float32)
    sheet.pixels.foreach_get(pixels)
    red = pixels.reshape(sheet.size[1], sheet.size[0], 4)[::-1, :, 0]
    gold = np.clip((red[:710, :887] - .14) / .65, 0, 1)
    bpy.data.images.remove(sheet)
    image = bpy.data.images.new('Last Ember | A', 887, 710, alpha=False, is_data=True)
    ink = np.ones((710, 887, 4), dtype=np.float32)
    ink[:, :, :3] = gold[::-1, :, None]
    image.pixels.foreach_set(ink.ravel())
    image.update()
    image.pack()
    return image


coords = np.column_stack((.5 - verts[:, 0] / 244, 1 - (404 + (795 - verts[:, 2]) / .317) / 710))
uv = cape.data.uv_layers.new(name='Last Ember')
loops = np.empty(len(cape.data.loops), dtype=np.int32)
cape.data.loops.foreach_get('vertex_index', loops)
uv.data.foreach_set('uv', coords[loops].astype(np.float32).ravel())
attr = cape.data.attributes.new('Singe', 'FLOAT', 'POINT')
attr.data.foreach_set('value', np.exp(-edge / 2.45).astype(np.float32))


def wool(name, insignia):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (.068, .004, .007, 1)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    link = mat.node_tree.links.new
    bsdf = nodes.get('Principled BSDF')
    bsdf.location = (830, 130)
    nodes.get('Material Output').location = (1150, 130)
    bsdf.inputs['Roughness'].default_value = .82
    bsdf.inputs['Specular IOR Level'].default_value = .125
    bsdf.inputs['Sheen Weight'].default_value = .16
    bsdf.inputs['Sheen Tint'].default_value = (.27, .065, .053, 1)

    def node(kind, x, y, label):
        n = nodes.new('ShaderNode' + kind)
        n.location = (x, y)
        n.label = label
        return n

    def ramp(x, y, label, signal, low, high):
        n = node('ValToRGB', x, y, label)
        for elem, (pos, color) in zip(n.color_ramp.elements, (low, high)):
            elem.position = pos
            elem.color = (*color, 1)
        link(signal, n.inputs[0])
        return n.outputs[0]

    def mix(x, y, label, factor, base, tint):
        n = node('MixRGB', x, y, label)
        link(factor, n.inputs[0])
        link(base, n.inputs[1])
        n.inputs[2].default_value = (*tint, 1)
        return n.outputs[0]

    def product(x, y, label, a, b):
        n = node('Math', x, y, label)
        n.operation = 'MULTIPLY'
        link(a, n.inputs[0])
        link(b, n.inputs[1])
        return n.outputs[0]

    coord = node('TexCoord', -1430, 100, 'Wool')
    dye = node('TexNoise', -1120, 100, 'Mottling')
    dye.inputs['Scale'].default_value = 128
    dye.inputs['Detail'].default_value = 6
    fiber = node('TexNoise', -1120, -280, 'Nap')
    fiber.inputs['Scale'].default_value = 1130
    fiber.inputs['Detail'].default_value = 2.5
    for noise in (fiber, dye):
        link(coord.outputs['Object'], noise.inputs['Vector'])
    bump = node('Bump', 544, -330, 'Short fibers')
    bump.inputs['Strength'].default_value = .33
    bump.inputs['Distance'].default_value = .00041
    link(fiber.outputs[0], bump.inputs['Height'])
    link(bump.outputs['Normal'], bsdf.inputs['Normal'])
    color = ramp(-810, 105, 'Oxblood', dye.outputs[0],
                 (.27, (.020, .0017, .0024)), (.74, (.072, .0058, .007)))
    burn = node('Attribute', -835, 382, 'Frayed edge')
    burn.attribute_name = 'Singe'
    scorch = product(-492, 363, 'Ash', burn.outputs['Fac'], fiber.outputs[0])
    face = ramp(-249, 352, 'Hot threads', scorch, (.15, (0, 0, 0)), (.63, (1, 1, 1)))
    color = mix(45, 200, 'Burnished edge', face, color, (.425, .079, .008))
    if insignia:
        uv = node('UVMap', -1380, 820, 'Back panel')
        uv.uv_map = 'Last Ember'
        emblem = node('TexImage', -1100, 820, 'Standard crest')
        emblem.image = crest_mask()
        emblem.extension = 'CLIP'
        link(uv.outputs['UV'], emblem.inputs[0])
        abrasion = ramp(-770, 741, 'Dry pigment', fiber.outputs[0],
                        (.36, (.008, .008, .008)), (.565, (.91, .91, .91)))
        gold = product(-432, 768, 'Worn gilt', emblem.outputs[0], abrasion)
        color = mix(440, 584, 'Last Ember', gold, color, (.49, .183, .028))
        link(gold, bsdf.inputs['Metallic'])
    link(color, bsdf.inputs['Base Color'])
    return mat


lining = wool('Cape | Oxblood wool', False)
cape.data.materials.append(wool('Cape | Worn gold on crimson', True))
cape.data.materials.append(lining)
wrap.data.materials.append(lining)

out = root / 'production/.local/hero1/build/hero1_cape_v2'
out.mkdir(parents=True,exist_ok=True)
preview = '--draft' in sys.argv
cam = bpy.data.objects['Back']
scene.camera = cam
target = Vector((0, .065, .548))
scene.render.resolution_x = 828
scene.render.resolution_y = 1380
scene.render.image_settings.file_format = 'PNG'
scene.render.image_settings.color_mode = 'RGBA'
scene.render.film_transparent = True


def pose(d):
    cam.location = target + Vector(d) * 2
    cam.rotation_euler = (target - cam.location).to_track_quat('-Z', 'Y').to_euler()
    cam.data.ortho_scale = 1.165


pose((0, 1, 0))
for area in bpy.context.screen.areas:
    if area.type == 'VIEW_3D':
        view = area.spaces.active
        view.overlay.show_overlays = False
        view.shading.color_type = 'MATERIAL'
        view.shading.type = 'MATERIAL'
        view.region_3d.view_location = target
        view.region_3d.view_rotation = cam.rotation_euler.to_quaternion()
        view.region_3d.view_distance = 1.36
        view.region_3d.view_perspective = 'ORTHO'
for item in bpy.context.selected_objects:
    item.select_set(False)
cape.select_set(True)
bpy.context.view_layer.objects.active = cape
if not preview:
    dest = source / 'Hero1-Cape-v2.blend'
    assert not dest.exists(), dest
    bpy.ops.wm.save_as_mainfile(filepath=str(dest), compress=True, copy=True)

prefs = bpy.context.preferences.addons['cycles'].preferences
prefs.compute_device_type = 'OPTIX'
prefs.refresh_devices()
for device in prefs.devices:
    device.use = device.type == 'OPTIX'
scene.cycles.device = 'GPU'
scene.cycles.samples = 5 if preview else 24
scene.cycles.use_denoising = True
scene.render.resolution_percentage = 65 if preview else 100
for light in [o for o in scene.objects if o.type == 'LIGHT']:
    light.hide_render = True
for loc, size, power, tint in [((.71, .74, 1.27), .58, 31, (1, .84, .73)),
                                ((-.56, .52, .63), .74, 10, (.78, .83, 1)),
                                ((.78, -.43, .51), .49, 29, (1, .57, .33)),
                                ((-.56, -.62, 1.34), .54, 42, (1, .83, .67))]:
    light = bpy.data.lights.new('Cape studio', 'AREA')
    light.energy, light.size, light.color = power, size, tint
    ob = bpy.data.objects.new('Cape studio', light)
    scene.collection.objects.link(ob)
    ob.location = loc
    ob.rotation_euler = (target - ob.location).to_track_quat('-Z', 'Y').to_euler()
for name, direction in [('Back', (0, 1, 0)), ('Side', (1, .32, .025)), ('Front', (0, -1, .015))]:
    pose(direction)
    scene.render.filepath = str(out / (name + '.png'))
    bpy.ops.render.render(write_still=True)
