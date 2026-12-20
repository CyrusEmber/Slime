"""Ashen Dawn shell and inlay construction. Coordinates are left, forward, down in mm."""
from hashlib import sha256
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix

from ashen_dawn_greave import cubic, world


BASE = Path(__file__).resolve().parents[1] / 'production/models/ashen_dawn/parts'
SOURCES = {
    'whole': ('v1', 'c4a5f9752fde850ab9ab91b94e3120cc59615e78576861bd149e09d47f93b8b5'),
    'leg_l': ('v3', 'c37ca05b76c709638e1aa6d642e6816510085e3426aeb278144179c75b009762'),
    'greave_l': ('v6', 'b9e59683b13b3e335e8d15b43ee5f107d7197a45a124abaee416499cc1789a54'),
}


def guides(part, names):
    version, fingerprint = SOURCES[part]
    path = BASE / part / 'model.blend'
    if sha256(path.read_bytes()).hexdigest() != fingerprint:
        raise ValueError(f'Expected {part} {version} as the fitting guide')
    with bpy.data.libraries.load(str(path)) as (_, dst):
        dst.objects = list(names)
    result = {}
    for key, obj in zip(names, dst.objects, strict=True):
        coords = np.empty((len(obj.data.vertices), 3), np.float32)
        obj.data.vertices.foreach_get('co', coords.ravel())
        mat = np.array(obj.matrix_world)
        p = coords @ mat[:3, :3].T + mat[:3, 3]
        result[key] = p * [1000, -1000, -1000] + [0, 0, 1545]
        bpy.data.objects.remove(obj, do_unlink=True)
    return result


def unit(p):
    return p / np.maximum(np.linalg.norm(p, axis=-1, keepdims=True), 1e-10)


def xyz(*p):
    return np.stack(np.broadcast_arrays(*p), axis=-1)


def sample(keys, t):
    return np.moveaxis(cubic(np.asarray(keys, float), t), -1, 0)


def ease(t):
    t = np.clip(t, 0, 1)
    return t*t*(3-2*t)


def mix(a, b, t):
    return a + (b-a)*t


def bezier(a, b, c, d, t):
    return (1-t)**3*a + 3*t*(1-t)**2*b + 3*t*t*(1-t)*c + t**3*d


def grid(rows, cols, wrap=False):
    return np.linspace(0, 1, rows)[:, None], np.linspace(0, 1, cols, endpoint=not wrap)[None, :]


def normal(p, wrap, reverse=False):
    du = np.roll(p, -1, 1) - np.roll(p, 1, 1) if wrap else np.gradient(p, axis=1)
    n = unit(np.cross(np.gradient(p, axis=0), du))
    return -n if reverse else n


def cells(rows, cols, wrap):
    i = np.arange(rows*cols).reshape(rows, cols)
    j = np.column_stack((i, i[:, 0])) if wrap else i
    faces = np.stack([j[:-1, :-1], j[1:, :-1], j[1:, 1:], j[:-1, 1:]], -1)
    return faces.reshape(-1, 4)


def collection(name):
    c = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(c)
    return c


def counterpart(group, label):
    """The rest plane is X=0. Make real right-side data with positive scale."""
    copy = collection(label)
    for src in group.objects:
        obj = src.copy()
        obj.name = src.name.removesuffix('.L') + '.R'
        obj.data = src.data.copy()
        obj.data.name = obj.name
        obj.data.transform(Matrix.Diagonal((-1, 1, 1, 1)))
        obj.data.flip_normals()
        if obj.get('seat'):
            obj['seat'] = obj['seat'].removesuffix('.L') + '.R'
        copy.objects.link(obj)
    return copy


class Surface:
    def __init__(self, obj, p, n, wrap):
        self.obj, self.p, self.n, self.wrap = obj, p, n, wrap

    def at(self, u, v):
        rows, cols = self.p.shape[:2]
        u, v = np.broadcast_arrays(u, v)
        x = (u % 1)*cols if self.wrap else np.clip(u, 0, 1)*(cols-1)
        y = np.clip(v, 0, 1)*(rows-1)
        i = np.minimum(x.astype(int), cols-1 if self.wrap else cols-2)
        j = np.minimum(y.astype(int), rows-2)
        k = (i+1) % cols
        a, b = (x-i)[..., None], (y-j)[..., None]

        def read(m):
            return mix(mix(m[j, i], m[j, k], a), mix(m[j+1, i], m[j+1, k], a), b)

        return read(self.p), unit(read(self.n))


class Armor:
    def __init__(self, stage, materials):
        self.fine = stage == 2
        self.materials = materials
        self.side = ''

    def begin(self, label, side=''):
        self.side = '.' + side if side else ''
        self.group = collection(label + self.side)

    def mirror(self):
        assert self.side == '.L'
        counterpart(self.group, self.group.name.removesuffix('.L') + '.R')

    def mesh(self, name, p, faces, slots, role='plate', flat_from=None, seat=None):
        name += self.side
        v = np.ascontiguousarray(world(p.reshape(-1, 3)), dtype=np.float32)
        assert np.isfinite(v).all() and name not in bpy.data.objects, name
        f = np.asarray(faces, dtype=np.int32)
        q = v[f].astype(float)
        a = np.cross(q[:, 1]-q[:, 0], q[:, 2]-q[:, 0])
        b = np.cross(q[:, 2]-q[:, 0], q[:, 3]-q[:, 0])
        volume = ((a+b)*(q[:, 0]-v[0])).sum()/6
        assert abs(volume) > 1e-14, name
        if volume < 0:
            f = f[:, ::-1]
        m = bpy.data.meshes.new(name)
        m.vertices.add(len(v))
        m.vertices.foreach_set('co', v.ravel())
        m.loops.add(f.size)
        m.loops.foreach_set('vertex_index', f.ravel())
        m.polygons.add(len(f))
        m.polygons.foreach_set('loop_start', np.arange(0, f.size, 4, dtype=np.int32))
        for mat in self.materials:
            m.materials.append(mat)
        m.polygons.foreach_set('material_index', np.broadcast_to(slots, (len(f),)).astype(np.int32))
        smooth = np.ones(len(f), bool)
        if flat_from is not None:
            smooth[flat_from:] = False
        m.polygons.foreach_set('use_smooth', smooth)
        m.update(calc_edges=True)
        if m.validate():
            raise ValueError(name)
        obj = bpy.data.objects.new(name, m)
        self.group.objects.link(obj)
        obj['role'] = role
        if seat:
            obj['seat'] = seat.obj.name
        return obj

    def plate(self, name, p, wall=2.4, *, wrap=True, reverse=False, inner=None,
              face=0, edge=1, back=4, role='plate', seat=None, join=0):
        rows, cols = p.shape[:2]
        n = normal(p, wrap, reverse)
        if join:
            assert not wrap and np.allclose(p[:join, 0], p[:join, -1])
            n[:join, 0] = n[:join, -1] = unit(n[:join, 0]+n[:join, -1])
        if inner is None:
            inner = p - n*np.asarray(wall)[..., None]
        count = rows*cols
        outer = cells(rows, cols, wrap)
        i = np.arange(count).reshape(rows, cols)
        if wrap:
            boundary = np.array([i[0], i[-1, ::-1]])
        else:
            boundary = np.r_[i[0, :-1], i[:-1, -1], i[-1, :0:-1], i[:0:-1, 0]]
        s = boundary.ravel()
        e = np.roll(boundary, -1, axis=-1).ravel()
        side = np.stack([s, e, e+count, s+count], axis=1)
        faces = np.vstack((outer, outer[:, ::-1]+count, side))
        slots = np.r_[np.broadcast_to(face, (rows-1, cols-int(not wrap))).ravel(),
                      np.full(len(outer), back), np.broadcast_to(edge, s.shape)]
        vertices = np.vstack([p, inner]).reshape(-1, 3)
        if join:
            # Above the brow the two face edges become one unbroken crown.
            mapping = np.arange(2*count).reshape(2, rows, cols)
            mapping[:, :join, -1] = mapping[:, :join, 0]
            keep, remap = np.unique(mapping.ravel(), return_inverse=True)
            vertices, faces = vertices[keep], remap[faces]
            valid = np.r_[np.ones(2*len(outer), bool), ((s % cols) != (e % cols)) |
                          (np.maximum(s//cols, e//cols) >= join)]
            faces, slots = faces[valid], slots[valid]
        obj = self.mesh(name, vertices, faces, slots, role, 2*len(outer), seat)
        obj['wall_mm'] = float(np.max(wall))
        return Surface(obj, p, n, wrap)

    def solid(self, name, p, mat, role='lining', seat=None, *, across=False):
        """Use side-to-side caps where a heel arch needs to follow a curved sole."""
        rows, cols = p.shape[:2]
        assert cols % 2 == 0
        sides = cells(rows, cols, True)
        caps = []
        for k, row in enumerate((0, rows-1)):
            j = np.arange(0, cols, 2)
            cap = np.stack([j, j+1, (j+2) % cols, np.zeros_like(j)], axis=1) + row*cols
            cap[:, -1] = rows*cols+k
            caps.append(cap if k == 0 else cap[:, ::-1])
        coords = np.vstack([p.reshape(-1, 3), p[[0, -1]].mean(axis=1)])
        if across:
            coords = p.reshape(-1, 3)
            i = np.arange(cols//2-1)
            cap = np.stack((i, i+1, cols-i-2, cols-i-1), axis=1)
            caps = [cap, cap[:, ::-1]+(rows-1)*cols]
        slots = np.r_[np.broadcast_to(mat, (rows-1, cols)).ravel(),
                      np.full(len(caps[0])*2, np.ravel(mat)[0])]
        return self.mesh(name, coords, np.vstack([sides, *caps]), slots, role, len(sides), seat)

    def line(self, skin, name, u, v, width=1.8, height=None, *, loop=False, rim=False, fade=0,
             metal=1, lift=0):
        """Sweep a low, crowned ribbon along the plate. Its feet stay below the surface."""
        p, n = skin.at(u, v)
        tangent = np.roll(p, -1, 0)-np.roll(p, 1, 0) if loop else np.gradient(p, axis=0)
        across = unit(np.cross(n, tangent))
        top = unit(np.cross(tangent, across))
        if height is None:
            height = np.asarray(width)*(.45 if rim else .39)
        w = np.broadcast_to(width, (len(p),)).astype(float)
        h = np.broadcast_to(height, (len(p),)).astype(float)
        if fade:
            t = np.linspace(0, 1, len(p))
            factor = .055 + .945*ease(np.minimum(t, 1-t)/fade)
            w *= factor
            h *= factor
        if self.fine:
            profile = [(-.50, -.29), (-.49, .09), (-.40, .6), (-.31, .81), (-.17, .95),
                       (0, 1), (.17, .95), (.31, .81), (.40, .6), (.49, .09)]
            bands = [3, 1, 2, 1, 1, 1, 1, 2, 1, 3] if metal == 1 else [metal]*10
        else:
            profile = [(-.5, -.25), (-.46, .32), (-.29, .85), (0, 1), (.29, .85), (.46, .32)]
            bands = [metal]*6
        # Close the underside with a pair of recessed feet.
        profile += [(.5, profile[0][1]), (0, -.39)]
        bands += [metal, metal]
        p = p + np.asarray(lift)[..., None]*n
        path = np.stack([p + across*(x*w)[:, None] + top*(y*h)[:, None] for x, y in profile], axis=1)
        if not loop:
            return self.solid(name, path, bands, 'inlay', skin)
        faces = cells(len(path)+1, len(profile), True) % (len(path)*len(profile))
        return self.mesh(name, path, faces, np.tile(bands, len(path)), 'inlay', seat=skin)

    def edge(self, skin, name, row=1, width=3.2, **kw):
        cols = skin.p.shape[1]
        u = np.linspace(0, 1, cols, endpoint=not skin.wrap)
        return self.line(skin, name, u, row, width, loop=skin.wrap, rim=True, **kw)

    def stud(self, skin, name, u, v, radius, relief):
        center, n = skin.at(u, v)
        along = unit(np.cross(n, [0, 0, 1] if abs(n[2]) < .9 else [1, 0, 0]))
        up = np.cross(n, along)
        a = np.arange(56)[None, :, None]*(2*np.pi/56)
        ring = np.cos(a)*along+np.sin(a)*up
        profile = np.array([(1, -.42), (1, .10), (.96, .37), (.9, .44), (.82, .26),
                            (.78, .21), (.752, .38), (.65, .65), (.44, .88), (.2, .98), (.06, 1)])
        p = center+ring*radius*profile[:, None, :1]+n*relief*profile[:, None, 1:]
        mat = np.array([3, 1, 2, 1, 3, 3, 1, 2, 1, 1])[:, None]
        return self.solid(name, p, mat, 'mount', skin)
