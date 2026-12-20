"""Run with Blender -b --factory-startup --python-exit-code 1 -P tools/hero1_arms.py."""
from pathlib import Path
import sys
from math import pi
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

root = Path(__file__).resolve().parents[1]
revision = 12
out = root / f'production/.local/hero1/build/hero1_arms_v{revision}'
out.mkdir(parents=True,exist_ok=True)
source = root / 'production/models/hero1/armor.blend'
views = {
    'Front': ((0, 5, 767), (0, -1, 0), 740, 400),
    'Left': ((0, 5, 742), (1, 0, 0), 270, 340),
    'Right': ((0, 5, 742), (-1, 0, 0), 270, 340),
    'Back': ((0, 5, 767), (0, 1, 0), 740, 400),
    'Top': ((0, 5, 767), (0, 0, 1), 740, 290),
    'Detail': ((235, 5, 727), (.68, -1, .12), 260, 306),
}


def cameras():
    for key, (target, direction, w, h) in views.items():
        cam = bpy.data.objects.new('Arms.' + key, bpy.data.cameras.new('Arms.' + key))
        scene.collection.objects.link(cam)
        cam.location = Vector(target) * .001 + Vector(direction) * 2
        cam.rotation_euler = Vector(direction).to_track_quat('Z', 'Y').to_euler()
        if key == 'Top':
            cam.rotation_euler = (0, 0, 0)
        cam.data.type = 'ORTHO'
        cam.data.ortho_scale = max(w, h) * .001
    scene.camera = scene.objects['Arms.Front']
    scene.render.resolution_x, scene.render.resolution_y = 1480, 800


def render(label):
    prefs = bpy.context.preferences.addons['cycles'].preferences
    prefs.refresh_devices()
    if any(d.type == 'OPTIX' for d in prefs.devices):
        prefs.compute_device_type = 'OPTIX'
        for d in prefs.devices:
            d.use = d.type == 'OPTIX'
        scene.cycles.device = 'GPU'
    scene.cycles.samples = 16
    scene.cycles.use_denoising = True
    bpy.data.collections['08 | Fit preview.R'].hide_render = False
    for key, (_, _, w, h) in views.items():
        if '--draft' in sys.argv:
            if key not in ('Detail', 'Front'):
                continue
            scene.cycles.samples = 5
        scene.camera = scene.objects['Arms.' + key]
        scale = 4 if key == 'Detail' else 2
        scene.render.resolution_x, scene.render.resolution_y = w * scale, h * scale
        scene.render.filepath = str(out / f'{label}-{key}.png')
        bpy.ops.render.render(write_still=True)


if '--before' in sys.argv:
    bpy.ops.wm.open_mainfile(filepath=str(root/f'production/.local/hero1/arms/v{revision-1}/model.blend'))
    scene = bpy.context.scene
    render('Before')
    sys.exit(0)


def sleeve_relief(vertices, triangles):
    selected = vertices[triangles].mean(axis=1)
    local = (selected[:, 0] > 125) & (selected[:, 0] < 270) & (selected[:, 2] > 710) & (selected[:, 2] < 850)
    tree = BVHTree.FromPolygons(vertices, triangles[local], all_triangles=True)
    along = unit(np.array([.64, -.12, -1]))
    lateral = unit(np.cross([0, 1, 0], -along))
    angles = np.arange(128)*pi/64
    rays = np.outer(np.cos(angles), lateral) + np.outer(np.sin(angles), np.cross(lateral, along))
    centers = [np.array([225.36, 15.72, 737]) + distance*along for distance in np.linspace(-72, -31, 121)]
    radii = np.array([[46-tree.ray_cast(Vector(center+46*ray), Vector(-ray), 46)[3] for ray in rays]
                      for center in centers], dtype=float)
    assert np.isfinite(radii).all()
    radii = np.minimum(radii, np.median(radii, axis=0)+3)
    def blur(values, width, axis):
        padded = np.pad(values, [(width,width) if dim == axis else (0,0) for dim in range(2)],
                        mode='wrap' if axis else 'edge')
        weights = np.exp(-.5*(np.arange(-width,width+1)/(width*.45))**2)
        return np.apply_along_axis(lambda row: np.convolve(row, weights/weights.sum(), 'valid'), axis, padded)
    surface = blur(blur(radii, 6, 0), 4, 1)
    return np.clip(surface-blur(surface, 32, 0), -2.5, 2.5)


def sections():
    path = root / 'ref/models/hero1/originals/whole/16ba05a3-90a0-44dc-97d7-5a598770106e_0.glb'
    cache = out / 'sections.csv'
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(path))
    obj = max((o for o in bpy.context.scene.objects if o.type == 'MESH'), key=lambda o: len(o.data.vertices))
    v = np.empty((len(obj.data.vertices), 3), np.float32)
    obj.data.vertices.foreach_get('co', v.ravel())
    mat = np.array(obj.matrix_world)
    v = (v @ mat[:3, :3].T + mat[:3, 3]) * 1000
    ids = np.empty((len(obj.data.polygons), 3), np.int32)
    obj.data.polygons.foreach_get('vertices', ids.ravel())
    tri = v[ids[(np.abs(v[:, 0]) > 122)[ids].all(1)]]
    lo, hi = tri[:, :, 2].min(1), tri[:, :, 2].max(1)
    rows = []
    for z in range(810, 614, -5):
        a = tri[(lo < z) & (hi >= z)]
        b = np.roll(a, 1, axis=1)
        mask = (a[:, :, 2] < z) != (b[:, :, 2] < z)
        p, q = a[mask], b[mask]
        pts = p + (q-p) * ((z-p[:, 2])/(q[:, 2]-p[:, 2]))[:, None]
        sides = []
        for side in (1, -1):
            arm = pts[side*pts[:, 0] > 125 + .41*(810-z), :2] * [side, 1]
            low, high = arm.min(0), arm.max(0)
            sides.extend([*((low+high)/2), *(high-low)])
        rows.append([z, *sides])
    np.savetxt(cache, rows, delimiter=',', header='z,Lx,Ly,Lwidth,Ldepth,Rx,Ry,Rwidth,Rdepth', fmt='%.6f')
    return np.loadtxt(cache, delimiter=',', skiprows=1), sleeve_relief(v, ids)


def unit(a):
    return a / np.linalg.norm(a, axis=-1, keepdims=True)


def cubic(rows, t):
    x, y = np.array(rows, float).T
    m = np.gradient(y, x)
    i = np.clip(np.searchsorted(x, t)-1, 0, len(x)-2)
    d = x[i+1]-x[i]
    f = (t-x[i])/d
    return y[i]*(1+2*f)*(1-f)**2 + y[i+1]*(3-2*f)*f**2 + d*f*(1-f)*((1-f)*m[i]-f*m[i+1])


cuts, relief = sections()

def station(z):
    row = cuts[cuts[:, 0] == z][0]
    return (row[1:5] + row[5:])/2


bpy.ops.wm.open_mainfile(filepath=str(source))
scene = bpy.context.scene
cameras()
materials = [bpy.data.materials[k] for k in ('Cuirass | brushed steel', 'Satin border', 'Recess', 'Edge glint', 'Cuisse | dark lining')]
groups = []
for side in 'LR':
    group = bpy.data.collections.new('12 | Vambrace.' + side)
    scene.collection.children.link(group)
    groups.append(group)

glb_elbow = np.array([*station(740)[:2], 740]) + [5, -5, -8]
glb_wrist = np.array([*station(635)[:2], 635]) + [7, -5, -5]
length = np.linalg.norm(glb_wrist-glb_elbow)
elbow = glb_elbow + [-11, 4, -1]
front_angle, side_angle = np.deg2rad([32.5, 13.5])
axis = unit(np.array([np.tan(front_angle), -np.tan(side_angle), -1]))
wrist = elbow + axis*length
outer = unit(np.cross([0, 1, 0], -axis))
aft = np.cross(outer, axis)
print('JOINTS mm', elbow, wrist, length, axis)


def frame(t, a, w, h, centre=elbow):
    return centre + np.asarray(t)[..., None]*axis + (w*np.cos(a))[..., None]*outer + (h*np.sin(a))[..., None]*aft


def mesh(name, xyz, faces, colors, sharp=()):
    verts = np.asarray(xyz).reshape(-1, 3) * .001
    assert np.isfinite(verts).all() and len(faces) == len(colors)
    data = bpy.data.meshes.new(name + '.L')
    data.from_pydata(verts.tolist(), [], faces)
    assert not data.validate(), name
    data.update()
    for mat in materials:
        data.materials.append(mat)
    data.polygons.foreach_set('material_index', np.asarray(colors, dtype=np.int32))
    data.polygons.foreach_set('use_smooth', np.ones(len(faces), bool))
    edges = {tuple(sorted(e)) for e in sharp}
    for e in data.edges:
        if tuple(sorted(e.vertices)) in edges:
            e.use_edge_sharp = True
    obj = bpy.data.objects.new(data.name, data)
    groups[0].objects.link(obj)
    return obj


def grid_faces(rows, cols, loop=False):
    return [(i*cols+j, (i+1)*cols+j, (i+1)*cols+(j+1)%cols, i*cols+(j+1)%cols)
            for i in range(rows-1) for j in range(cols if loop else cols-1)]


def arc(grid):
    return np.vstack([np.zeros(grid.shape[1]), np.cumsum(np.linalg.norm(np.diff(grid, axis=0), axis=2), axis=0)])


def reflow(g, width, count, end_width=None):
    along = unit(np.gradient(g, axis=0))
    across = unit(np.gradient(g, axis=1))
    distance = arc(g)
    distance[1:] = np.cumsum(np.diff(distance, axis=0)*np.linalg.norm(np.cross(along, across), axis=2)[1:], axis=0)

    def bands(w):
        if w >= 8:
            return np.array([0, .8, 1.85, 2.28, 2.82, w-1, w, w+.9])[:, None]
        return np.array([0, .45, 1.1, w-1, w-.38, w, w+.54, w+1.32])[:, None]
    start, end = bands(width), bands(end_width or width)
    assert distance[-1].min() > start[-1, 0]+end[-1, 0]
    target = np.vstack([start + np.zeros_like(distance[0]),
                        np.linspace(start[-1], distance[-1]-end[-1], count+1)[1:-1],
                        distance[-1]-end[::-1]])
    return np.stack([np.stack([np.interp(t, d, xyz) for xyz in col.T], axis=1)
                     for col, t, d in zip(g.transpose(1, 0, 2), target.T, distance.T)], axis=1)


def plate(name, grid, width, thickness, seam=0, end_width=None, fold=None, keel=None):
    loop = not seam
    if seam:
        grid = reflow(grid.transpose(1, 0, 2), seam, 72).transpose(1, 0, 2)
    if fold is None:
        g = reflow(grid, width, 56, end_width)
    else:
        # Pin the gold ridge to the actual break between the two facets.
        top = reflow(grid[:fold+1], width, 26, 2.4)
        bottom = reflow(grid[fold:], 2.4, 15, end_width or width)
        ridge_row = len(top)-1
        g = np.vstack([top, bottom[1:]])
        # Keep the keel and its gold relief continuous across the crease.
        for j in (keel-1, keel+1):
            g[:, j] = .6*g[:, j] + .4*g[:, keel]
    if loop:
        g = g[:, :-1]
    r, c = g.shape[:2]
    da = np.roll(g, -1, axis=1)-np.roll(g, 1, axis=1) if loop else np.gradient(g, axis=1)
    n = unit(np.cross(np.gradient(g, axis=0), da))
    i, j = np.indices((r, c))
    k = np.minimum(i, r-1-i)
    if seam:
        k = np.minimum(k, np.minimum(j, c-1-j))
    rise = np.interp(k, np.arange(8), [.06, .78, 1.09, 1.09, .76, .18, -.14, 0])
    wide = (k == r-1-i) if fold is None else np.ones_like(i, dtype=bool)
    rise[wide] = np.interp(k[wide], np.arange(8), [.06, .92, 1.06, .76, .94, .99, .2, -.04])
    if fold is not None:
        rise[:, keel] += .49
        rise += np.interp(abs(i-ridge_row), [0, 1, 2, 4], [.38, .22, .03, 0])
    face = g + n*rise[..., None]
    # A normal offset crosses itself at the pointed rim and the elbow crease.
    radial = g-elbow
    radial -= (radial @ axis)[..., None]*axis
    back = g - unit(radial)*thickness
    num = r*c
    fs = grid_faces(r, c, loop)

    def finish(f):
        row, col = divmod(f[0], c)
        if fold is not None and (ridge_row-1 <= row <= ridge_row or col in (keel-1, keel)):
            return 1
        band = min(k.flat[p] for p in f)
        if (fold is not None or row >= r-8) and (loop or 6 <= col < c-7):
            return (1, 3, 1, 2, 1, 1, 1, 0)[min(band, 7)]
        return 1 if band < 5 else 0
    ids = [finish(f) for f in fs]
    fs += [tuple(p+num for p in reversed(f)) for f in fs]
    ids += [2]*len(ids)
    edge = [(j, (j+1)%c) for j in range(c if loop else c-1)]
    edge += [(num-c+q, num-c+p) for p, q in edge]
    if seam:
        edge += [(p+c, p) for p in range(0, num-c, c)] + [(p, p+c) for p in range(c-1, num-c, c)]
    fs += [(p, q, q+num, p+num) for p, q in edge]
    ids += [1]*len(edge)
    mesh(name, [face, back], fs, ids, edge + [(p+num, q+num) for p, q in edge])
    return face, n


def sample(cap, uv):
    g, n = cap
    coords = uv * (np.array(g.shape[:2])-1)
    i, j = np.minimum(coords.astype(int), np.array(g.shape[:2])-2).T
    di, dj = (coords - np.stack([i, j], axis=1)).T
    def interp(arr):
        return sum(arr[i+a, j+b] * ((1-abs(di-a))*(1-abs(dj-b)))[:, None]
                   for a in (0, 1) for b in (0, 1))
    return interp(g), unit(interp(n))


def trace(name, cap, controls, width, height, taper=True):
    t = np.linspace(0, 1, 81)[:, None]
    uv = np.hstack([(1-t)**3, 3*t*(1-t)**2, 3*t*t*(1-t), t**3]) @ controls
    pts, normals = sample(cap, uv)
    across = unit(np.cross(normals, np.gradient(pts, axis=0)))
    k = .18+.82*np.sin(t*pi)**.54 if taper else 1
    profile = [(-.5, -.3), (-.5, .25), (-.31, .78), (0, 1), (.31, .78), (.5, .25), (.5, -.3)]
    xyz = np.stack([pts + across*x*width*k + normals*z*height*k for x, z in profile], axis=1)
    c = len(profile)
    faces = grid_faces(len(t), c, True)
    faces += [tuple(range(c)), tuple(reversed(range(xyz.size//3-c, xyz.size//3)))]
    mesh(name, xyz, faces, [1]*len(faces))


def pins(name, cap, uv):
    pts, normals = sample(cap, np.array(uv))
    verts, fs, ids = [], [], []
    for p, n in zip(pts, normals):
        x = unit(np.cross(n, axis))
        y = np.cross(n, x)
        start = len(verts)
        for r, z in [(1.04, -.34), (1.04, .16), (.8, .46), (.46, .64), (.12, .69)]:
            verts.extend([p + z*n + r*(x*np.cos(a) + y*np.sin(a)) for a in np.arange(16)*pi/8])
        fs += [tuple(start+i for i in reversed(f)) for f in grid_faces(5, 16, True)]
        fs += [tuple(reversed(range(start, start+16))), tuple(range(start+64, start+80))]
        ids += [1]*16 + [3]*16 + [1]*34
    mesh(name, verts, fs, ids)


u = np.linspace(0, 1, 121)[:, None]
a = np.linspace(-pi, pi, 193)[None, :]
keel = 103
peak = np.maximum(1-np.abs(a-a[0, keel])/1.72, 0)
start = -16 - 23*peak
end = 25 + 3*peak + 3*np.sin(a)**2 + 3*np.sin(a)
t = start*(1-u) + end*u
base = station(740)[3]/2 - 1.4
bulge = cubic([(0, .85), (.23, 0), (.55, .28), (.85, -.5), (1, .25)], u)
flare = np.clip((np.cos(a)+.38)/.96, 0, 1)
flare = flare**2*(3-2*flare)
fold = 75
sweep = np.minimum(u/u[fold], (1-u)/(1-u[fold]))**1.28
ridge = 6.7*peak**3*(1-.58*u)
profile = bulge + flare*(2.5*(1-u) + (6.5+11*peak**2)*sweep) + 10*sweep*np.maximum(np.sin(a),0)**2
cuff = plate('Couter', frame(t, a+.15*u, base-2+profile+ridge, base+profile), 8.6, 2.05,
             fold=fold, keel=keel)
pins('Couter.Studs', cuff, [(s, j) for s in (.061, .939)
                           for j in (.09, .16, .23, .33, .43, .59, .67, .77, .84, .91)])

stretch = np.clip((u-.16)/.74, 0, 1)
shaft = 10 + u*(length-10)


def wrist_cut(angle):
    # Relieve the palm and thumb, keeping a pointed guard over the back of the hand.
    x = np.cos(angle)
    tip = 1-np.abs(np.sin(angle))
    edge = -1 - 2.8*np.sin(angle) + 1.8*tip + np.maximum(x, 0)*(22+10*tip) - 10*np.minimum(x, 0)**2
    return shaft + edge*stretch**2*(3-2*stretch)


for label, offset in [('Dorsal', 0), ('Volar', pi)]:
    a = np.linspace(-pi/2+.015, pi/2-.015, 151)[None, :] + offset
    crest = (1-np.abs(a-offset)/(pi/2))**6
    t = wrist_cut(a)
    radius = cubic([(0, base-7.7), (.16, 36), (.43, 30), (.73, 24.4), (.86, 23.8), (1, 27.7)], u)
    w = radius + crest*(3.3 if offset == 0 else 1.25)
    h = radius + 1.4
    cap = plate('Vambrace.' + label, frame(t, a, w, h), 5.2, 1.8, 3.2, end_width=8.5)
    for side in (-1, 1):
        trace(f'Vambrace.{label}.Chevron.{side}', cap,
              [(.89, .5+side*j) for j in (.021, .14, .29, .425)], 1.35, .51, False)
        if offset:
            trace(f'Vambrace.Volar.Line.{side}', cap,
                  [(.825, .5+side*.27), (.64, .5+side*.34), (.42, .5+side*.36), (.24, .5+side*.32)], 1.08, .48)
    if not offset:
        for sign in (-1, 1):
            angles = sign*pi/2 + np.linspace(-.19, .19, 17)[None, :]
            lining = frame(wrist_cut(angles), angles, radius-4, radius-2.6)[10:]
            r, c = lining.shape[:2]
            count = r*c
            inner = lining - (np.cos(angles)[..., None]*outer+np.sin(angles)[..., None]*aft)*1.15
            fs = grid_faces(r, c)
            fs += [tuple(p+count for p in reversed(f)) for f in fs]
            boundary = list(range(c)) + list(range(2*c-1, count, c)) + list(range(count-2, count-c-1, -1)) + list(range(count-2*c, 0, -c))
            fs += [(p, q, q+count, p+count) for p, q in zip(boundary, boundary[1:]+boundary[:1])]
            mesh(f'Underlap.{sign}', [lining, inner], fs, [4]*len(fs))
        trace('Vambrace.Spine', cap, [(.11, .5), (.42, .5), (.79, .5), (.906, .5)], 1.88, .8, False)
        for side in (-1, 1):
            for k, (end, span, width) in enumerate([(.835, .35, 1.08), (.692, .26, .95), (.555, .139, .82)]):
                path = [(end, .5+side*.022), (end-.2, .5+side*.065), (.39, .5+side*span), (.231, .5+side*span)]
                trace(f'Vambrace.Branch.{side}.{k}', cap, path, width, .44)
            trace(f'Vambrace.Lancet.{side}', cap, [(.839, .5+side*.24), (.76, .5+side*.387), (.49, .5+side*.38), (.22, .5+side*.39)], .82, .41)
        pins('Vambrace.Studs', cap, [(i, j) for j in (.085, .915) for i in (.28, .4, .53, .695, .85)]
             + [(.856, j) for j in (.26, .448, .552, .74)])


def bvh(obj):
    m = obj.data
    m.calc_loop_triangles()
    tris = [tuple(t.vertices) for t in m.loop_triangles]
    return BVHTree.FromPolygons([obj.matrix_world @ v.co for v in m.vertices], tris, all_triangles=True), tris


bpy.context.view_layer.update()
upper = bpy.data.collections['11 | Upper arms']
seat = bvh(upper.objects['L.Arm.Padding'])[0]
a = np.arange(128)[None, :]*pi/64
rim = np.array([[178+18*np.cos(x), 9+27*np.sin(x), 795+8*np.cos(x)] for x in a[0]])
anchor = np.array([seat.find_nearest(Vector(p*.001))[0] for p in rim])*1000
anchor += np.array([-5, 0, 8])
end = frame(14, a, 31, 32)
bend = frame(-31, a, 33, 37)
cloth = (1-u[..., None])**3*anchor + 3*(u*(1-u)**2)[..., None]*(anchor+[18, 0, -25]) + 3*(u*u*(1-u))[..., None]*bend + u[..., None]**3*end
source_rows = np.clip((u-.075)*1.95, 0, 1)*120
folds = np.column_stack([np.interp(source_rows[:, 0], np.arange(121), column) for column in relief.T])
envelope = np.sin(pi*np.clip((u-.055)/.57, 0, 1))**2
compression = .35+.65*np.sin(a)**2
crease = u - .399 - .046*np.cos(a+.35)
turnback = 2.25*np.exp(-((crease+.053)/.048)**2) - 2.6*np.exp(-(crease/.032)**2)
relief_mm = envelope*(2.5+1.55*folds+compression*turnback)
cloth += relief_mm[..., None]*(np.cos(a)[..., None]*outer+np.sin(a)[..., None]*aft)
fs = grid_faces(len(u), 128, True)
fs += [tuple(range(128)), tuple(reversed(range(cloth.size//3-128, cloth.size//3)))]
mesh('Elbow.Doublet', cloth, fs, [4]*len(fs))


def turn(name, rings, color):
    r, c = rings.shape[:2]
    faces = [tuple(i % (r*c) for i in f) for f in grid_faces(r+1, c, True)]
    mesh(name, rings, faces, [color]*len(faces))


collar = [(-15, 37.9), (-14.6, 38.8), (-13, 39.2), (6, 39), (7, 38), (7, 35.8),
          (-10, 36), (-14, 36.3), (-15, 36.9)]
turn('Couter.Lining', np.vstack([frame(t, a, w, w+1.3) for t, w in collar]), 4)


def check():
    import bmesh
    bpy.context.view_layer.update()
    for left in groups[0].objects:
        right = groups[1].objects[left.name[:-1]+'R']
        a, b = [np.array([v.co[:] for v in o.data.vertices]) for o in (left, right)]
        assert np.array_equal(a*[-1, 1, 1], b)
    for group, side in zip(groups, 'LR'):
        others = [(o.name, bvh(o)[0]) for o in upper.objects if o.name.startswith(side+'.') and ('Lame' in o.name or 'Band' in o.name)]
        for obj in group.objects:
            bm = bmesh.new()
            bm.from_mesh(obj.data)
            assert all(e.is_contiguous for e in bm.edges) and bm.calc_volume(signed=True) > 0, obj.name
            bm.free()
            tree, idx = bvh(obj)
            hits = [(i, j) for i, j in tree.overlap(tree) if not set(idx[i]).intersection(idx[j])]
            assert not hits, (obj.name, len(hits), hits[:3])
            part = obj.name[:-2]
            host = None
            if part.startswith('Couter.') and part != 'Couter.Lining':
                host = 'Couter'
            elif part.startswith('Vambrace.Volar.'):
                host = 'Vambrace.Volar'
            elif part.startswith('Vambrace.') and part not in ('Vambrace.Dorsal', 'Vambrace.Volar'):
                host = 'Vambrace.Dorsal'
            for name, other in others:
                pairs = tree.overlap(other)
                if name[:-2] == host:
                    assert pairs, ('unseated', obj.name)
                    continue
                assert not pairs, (obj.name, name, len(pairs), np.array(obj.data.vertices[idx[pairs[0][0]][0]].co)*1000)
            others.append((obj.name, tree))
    print('CHECK mirrored pairs', len(groups[0].objects))


for obj in groups[0].objects:
    data = obj.data.copy()
    data.name = obj.name[:-1]+'R'
    for v in data.vertices:
        v.co.x *= -1
    data.flip_normals()
    data.update()
    groups[1].objects.link(bpy.data.objects.new(data.name, data))
check()
if '--check' not in sys.argv:
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == 'VIEW_3D':
                region = area.spaces.active.region_3d
                region.view_location = Vector((0, .005, .767))
                region.view_distance = .79
                region.view_rotation = scene.camera.rotation_euler.to_quaternion()
                region.view_perspective = 'ORTHO'
    bpy.ops.wm.save_as_mainfile(filepath=str(out/'Hero1-Arms.blend'), compress=True)
    render('After')
