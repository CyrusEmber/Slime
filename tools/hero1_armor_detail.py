"""Millimetre-space finishing tools for the Hero1 high-poly armor snapshots."""
from math import cos, pi, sin

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import barycentric_transform


def unit(a):
    return a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1.e-10)


def fade(x):
    x = np.clip(x, 0., 1.)
    return x*x*(3-2*x)


def points(obj, normals=False):
    a = np.empty((len(obj.data.vertices), 3), dtype=np.float32)
    obj.data.vertices.foreach_get('normal' if normals else 'co', a.ravel())
    m = np.array(obj.matrix_world)
    if normals:
        return unit(a @ np.linalg.inv(m[:3, :3]))
    return 1000 * (a @ m[:3, :3].T + m[:3, 3])


def put(obj, xyz):
    m = np.array(obj.matrix_world.inverted())
    local = (xyz.reshape(-1, 3)/1000) @ m[:3, :3].T + m[:3, 3]
    obj.data.vertices.foreach_set('co', np.asarray(local, np.float32).ravel())
    obj.data.update()


def widen(obj, count, width, lift, transpose=False, pins=()):
    """Keep the crown center and both buried feet. Ease off toward pointed ends."""
    p = points(obj)
    rows = p.reshape(count, -1, 3).transpose(1, 0, 2) if transpose else p.reshape(-1, count, 3)
    across = unit(rows[:, -1] - rows[:, 0])
    mid = .5*(rows[:, -1] + rows[:, 0])
    n = rows[:, count//2] - mid
    n = unit(n - (n*across).sum(-1, keepdims=True)*across)
    u = ((rows-mid[:, None])*across[:, None]).sum(-1)
    v = ((rows-mid[:, None])*n[:, None]).sum(-1)
    t = np.linspace(0., 1., len(rows))
    k = fade(np.minimum(t, 1-t)/.085) * np.clip(u[:, -1]/u[:, -1].max(), 0, 1)
    for pin in pins:
        d = np.linalg.norm(mid-points(pin).mean(0), axis=1)
        k *= fade((d-2.1)/3.8)
    dr = (width-1)*u[..., None]*across[:, None]
    dr += (lift-1)*(v - .19*v[:, count//2, None])[..., None]*n[:, None]
    rows += k[:, None, None]*dr
    put(obj, p)


def tie_in(obj, ridge, toe=False):
    """Ease the root into the raised centerline at its nearest station."""
    p = points(obj)
    root = p.reshape(5, -1, 3).transpose(1, 0, 2)[::-1] if toe else p.reshape(-1, 7, 3)
    spine = points(ridge)
    path = spine.reshape(5, -1, 3)[2] if toe else spine.reshape(-1, 7, 3)[:, 3]
    tip = root[0, root.shape[1]//2]
    tangent = np.diff(path, axis=0)
    u = ((tip-path[:-1])*tangent).sum(1)/(tangent*tangent).sum(1)
    stations = path[:-1]+tangent*np.clip(u, 0, 1)[:, None]
    delta = stations[np.argmin(np.linalg.norm(stations-tip, axis=1))]-tip
    w = fade(1-np.arange(len(root))/(30 if toe else 14))
    root += w[:, None, None]*delta*(.47 if toe else .81)
    put(obj, p)


def crest(obj, rows, cols, column, width, rise, ends=5):
    """Widen a ridge built into a plate, without displacing its two borders."""
    p = points(obj)
    a = p[:rows*cols].reshape(rows, cols, 3)
    n = points(obj, True)[:rows*cols].reshape(rows, cols, 3)
    t = np.minimum(np.arange(rows), np.arange(rows)[::-1])
    k = fade((t-1)/ends)[:, None]
    for s in (-1, 1):
        i = column+s
        a[:, i] += (width-1)*k*(a[:, i]-a[:, column])
        a[:, i] += .3*rise*k*n[:, i]
    a[:, column] += rise*k*n[:, column]
    put(obj, p)


def triangles(obj):
    mesh = obj.data
    mesh.calc_loop_triangles()
    ids = np.empty((len(mesh.loop_triangles), 3), np.int32)
    mesh.loop_triangles.foreach_get('vertices', ids.ravel())
    return ids


def tree(obj):
    ids = triangles(obj)
    return BVHTree.FromPolygons(points(obj).tolist(), ids.tolist(), all_triangles=True), ids


def distance(grid, value):
    """Convert a signed level set on a loft into transverse mm on its surface."""
    u, v = np.gradient(grid, axis=(0, 1))
    a, b = np.gradient(value.astype(float))
    area = np.linalg.norm(np.cross(u, v), axis=-1)
    slope = np.linalg.norm(a[..., None]*v - b[..., None]*u, axis=-1)
    return value * area / np.maximum(slope, 1.e-8)


class Plate:
    """Define cuts on just the outward sheet. Transfer the same field to its relief."""

    def __init__(self, obj, rows, cols, mask=None):
        self.obj = obj
        self.p = points(obj)
        self.n = points(obj, True)
        self.indices = np.arange(rows*cols).reshape(rows, cols)
        self.grid = self.p[self.indices]
        self.valid = np.zeros(len(self.p), bool)
        self.valid[self.indices] = True if mask is None else mask
        self.bands = []

    def add(self, mm, scale, weight=1.):
        d = np.zeros((len(self.p), 2))
        d[self.indices, 0] = mm/scale
        d[self.indices, 1] = np.asarray(weight)*min(1., scale)**.65
        self.bands.append(d)

    def apply(self, metals, relief=()):
        fields = np.column_stack([self.n, *self.bands])
        if relief:
            ids = triangles(self.obj)
            ids = ids[self.valid[ids].all(axis=1)]
            xyz = [Vector(p) for p in self.p]
            hull = BVHTree.FromPolygons(xyz, ids.tolist(), all_triangles=True)
            axes = tuple(Vector(row) for row in np.eye(3))

            def sample(pt):
                hit, _, i, _ = hull.find_nearest(Vector(pt))
                tri = ids[i]
                w = barycentric_transform(hit, *(xyz[j] for j in tri), *axes)
                return np.asarray(w) @ fields[tri]

            for obj in relief:
                values = np.array([sample(p) for p in points(obj)])
                carve(obj, values, np.ones(len(values), bool), metals, True)
        if not carve(self.obj, fields, self.valid, metals, False):
            raise ValueError(f'Joint missed {self.obj.name}')


# V9 profile. The raised lip and the bottom are different faces with sharp edges.
PROFILE = ((-1.13, 0.), (-.67, .086), (-.32, -.211), (.31, -.212), (.60, .008), (.83, 0.))


def carve(obj, fields, valid, metals, relief):
    """Split shared edges once, including the edge of any adjacent uncut face.

    Operate on BMesh to retain the original UV seams, face-corner attributes,
    weights, sharp edges and named point fields. Only alter the joint band.
    """
    mesh = obj.data
    cuts, offsets = np.asarray(PROFILE).T
    bands = range(3, fields.shape[1], 2)
    near = np.zeros(len(mesh.polygons), bool)
    mesh.calc_loop_triangles()
    tri = triangles(obj)
    parents = np.empty(len(tri), np.int32)
    mesh.loop_triangles.foreach_get('polygon_index', parents)
    ok = valid[tri].all(axis=1)
    for col in bands:
        d = fields[tri, col]
        touched = (d.min(1) <= cuts[-1]) & (d.max(1) >= cuts[0])
        near[parents[ok & touched & (fields[tri, col+1].max(1) > .001)]] = True
    if not near.any():
        return 0

    old_attrs = {a.name for a in mesh.attributes if not a.name.startswith('.')}
    if mesh.has_custom_normals:
        values = np.empty((len(mesh.loops), 3), np.float32)
        mesh.corner_normals.foreach_get('vector', values.ravel())
        mesh.attributes.new('Original normal', 'FLOAT_VECTOR', 'CORNER').data.foreach_set(
            'vector', values.ravel())
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.faces.ensure_lookup_table()
    faces = dict.fromkeys(bm.faces[i] for i in np.flatnonzero(near))
    # A zero-depth end can still introduce collinear points on the edge of
    # its neighbour. Fan that face explicitly so an exporter cannot skip them.
    neighbors = {other: len(other.verts) for f in faces for e in f.edges
                 for other in e.link_faces if other not in faces}
    data = {v: fields[v.index] for face in faces for v in face.verts}
    eps = .002
    for col in bands:
        for limit in cuts:
            for face in list(faces):
                verts = list(face.verts)
                d = [data[v][col] - limit for v in verts]
                if min(d) >= -eps or max(d) <= eps:
                    continue
                seam = []
                for i, v in enumerate(verts):
                    if abs(d[i]) <= eps:
                        seam.append(v)
                    elif (d[i] > eps and d[i-1] < -eps) or (d[i] < -eps and d[i-1] > eps):
                        a = verts[i-1]
                        t = d[i-1]/(d[i-1]-d[i])
                        _, new = bmesh.utils.edge_split(bm.edges.get((a, v)), a, t)
                        data[new] = (1-t)*data[a] + t*data[v]
                        data[new][col] = limit
                        seam.append(new)
                if len(seam) != 2:
                    raise ValueError((obj.name, limit, d))
                if bm.edges.get(seam) is None:
                    added, loop = bmesh.utils.face_split(face, *seam)
                    faces[added] = None
                    loop.edge.smooth = False
    ends = [f for f, old in neighbors.items() if len(f.verts) != old]
    if ends:
        bmesh.ops.poke(bm, faces=ends, center_mode='MEAN_WEIGHTED')
    start = len(mesh.materials)
    count = 0
    for f in faces:
        center = np.mean([data[v] for v in f.verts], 0)
        active = [i for i in bands if cuts[0] < center[i] < cuts[-1] and center[i+1] > .27]
        if not active:
            continue
        d = center[min(active, key=lambda i: abs(center[i]))]
        gold = mesh.materials[f.material_index].name.endswith(('Rolled gold', 'Inlay', 'Bevel'))
        if cuts[2] <= d <= cuts[3]:
            f.material_index = start + (3 if gold else 0)
            count += 1
        elif d < cuts[2]:
            f.material_index = start + (2 if gold else 1)
        elif d < cuts[4]:
            f.material_index = start + (3 if gold else 0)
    if not count:
        bm.free()
        if 'Original normal' in mesh.attributes:
            mesh.attributes.remove(mesh.attributes['Original normal'])
        return 0
    inverse = obj.matrix_world.to_3x3().inverted()
    for v, a in data.items():
        h = [np.interp(a[i], cuts, offsets)*a[i+1] for i in bands]
        value = min(h) if min(h) < -.001 else max(h)
        if abs(value) > 1.e-6:
            v.co += inverse @ (Vector(a[:3]).normalized()*(value*(.00126 if relief else .001)))
    for m in metals:
        mesh.materials.append(m)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    if 'Original normal' in mesh.attributes:
        a = mesh.attributes['Original normal']
        normals = np.empty((len(mesh.loops), 3), np.float32)
        a.data.foreach_get('vector', normals.ravel())
        slots = np.empty(len(mesh.polygons), np.int32)
        mesh.polygons.foreach_get('material_index', slots)
        totals = np.empty(len(mesh.polygons), np.int32)
        mesh.polygons.foreach_get('loop_total', totals)
        faces = np.repeat(np.arange(len(totals)), totals)
        normals[slots[faces] >= start] = 0
        mesh.normals_split_custom_set(normals.tolist())
        mesh.attributes.remove(mesh.attributes['Original normal'])
    # Blender drops the optional sharp_face flag if every face is smooth.
    if mesh.validate() or old_attrs - set(mesh.attributes.keys()) - {'sharp_face'}:
        raise ValueError(f'Invalid cut or attribute loss on {obj.name}')
    return count


def islands(mesh):
    links = [[] for _ in mesh.vertices]
    for edge in mesh.edges:
        a, b = edge.vertices
        links[a].append(b)
        links[b].append(a)
    used = set()
    for i in range(len(links)):
        if i in used:
            continue
        members = [i]
        used.add(i)
        for j in members:
            for k in links[j]:
                if k not in used:
                    used.add(k)
                    members.append(k)
        yield members


def wear_mesh(obj):
    return obj.name.endswith('Rubs and nicks') or obj.name.startswith('Hairline scuffs.')


class Surface:
    """Ray target containing the actual plate bevels and their raised ornaments."""

    def __init__(self, objects):
        xyz, faces, gilded = [], [], []
        start = 0
        for obj in objects:
            mesh = obj.data
            ids = triangles(obj)
            xyz.append(points(obj))
            faces.append(ids+start)
            start += len(mesh.vertices)
            slots = np.empty(len(ids), np.int32)
            mesh.loop_triangles.foreach_get('material_index', slots)
            gold = np.array([m.name.endswith(('Rolled gold', 'Bevel', 'Inlay', 'Burnished studs',
                                              'Burnished joint', 'Oxidised inset'))
                             for m in mesh.materials])[slots]
            if obj.name == 'Pauldron.R':
                def mask(name):
                    a = np.empty(len(mesh.vertices), np.float32)
                    mesh.attributes[name].data.foreach_get('value', a)
                    return a[ids].mean(axis=1)
                for name in ['RibA', 'RibB']+[f'Fillet{i}' for i in range(7)]:
                    width = 1.05 if name.startswith('Rib') else .31
                    gold |= (mask('Sweep.Feather') > .5) & (abs(mask('Sweep.'+name)) < width)
            gilded.append(gold)
        self.ids = np.concatenate(faces)
        self.gold = np.concatenate(gilded)
        self.bvh = BVHTree.FromPolygons(np.concatenate(xyz).tolist(), self.ids.tolist(),
                                       all_triangles=True)

    def missed(self, obj):
        test, ids = tree(obj)
        hit = {v for i, _ in test.overlap(self.bvh) for v in ids[i]}
        return [g for g in islands(obj.data) if hit.isdisjoint(g)]

    def reseat(self, old, obj):
        xyz = points(obj)
        for i, p in enumerate(xyz):
            q = Vector(p)
            _, n, _, _ = old.bvh.find_nearest(q)
            a = old.bvh.ray_cast(q+1.8*n, -n, 3.6)[0]
            b = self.bvh.ray_cast(q+1.8*n, -n, 3.6)[0]
            if a is not None and b is not None and .001 < (b-a).length < .95:
                xyz[i] += np.asarray(b-a)
        put(obj, xyz)
        # A cut can run through the middle of a small nick. Rebuild its contact
        # against the local facet while keeping the old lip and bed depths.
        for g in self.missed(obj):
            center = Vector(xyz[g].mean(0))
            _, normal, _, _ = self.bvh.find_nearest(center)
            heights = []
            for i in g:
                q = Vector(xyz[i])
                hit = self.bvh.ray_cast(q+1.5*normal, -normal, 3.)[0]
                if hit is None:
                    raise ValueError((obj.name, g[0], 'No seating surface'))
                heights.append((q-hit).dot(normal))
            xyz[g] -= np.asarray(normal)*(.5*(min(heights)+max(heights)))
        put(obj, xyz)


class Marks:
    """Chased chips and scores, with a dark bed and a bright metal lip."""

    def __init__(self, obj, seed):
        self.obj = obj
        self.rng = np.random.default_rng(seed)
        self.verts, self.faces, self.slots = [], [], []
        self.scores = self.chips = self.crossings = 0

    def touch(self, at, lift):
        hit, _, tri, _ = self.surface.bvh.ray_cast(at + 6*self.normal, -self.normal, 12)
        if hit is None:
            raise ValueError(f'Missed {self.base} near {at}')
        self.verts.append(tuple(hit + self.normal*float(lift)))
        return self.surface.gold[tri]

    def score(self, p, dx, dy, length, width):
        rng = self.rng
        steps = int(length/.21)+6
        noise = np.interp(np.linspace(0, 1, steps), np.linspace(0, 1, 11), rng.uniform(-.08, .08, 11))
        bend, tip, skip = rng.uniform(-.32, .32), rng.uniform(.08, .69), rng.uniform(.53, .9)
        gold_hits = []
        for i, t in enumerate(np.linspace(0, 1, steps)):
            amp = .045+.955*max(0., sin(pi*t))**.79
            r = width*.5*amp*(1.25-.5*t+noise[i])*(1+tip*np.exp(-((t-.39)**2)/.006))
            u = p + dx*float((t-.5)*length) + dy*float(bend*sin(t*pi)+noise[i]*.39)
            row = len(self.verts)
            gold = [self.touch(u+dy*float(r*f), h*(.27+.73*amp)) for f, h in
                    [(-1, -.10), (-.70, .077), (.15, .045), (.47, .117), (.73, .1), (1, -.085)]]
            gold_hits.append(gold[2])
            if i:
                gilt = gold_hits[-2] or gold[2]
                dark = 2 if gilt else 0 if width > .58 or .28 < t < .44 else 4
                light = 3 if gilt else 1
                for j, slot in enumerate((dark, dark, light if t < skip else 4, light, 2 if gilt else 4)):
                    k = row+j
                    self.faces.append((k-6, k, k+1, k-5))
                    self.slots.append(slot)
        self.crossings += int(any(gold_hits) and not all(gold_hits))
        self.scores += 1

    def chip(self, p, dx, dy, span):
        count = 12
        profile = self.rng.uniform(.79, 1.16, count)
        glint = self.rng.uniform(-.46, .57)
        width = span*self.rng.uniform(.43, .71)
        for ring, (rad, lift) in enumerate([(1, -.075), (.81, .103), (.56, .126), (.36, .048)]):
            row = len(self.verts)
            for j in range(count):
                angle = j*2*pi/count
                u = p+float(rad*profile[j])*(.5*span*cos(angle)*dx+.5*width*sin(angle)*dy)
                gilt = self.touch(u, lift)
                if ring:
                    k, nxt = row+j, row+(j+1) % count
                    self.faces.append((k-count, nxt-count, nxt, k))
                    lit = sin(angle+glint) < -.32 and ring == 2
                    self.slots.append((3 if gilt else 1) if lit else (2 if gilt else 0 if ring >= 2 else 4))
        self.faces.append(tuple(range(row, row+count)))
        self.slots.append(2 if gilt else 0)
        self.chips += 1

    def panel(self, obj, cols, strokes, nicks, ribs=(), mirror=False, up=(0, 0, 1)):
        """Anchors are original grid indices, or world X and Z for the two wings."""
        self.base = obj.name
        self.surface = Surface([obj, *ribs])
        xyz, normals = points(obj), points(obj, True)
        for row, col, *mark in strokes+nicks:
            if cols:
                idx = row*cols+col
                p, n = Vector(xyz[idx]), Vector(normals[idx])
            else:
                side = -1 if row > 0 else 1
                def sample(x, z):
                    return self.surface.bvh.ray_cast(Vector((-abs(row)+x, side*132, col+z)),
                                                     Vector((0, -side, 0)), 132)
                p, n, _, _ = sample(0, 0)
                # Span the broad wing, including the flutes that rise above it.
                a, b, c, d = [sample(x, z)[0] for x, z in
                              [(-5, 0), (5, 0), (0, -4), (0, 4)]]
                if all(q is not None for q in (a, b, c, d)):
                    n = (b-a).cross(d-c).normalized()*(-side)
            axis = Vector(up)
            if abs(axis.dot(n)) > .95:
                axis = Vector((1, 0, 0))
            lateral = axis.cross(n).normalized()
            vertical = n.cross(lateral)
            if mirror:
                lateral.negate()
                p += lateral*float(self.rng.uniform(-2., 2.))+vertical*float(self.rng.uniform(-1.6, 1.6))
            deg = mark[0] if len(mark) > 1 else self.rng.uniform(-70, 70)
            angle = (deg+self.rng.uniform(-8., 8.))*pi/180
            dx = lateral*cos(angle)+vertical*sin(angle)
            dy = n.cross(dx).normalized()
            self.normal = n
            if len(mark) == 1:
                self.chip(p, dx, dy, mark[0])
            else:
                self.score(p, dx, dy, mark[1], mark[2])

    def append(self):
        # Preserve the original mesh and material order used by the board export.
        obj = self.obj
        m = obj.data
        bm = bmesh.new()
        bm.from_mesh(m)
        inv = obj.matrix_world.inverted()
        verts = [bm.verts.new(inv @ (Vector(p)/1000)) for p in self.verts]
        for face, slot in zip(self.faces, self.slots, strict=True):
            f = bm.faces.new([verts[i] for i in face])
            f.material_index = slot
        bm.to_mesh(m)
        bm.free()
        m.update()
        if m.validate():
            raise ValueError(f'Invalid wear on {obj.name}')
        print(f'{obj.name}: +{self.scores} scores ({self.crossings} over gilt), +{self.chips} chips')
