"""Bake a 2 m periodic litter tile into two RGBA8 layers.

Within tools/with-temp.ps1, pass the same scratch folder to Blender
(-b --factory-startup --python-exit-code 1 -P tools/bake_meadow_litter.py -- $scratch)
and tools/capture.py (--script tools/pack_meadow_litter.gd -- $scratch).
The Texture2DArray serializer needs a real rendering device.
"""
import math
from pathlib import Path
import random
import sys

import bpy
from mathutils.bvhtree import BVHTree
import numpy as np

N = 1024
rng = random.Random(2485)
uniform = rng.uniform
vertices, faces, pigments = [], [], []


def stamp(points, triangles, color):
    # Duplicate boundary-crossing leaves before ray casting, including corners.
    for dx in (-2, 0, 2):
        for dy in (-2, 0, 2):
            x, y, _ = points[0]
            if not (-0.23 < x + dx < 2.23 and -0.23 < y + dy < 2.23):
                continue
            start = len(vertices)
            vertices.extend((u + dx, v + dy, w) for u, v, w in points)
            faces.extend(tuple(start + i for i in face) for face in triangles)
            pigments.extend([color] * len(triangles))


def leaf(x, y, angle):
    length = uniform(0.052, 0.165)
    width = length * uniform(0.052, 0.115)
    curve = uniform(-0.26, 0.26)
    lift = uniform(0.002, 0.009)
    c, s = math.cos(angle), math.sin(angle)
    points, triangles = [], []
    for row, radius in enumerate((0.32, 0.98, 0.85, 0.51, 0.01)):
        t = row / 4
        for side in (-1, 0, 1):
            u = length * t
            v = width * radius * side + curve * u * t
            z = 0.0008 + lift * math.sin(math.pi * t) + radius * (1 - abs(side)) * 0.003
            points.append((x + c*u - s*v, y + s*u + c*v, z))
        if row:
            for k in (3*row-3, 3*row-2):
                triangles.extend([(k, k+3, k+1), (k+1, k+3, k+4)])
    stamp(points, triangles, uniform(0.68, 1.21))


for _ in range(390):
    x, y = uniform(0, 2), uniform(0, 2)
    angle = uniform(0, math.tau)
    for _ in range(rng.randint(2, 5)):
        leaf(x, y, angle + uniform(-1.2, 1.2))

mesh = bpy.data.meshes.new("Meadow litter")
mesh.from_pydata(vertices, [], faces)
mesh.update()
obj = bpy.data.objects.new(mesh.name, mesh)
bpy.context.collection.objects.link(obj)
tree = BVHTree.FromObject(obj, bpy.context.evaluated_depsgraph_get())
height = np.zeros((N, N))
tone = np.zeros_like(height)
for j in range(N):
    for i in range(N):
        hit, _, face, _ = tree.ray_cast(((i+.5)*2/N, (j+.5)*2/N, .1), (0, 0, -1))
        if hit is not None:
            height[j, i] = hit.z
            tone[j, i] = pigments[face]


def blur(a, step=1):
    for axis in (0, 1):
        a = (np.roll(a, step, axis) + 2*a + np.roll(a, -step, axis)) * .25
    return a


# Periodic soil microrelief. Bake occlusion from the surrounding height horizons.
soil = np.random.default_rng(73).normal(size=height.shape)
height += blur(blur(soil)) * .0011
mask = blur((tone > 0).astype(float))
h = blur(height)
occlusion = np.zeros_like(h)
for x, y in [(1,0), (0,1), (1,1), (1,-1), (-1,0), (0,-1), (-1,-1), (-1,1)]:
    horizon = np.zeros_like(h)
    for step in (2, 5, 10, 19):
        delta = np.roll(h, (x*step, y*step), (0, 1)) - h
        horizon = np.maximum(horizon, delta * N / (2*step*math.hypot(x, y)))
    occlusion += np.arctan(horizon) / 8
ao = np.clip(1 - blur(occlusion)*.92, .38, 1)
# Signed tangent slopes along world X and Z. The shader reconstructs the normal.
nx, nz = [(np.roll(h, 1, axis)-np.roll(h, -1, axis))*N/4 for axis in (1, 0)]
inv = .5 / np.sqrt(1 + nx*nx + nz*nz)
color = np.stack([blur(tone)*v + (1-mask)*b for v,b in
                  zip((.37,.53,.24), (.34,.315,.20))], axis=-1)
layers = [np.dstack((color, ao)), np.dstack((.5+nx*inv, .5+nz*inv, .94-.18*mask, mask))]
out = Path(sys.argv[-1])
assert .15 < mask.mean() < .65 and np.isfinite(layers).all()
print("litter triangles", len(faces), "coverage", mask.mean())
for i, layer in enumerate(layers):
    np.rint(layer.clip(0, 1)*255).astype('uint8').tofile(out / f"layer{i}.bin")
