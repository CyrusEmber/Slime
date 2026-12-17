"""blender -b --factory-startup --python-exit-code 1 -P tools/hero1_helmet.py [-- --before | --draft]"""
from pathlib import Path
import heapq
import json
from math import pi
import sys

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

root = Path(__file__).resolve().parents[1]
out = root / 'assets/models/production/hero1/work/hero1_helmet_v4'
out.mkdir(parents=True,exist_ok=True)
base = root / 'assets/models/production/hero1/work/hero1_shoulders_v7/Hero1-Shoulders.blend'
if not base.is_file():
    raise FileNotFoundError(f'Missing pinned shoulder V7: {base}')
source = root / 'assets/models/Ledenary/Hero1/16ba05a3-90a0-44dc-97d7-5a598770106e_0.glb'
draft = '--draft' in sys.argv
before = '--before' in sys.argv


def measure():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(source))
    obj = max((o for o in bpy.context.scene.objects if o.type == 'MESH'), key=lambda o: len(o.data.vertices))
    mesh = obj.data
    v = np.empty((len(mesh.vertices), 3), np.float32)
    mesh.vertices.foreach_get('co', v.ravel())
    mat = np.asarray(obj.matrix_world)
    v = (v @ mat[:3, :3].T + mat[:3, 3]) * 1000
    edges = np.empty((len(mesh.edges), 2), np.int32)
    mesh.edges.foreach_get('vertices', edges.ravel())
    keep = (abs(v[:, 0]) < 72) & (v[:, 2] > 965)
    a, b = v[edges[keep[edges].all(1)]].transpose(1, 0, 2)
    sections = {}
    for z in (978, 988, 998, 1010, 1020, 1030, 1040, 1050, 1060, 1070, 1080, 1090, 1100, 1110, 1120, 1130):
        cross = (a[:, 2] > z) != (b[:, 2] > z)
        p = a[cross]
        d = b[cross] - p
        xy = p[:, :2] + d[:, :2] * ((z - p[:, 2:]) / d[:, 2:])
        sections[z] = np.r_[xy.min(0), xy.max(0)]
    np.savetxt(out/'GLB-sections.csv', [[z,*bounds] for z,bounds in sections.items()], delimiter=',',
               header='height_mm,left_x,front_y,right_x,back_y', comments='', fmt='%.3f')
    return np.array(list(sections.values())), v[v[:, 2].argmax()]


sections, apex = measure()
bpy.ops.wm.open_mainfile(filepath=str(base))
scene = bpy.context.scene
bpy.context.preferences.filepaths.save_version = 0
views = {'Front': (0, -1, 0), 'Left': (1, 0, 0), 'Right': (-1, 0, 0), 'Back': (0, 1, 0),
         'Top': (0, 0, 1), 'Oblique': (.68, -1, .21), 'Fit': (-.47, -1, .24)}
cams = {}
for name, direction in views.items():
    cam = bpy.data.objects.new('Helm.' + name, bpy.data.cameras.new('Helm.' + name))
    scene.collection.objects.link(cam)
    target = Vector((0, -.008, 1.055) if name != 'Fit' else (0, 0, .956))
    cam.location = target + Vector(direction)
    cam.rotation_euler = (target - cam.location).to_track_quat('-Z', 'Y').to_euler()
    if name == 'Top':
        cam.rotation_euler = (0, 0, 0)
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = .56 if name == 'Fit' else .212
    cams[name] = cam


def render(prefix):
    scene.cycles.samples = 4 if draft else 18
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'
    for name, cam in cams.items():
        scene.camera = cam
        w = (820 if draft else 1500) if name == 'Fit' else (480 if draft else 900)
        scene.render.resolution_x = w
        scene.render.resolution_y = w * 4 // 5 if name == 'Fit' else w
        scene.render.filepath = str(out / f'{prefix}-{name}.png')
        bpy.ops.render.render(write_still=True)


if before:
    render('Before')
    sys.exit(0)


group = bpy.data.collections.new('13 | Helmet')
scene.collection.children.link(group)
materials = [bpy.data.materials[k] for k in ('Cuirass | brushed steel', 'Satin border', 'Recess',
                                            'Edge glint', 'Cuisse | dark lining')]


def unit(a):
    return a / np.linalg.norm(a, axis=-1, keepdims=True)


def cubic(knots, values, t):
    x = np.asarray(knots, float)
    y = np.asarray(values, float)
    m = np.gradient(y, x, axis=0)
    i = np.searchsorted(x, t).clip(1, len(x) - 1) - 1
    h = (x[i + 1] - x[i]).reshape((-1,) + (1,) * (y.ndim - 1))
    f = (t - x[i]).reshape(h.shape) / h
    return (y[i] * (1 + 2*f) * (1-f)**2 + y[i+1] * (3-2*f) * f**2
            + h*f*(1-f) * ((1-f)*m[i] - f*m[i+1]))


def bezier(controls, t):
    a = 1-t
    return np.stack((a**3, 3*a*a*t, 3*a*t*t, t**3), axis=1) @ controls


def mesh(name, points, faces, colors, sharp=()):
    data = bpy.data.meshes.new('Helm.' + name)
    data.from_pydata((np.asarray(points).reshape(-1, 3) * .001).tolist(), [], faces)
    assert not data.validate(), name
    data.update()
    ob = bpy.data.objects.new(data.name, data)
    group.objects.link(ob)
    for material in materials:
        data.materials.append(material)
    data.polygons.foreach_set('material_index', np.asarray(colors, np.int32))
    data.polygons.foreach_set('use_smooth', np.ones(len(faces), bool))
    edges = {tuple(sorted(e)) for e in sharp}
    if edges:
        for e in data.edges:
            e.use_edge_sharp = tuple(sorted(e.vertices)) in edges
    return ob


def quads(r, c, wrap=False):
    return [(i*c+j, i*c+(j+1)%c, (i+1)*c+(j+1)%c, (i+1)*c+j)
            for i in range(r-1) for j in range(c if wrap else c-1)]


def rim_distance(g, rim, width):
    r, c = g.shape[:2]
    dist = np.full((r, c), np.inf)
    queue = []
    for k in rim:
        i, j = divmod(k, c)
        dist[i, j] = 0
        heapq.heappush(queue, (0, i, j))
    steps = [(a, b) for a in range(-3, 4) for b in range(-3, 4) if np.gcd(a, b) == 1]
    while queue:
        d, i, j = heapq.heappop(queue)
        if d > dist[i, j] or d > width+1:
            continue
        for a, b in steps:
            y, x = i+a, j+b
            if 0 <= y < r and 0 <= x < c and dist[y, x] > d:
                delta = g[y, x] - g[i, j]
                length = d + (delta @ delta)**.5
                if length < dist[y, x]:
                    dist[y, x] = length
                    heapq.heappush(queue, (length, y, x))
    return np.minimum(dist, width+2)


plates = []


def plate(name, g, thickness, width, sign=1, edges=(0, 1, 2, 3)):
    r, c = g.shape[:2]
    n = sign * unit(np.cross(np.gradient(g, axis=1), np.gradient(g, axis=0)))
    if name == 'Visor':
        for _ in range(22):
            n[1:-1] += .23*(n[2:]+n[:-2]-2*n[1:-1])
            n[:,1:-1] += .23*(n[:,2:]+n[:,:-2]-2*n[:,1:-1])
        n = unit(n)
    count = r*c
    boundary = [list(range(c)), list(range(2*c-1, count, c)), list(range(count-2, count-c-1, -1)),
                list(range(count-2*c, 0, -c))]
    ring = sum(boundary, [])
    if name == 'Visor':
        dist = rim_distance(g, range(c-1, count, c), width)
        f = np.clip(dist / width, 0, 1)
        h = .08*(1-f) + 1.25*(4*f*(1-f))**.72
    else:
        rim = np.arange(count).reshape(r, c)
        borders = (rim[0], rim[:, -1], rim[-1], rim[:, 0])
        dist = rim_distance(g, np.unique(np.concatenate([borders[i] for i in edges])), width)
        h = np.interp(dist, [0, .7, width-.75, width, width+.55], [.08, .85, .85, .05, 0])
    outer = g + n*h[..., None]
    verts = list(np.vstack([outer.reshape(-1, 3), (g - n*thickness).reshape(-1, 3)]))
    field = dist.ravel() - width
    field[np.abs(field) < .01] = .01
    cuts = {}
    faces, colors, sharp = [], [], []
    for face in quads(r, c):
        faces.append(tuple(p+count for p in reversed(face)))
        colors.append(2)
        parts = [[], []]
        for p, q in zip(face, face[1:] + face[:1]):
            parts[int(field[p] > 0)].append(p)
            if field[p]*field[q] < 0:
                edge = tuple(sorted((p, q)))
                if edge not in cuts:
                    f = field[p] / (field[p] - field[q])
                    cuts[edge] = len(verts)
                    verts.append(verts[p] + f*(verts[q] - verts[p]))
                for part in parts:
                    part.append(cuts[edge])
        for col, part in enumerate(parts):
            if len(part) >= 3:
                faces.append(tuple(part))
                colors.append(1-col)
    for p, q in zip(ring, ring[1:] + ring[:1]):
        cut = cuts.get(tuple(sorted((p,q))))
        if cut is None:
            faces.append((q, p, p+count, q+count))
            sharp.append((p,q))
        else:
            faces.append((q, cut, p, p+count, q+count))
            sharp.extend([(p,cut),(cut,q)])
        colors.append(1 if max(field[p], field[q]) < 0 else 2)
        sharp.append((p+count, q+count))
    if sign < 0:
        faces = [tuple(reversed(f)) for f in faces]
    ob = mesh(name, verts, faces, colors, sharp)
    ob['thickness_mm'] = thickness
    ob['rim_mm'] = width
    plates.append(ob)
    return outer, n


def tree(ob):
    m = ob.data
    m.calc_loop_triangles()
    tris = [tuple(t.vertices) for t in m.loop_triangles]
    return BVHTree.FromPolygons([ob.matrix_world @ v.co for v in m.vertices], tris, all_triangles=True), tris


def sample(surface, uv):
    shape = np.array(surface[0].shape[:2])-1
    xy = np.clip(uv, 0, 1)*shape
    i, j = np.minimum(xy.astype(int), shape-1).T
    u, v = (xy - np.stack([i, j], axis=1)).T[..., None]

    def interp(g):
        return (1-u)*((1-v)*g[i, j] + v*g[i, j+1]) + u*((1-v)*g[i+1, j] + v*g[i+1, j+1])

    return interp(surface[0]), unit(interp(surface[1]))


def sweep(name, surface, path, w, h, taper=.3):
    t = np.linspace(0, 1, 96)
    uv = cubic(np.linspace(0, 1, len(path)), path, t)
    p, n = sample(surface, uv)
    if name == 'Crest':
        p[:,2] += 5.1*np.maximum(1-t/.095, 0)**2
        p[:,1] -= 1.25*np.maximum(1-t/.095, 0)**2
    across = unit(np.cross(np.gradient(p, axis=0), n))
    profile = [(-.49, -.25), (-.5, .2), (-.38, .68), (0, 1), (.38, .68), (.5, .2), (.49, -.25)]
    fade = (taper + (1-taper)*np.sin(pi*t)**.7)[:, None]
    rings = np.stack([p + x*w*fade*across + (z*h*fade - .045)*n for x, z in profile], axis=1)
    r, c = rings.shape[:2]
    faces = quads(r, c, True)
    faces.extend([tuple(reversed(range(c))), tuple(range((r-1)*c, r*c))])
    return mesh(name, rings, faces, [1]*len(faces))


neck = sections[1]
axis_x = np.median(sections[3:14, [0, 2]].mean(1))
axis_y = np.median(sections[8:12, [1, 3]].mean(1))
radius = np.median((sections[5:11, 2] - sections[5:11, 0])/2)
scale = np.array([radius*.93/47, (sections[8, 3]-sections[8, 1])*.985/125, (apex[2]-978)/159.6])
origin = np.array([0, axis_y+14, apex[2]])


def fit(points):
    return (np.asarray(points) - [0, 0, 1137.6])*scale + origin


u = np.linspace(0, 1, 101)
v = np.linspace(0, 1, 101)
rails = [
    [(0,-61,1098), (11,-60,1094), (20,-56,1088), (27,-50,1081), (31,-46,1074), (32,-45,1064)],
    [(0,-52,1108), (13,-51,1105), (25,-46,1097), (33,-39,1086), (37,-35,1075), (37,-34,1058)],
    [(0,-30,1117), (16,-29,1113), (31,-25,1100), (41,-20,1084), (44,-19,1065), (40,-30,1048)],
    [(0,-7,1120), (17,-7,1117), (34,-5,1106), (44,-3,1083), (46,-7,1057), (39,-31,1036)],
    [(0,15,1116), (17,15,1114), (34,15,1104), (45,13,1080), (46,0,1049), (37,-33,1026)],
    [(0,37,1103), (17,35,1101), (33,31,1091), (44,25,1068), (46,6,1042), (34,-37,1016)],
    [(0,49,1081), (16,47,1080), (32,42,1074), (43,31,1058), (46,10,1034), (31,-43,1008)],
    [(0,48,1049), (16,46,1049), (31,39,1047), (42,30,1040), (47,8,1023), (22,-50,998)],
    [(0,55,1021), (18,53,1023), (36,44,1021), (49,26,1017), (52,0,1011), (13,-57,988)]]
rows = cubic([0,.1,.24,.37,.51,.64,.74,.88,1], rails, u)
half = cubic([0,.19,.38,.575,.78,1], rows.transpose(1, 0, 2), v).transpose(1, 0, 2)
g = np.concatenate([half[:, :0:-1]*[-1, 1, 1], half], axis=1)
for _ in range(45):
    g[1:-1, 1:-1] += .21*(g[2:, 1:-1]+g[:-2, 1:-1]+g[1:-1, 2:]+g[1:-1, :-2]-4*g[1:-1, 1:-1])
x = g[:, :, 0]
rise = cubic([0,.13,.26,.37,.41,.49,.6,1], [0,2,7,15.5,9,2,0,0], u)
g[:, :, 2] += rise[:, None]*np.exp(-((x/10)**2))
seat = np.exp(-((g[:,:,1]+32)/16)**2 - ((g[:,:,2]-1031)/25)**4)
g[:,:,0] *= 1 - .145*seat
lap = np.clip((-g[:,:,1]-32)/13, 0, 1)*np.clip((1020-g[:,:,2])/12, 0, 1)
g[:,:,0] -= np.sign(g[:,:,0])*lap*2.6
tip = np.clip((1004-g[:,:,2])/13, 0, 1)
tip = tip*tip*(3-2*tip)
g[:,:,0] += np.sign(g[:,:,0])*tip*4.6
g[:,:,1] += tip*2.1
rear = np.clip((g[:,:,1]+40)/88, 0, 1)
rear = rear*rear*(3-2*rear)*np.clip((u[:,None]-.72)/.28, 0, 1)**1.5
g[:,:,2] -= rear*(10 + 2.5*np.exp(-(x/9)**2))
g[:,:,1] += rear*4*np.exp(-(x/10)**2)
cap = plate('Crown', fit(g), 1.7, 4.1, edges=(0, 2))
crown_bvh = tree(plates[0])[0]

sweep('Crest', cap, [(t,.5) for t in np.linspace(.005,.977,16)], 7.3, 2.65, .54)
for side, tag in ((1,'L'), (-1,'R')):
    fork = (.303,.243)
    brow_fork = (.314,.19)
    shoulder = (.696,.31)
    for name, path, w, h in [
        ('Temple', [fork,(.407,.28),(.55,.303),shoulder,(.77,.306),(.86,.265),(.9,.235),(.935,.158),(.972,.027)], 1.48,.67),
        ('Flare', [(.024,.903),(.27,.766),(.48,.675),(.608,.567),(.666,.425),shoulder], 1.8,.8),
        ('CrownRay', [(.37,.016),(.329,.103),brow_fork,fork,(.274,.359),(.235,.462),(.18,.565),(.095,.653),(.022,.714)], 1.42,.66),
        ('BrowRay', [brow_fork,(.237,.299),(.15,.352),(.025,.45)], 1.18,.52),
        ('Occiput', [shoulder,(.675,.235),(.653,.162),(.624,.083),(.602,.027)], .79,.32),
        ('Nape', [(.9,.235),(.936,.276),(.962,.298),(.984,.32)], .86,.36)]:
        sweep(name+'.'+tag, cap, [(a,.5+side*b*.5) for a,b in path], w, h, .56)


def guard():
    stations = [0, .14, .26, .35, .44, .52, .63, .78, .92, 1]
    # Each cubic runs from the face opening to the raised temple edge.
    controls = [
        [(0,-69,1097), (0,-68,1101), (0,-65,1104), (0,-61,1106)],
        [(16,-63,1086), (17,-63,1090), (18,-60,1093), (19,-57,1095)],
        [(28,-53,1077), (29,-53,1081), (30,-50,1084), (31,-47,1086)],
        [(34,-44,1067), (36,-42,1071), (39,-38,1075), (41,-34,1075)],
        [(36,-38,1055), (39,-34,1060), (44,-25,1064), (46,-19,1065)],
        [(33,-38,1044), (40,-33,1049), (46,-20,1052), (48,-7,1053)],
        [(26,-43,1035), (35,-39,1033), (42,-27,1034), (44,-16,1038)],
        [(25,-47,1015), (30,-45,1013), (35,-39,1016), (36,-32,1019)],
        [(17,-55,995), (19.5,-54,995.4), (22,-52,996.2), (24,-49,997)],
        [(10.7,-61,985), (11.4,-60.65,985.1), (12.1,-60.30,985.2), (12.8,-59.95,985.3)]]
    t = np.linspace(0, 1, 161)
    strips = cubic(stations, controls, t)
    strips[83:, 3] = cubic([.52,.63,.78,.92,1], np.array(controls)[5:,3], t[83:])
    strips[:84, 3] = cubic(stations[:6], np.array(controls)[:6,3], t[:84])
    strips[:101, 0] = cubic(stations[:7], np.array(controls)[:7,0], t[:101])
    strips[101:, 0] = cubic(stations[6:], np.array(controls)[6:,0], t[101:])
    grid = fit(np.stack([bezier(s, np.linspace(0,1,41)) for s in strips]))
    direction = unit(np.cross(np.gradient(grid, axis=0), np.gradient(grid, axis=1)))
    offset = np.zeros(grid.shape[:2])
    for ij in np.ndindex(offset.shape):
        p = grid[ij]
        q, normal, _, gap = crown_bvh.find_nearest(Vector(p*.001))
        delta = p - np.array(q)*1000
        if gap < .009 and np.dot(normal, direction[ij]) > .25:
            offset[ij] = max(0, 2.9 - np.dot(delta, direction[ij]))
    for _ in range(130):
        pad = np.pad(offset, 1, mode='edge')
        offset = .25*(pad[1:-1,2:] + pad[1:-1,:-2] + pad[2:,1:-1] + pad[:-2,1:-1])
    offset *= np.clip((.965-t[:,None])/.12, 0, 1)
    cheek = grid + direction*offset[...,None]
    cheek[0,:,0] = 0
    return cheek


cheek = guard()
mask_grid = np.concatenate([cheek[:0:-1]*[-1,1,1], cheek], axis=0)
visor = plate('Visor', mask_grid, 1.45, 6.2, sign=-1)
for side, tag in ((1,'L'), (-1,'R')):
    for name, path, w, h in [
        ('Spur', [(.63,.06),(.65,.33),(.675,.55),(.7,.68)], 1.4,.55),
        ('Hook', [(.44,.01),(.49,.30),(.53,.49),(.58,.74)], 1.3,.47)]:
        sweep(name+'.'+tag, visor, [(.5+side*t*.5,s) for t,s in path], w, h, .58)


def insert(name, stations, material, flutes=0):
    z, width, front, back = np.asarray(stations, float).T
    t = np.linspace(z[0], z[-1], 101)
    w, a, b = cubic(z, np.stack((width, front, back), axis=1), t).T[..., None]
    theta = np.arange(112)*2*pi/112
    c = np.cos(theta)
    y = (a+b)/2 - (b-a)*c/2
    y -= flutes*np.maximum(0,c)**2*np.exp(-(np.sin(theta)/.18)**2)
    if name == 'Coif':
        front = np.maximum(c, 0)
        flare = np.exp(-((t[:,None]-1012)/27)**4)
        w = w - 7.5*np.exp(-((t[:,None]-997)/12)**2)*np.clip((front-.12)/.48, 0, 1)
        y += 9*np.exp(-((t[:,None]-994)/10)**2)*front**2
        y -= 10*flare*front**1.5
        bulge = 6.5*flare*np.exp(-((c-.7)/.23)**2)*np.clip((t[:,None]-1001)/8, 0, 1)
    g = fit(np.stack((w*np.sin(theta), y, np.broadcast_to(t[:,None], y.shape)), axis=2))
    if name == 'Coif':
        shells = [crown_bvh, tree(plates[1])[0]]
        shift = bulge*np.abs(np.sin(theta))
        for i,j in np.argwhere(shift > .05):
            p = Vector(g[i,j]*.001)
            gap = min(shell.find_nearest(p)[3] for shell in shells)*1000
            shift[i,j] = min(shift[i,j], max(0, gap-1.2))
        for _ in range(3):
            shift[1:-1] += .18*(shift[:-2]+shift[2:]+np.roll(shift[1:-1],1,axis=1)
                                +np.roll(shift[1:-1],-1,axis=1)-4*shift[1:-1])
        shift = np.minimum(shift, shift[:, (-np.arange(len(theta))) % len(theta)])
        g[:,:,0] += np.sign(g[:,:,0])*shift*np.clip((t[:,None]-1003)/6, 0, 1)
    r, m = g.shape[:2]
    fs = quads(r,m,True) + [tuple(reversed(range(m))),tuple(range((r-1)*m,r*m))]
    return mesh(name, g, fs, [material]*len(fs))


lining = insert('Coif', [
    (955,37,-41,45),(977,42,-46,49),(996,36,-51,45),(1012,30,-54,40),
    (1035,30,-56,36),(1054,35,-64,37),(1070,32,-63,37),(1083,26,-55,31),
    (1096,17,-42,18),(1104,4,-22,-5)], 4)
cloth = materials[4].copy()
cloth.name = 'Helmet | shadowed lining'
shader = cloth.node_tree.nodes.get('Principled BSDF')
shader.inputs['Base Color'].default_value = (.006,.005,.005,1)
shader.inputs['Roughness'].default_value = .93
shader.inputs['Specular IOR Level'].default_value = .085
lining.data.materials[4] = cloth
jewel = insert('Brow.Finial', [
    (1068,.28,-78,-76.8),(1075,3.6,-75.3,-68.5),(1082,8.2,-72.4,-62.2),
    (1086,12,-70.9,-60.4),(1092,8.1,-69.8,-62.4),(1098,4.1,-68.5,-64),
    (1103,1.1,-66.4,-64.7)], 1, 2.1)
for side, tag in ((1,'L'),(-1,'R')):
    t = np.linspace(0, 1, 72)
    spine = fit(bezier([(.85,-77.5,1070.7),(7,-73,1077),(16,-65,1085),(23,-57,1084)], t))
    axis = unit(np.gradient(spine, axis=0))
    normal = unit(np.cross(axis, [0,1,1]))
    cross = np.cross(axis, normal)
    angle = np.arange(16)*pi/8
    radius = (.6 + .85*np.sin(t*pi)**.7)[:,None,None]
    band = spine[:,None,:] + radius*(normal[:,None,:]*np.cos(angle)[:,None] + cross[:,None,:]*np.sin(angle)[:,None])
    band[:,:,0] *= side
    fs = quads(len(t),16,True) + [tuple(reversed(range(16))),tuple(range(band.size//3-16,band.size//3))]
    if side < 0:
        fs = [tuple(reversed(f)) for f in fs]
    mesh('Brow.Wing.'+tag, band, fs, [1]*len(fs))


def verify():
    bpy.context.view_layer.update()
    obstacles = [o for c in ('09 | Cuirass','10 | Pauldrons') for o in bpy.data.collections[c].objects
                 if o.type == 'MESH' and max(p[2] for p in o.bound_box) > .95]
    trees = [(o.name, tree(o)[0]) for o in obstacles]
    issues = []
    for o in group.objects:
        t, idx = tree(o)
        pairs = [(i, j) for i, j in t.overlap(t) if not set(idx[i]) & set(idx[j])]
        contacts = [(o.name, pairs)]
        if o in plates:
            contacts += [(name, t.overlap(other)) for name, other in trees]
            trees.append((o.name, t))
        for name, hits in contacts:
            if hits:
                p = np.array([o.data.vertices[idx[i][0]].co for i,j in hits])*1000
                issues.append((o.name, name, len(hits)))
                print('CONTACT', issues[-1], p.min(0).round(2), p.max(0).round(2))
                if name == o.name:
                    print('zones', np.unique((p[:,2]//5)*5,return_counts=True))
                    print('triangles', [(idx[i],idx[j]) for i,j in hits[::max(1,len(hits)//6)]])
    assert not issues, issues
    for ob in group.objects:
        m = ob.data
        ids = np.empty(len(m.loops), np.int32)
        m.loops.foreach_get('edge_index', ids)
        assert np.all(np.bincount(ids, minlength=len(m.edges)) == 2), ob.name
    lining_tree = tree(lining)[0]
    finial_tree = tree(jewel)[0]
    assert not finial_tree.overlap(crown_bvh)
    visor_tree = tree(plates[1])[0]
    assert finial_tree.overlap(visor_tree), 'Detached brow finial'
    wings = [tree(group.objects['Helm.Brow.Wing.'+tag])[0] for tag in ('L', 'R')]
    assert not wings[0].overlap(wings[1]), 'Brow wings cross the centerline'
    for wing in wings:
        assert wing.overlap(finial_tree) and wing.overlap(visor_tree), 'Detached brow wing'
        assert not wing.overlap(lining_tree) and not wing.overlap(crown_bvh)
    for ob in plates:
        hits = lining_tree.overlap(tree(ob)[0])
        if hits:
            coords = np.array([lining.data.vertices[lining.data.loop_triangles[i].vertices[0]].co for i,j in hits])*1000
            raise AssertionError((ob.name, len(hits), coords.min(0), coords.max(0)))
    for tag in ('L', 'R'):
        ray = tree(group.objects['Helm.CrownRay.'+tag])[0]
        for branch in ('BrowRay', 'Temple'):
            assert ray.overlap(tree(group.objects[f'Helm.{branch}.{tag}'])[0]), (branch, tag)
    mirror_errors = {}
    for ob in group.objects:
        if ob.name.endswith('.R'):
            continue
        counterpart = group.objects[ob.name.replace('.L', '.R')]
        vertices = counterpart.data.vertices
        assert len(vertices) == len(ob.data.vertices)
        kd = KDTree(len(vertices))
        for vertex in vertices:
            kd.insert(vertex.co, vertex.index)
        kd.balance()
        error = max(kd.find((-v.co.x, v.co.y, v.co.z))[2] for v in ob.data.vertices)*1000
        mirror_errors[ob.name] = error
    assert max(mirror_errors.values()) < .001, mirror_errors
    bounds = np.vstack([np.asarray(o.bound_box) for o in group.objects if o != lining])*1000
    center = np.array([neck[[0,2]].mean(), neck[[1,3]].mean(), 988])
    metrics = {
        'assembly': str(base.relative_to(root)), 'meshes': len(group.objects),
        'glb_neck_estimate_mm': center.tolist(), 'glb_x_axis_mm': float(axis_x),
        'glb_neck_to_head_direction': unit(np.array([axis_x,axis_y,1065])-center).tolist(),
        'glb_apex_mm': apex.tolist(), 'bounds_mm': [bounds.min(0).tolist(),bounds.max(0).tolist()],
        'visor_to_crown_vertex_gap_mm': min(crown_bvh.find_nearest(v.co)[3] for v in plates[1].data.vertices)*1000,
        'mirror_error_mm': mirror_errors,
        'checks': {'self_intersections': 0, 'plate_intersections': 0, 'assembly_obstacles': len(obstacles)}
    }
    (out/'metrics.json').write_text(json.dumps(metrics, indent=2), encoding='utf8')
    print(metrics)


verify()
if '--check' in sys.argv:
    sys.exit(0)
if draft:
    render('Draft')
else:
    scene.camera = cams['Oblique']
    scene.render.resolution_x = scene.render.resolution_y = 900
    scene.cycles.samples = 18
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == 'VIEW_3D':
                reg = area.spaces.active.region_3d
                reg.view_location = (0, -.008, 1.055)
                reg.view_distance = .28
                reg.view_rotation = scene.camera.rotation_euler.to_quaternion()
                reg.view_perspective = 'ORTHO'
    bpy.ops.wm.save_as_mainfile(filepath=str(out/'Hero1-Helmet.blend'), compress=True)
    render('After')
