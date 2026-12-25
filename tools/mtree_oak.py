"""Offline oak study. Run with the MaximeHerpin MTree 4.0.2 Python module and NumPy.

    python mtree_oak.py /path/to/oak.json [--raised]

Use a scratch output path. No Blender settings or scene files are changed.
"""
import json
from pathlib import Path
import sys

import m_tree as m
import numpy as np


def config(fn, **values):
    for key, value in values.items():
        if isinstance(getattr(fn, key), m.PropertyWrapper):
            wrapper = m.PropertyWrapper()
            wrapper.set_constant_property(m.ConstantProperty(float(value)))
            value = wrapper
        setattr(fn, key, value)
    return fn


def generate(seed, raised):
    tree = m.Tree()
    trunk = config(
        m.TrunkFunction(), seed=seed, length=5.45, start_radius=.36, end_radius=.036,
        shape=.92, up_attraction=.62, resolution=4., randomness=.68,
    )
    tree.set_trunk_function(trunk)
    # Longer, more horizontal scaffolds below the shorter crown branches.
    tiers = [(.32, .7, 2.72, 65, 3.85, .66, .14), (.71, .98, 1.71, 57, 4.8, .62, .13)]
    if raised:
        tiers = [(.39, .72, 2.72, 54, 4.35, .68, .13), (.73, .965, 1.50, 67, 5.1, .58, .11)]
    for n, (lo, hi, length, angle, density, radius, split) in enumerate(tiers):
        primary = config(
            m.BranchFunction(), seed=seed + 3 * n + 1, start=lo, end=hi,
            length=length, start_angle=angle, branches_density=density, start_radius=radius,
            randomness=.55, break_chance=.02, resolution=3., flatness=.28, up_attraction=.24,
            gravity_strength=3., stiffness=.2, split_proba=split, phillotaxis=137.5,
            split_radius=.73, split_angle=39.,
        )
        secondary = config(
            m.BranchFunction(), seed=seed + 3 * n + 2, start=.26, end=.99, length=1.02,
            start_angle=57, branches_density=2.15, start_radius=.49, randomness=.64,
            break_chance=.03, resolution=4., flatness=.15, up_attraction=.37,
            gravity_strength=2., stiffness=.14, split_proba=.07, phillotaxis=139.,
            split_radius=.61, split_angle=46.,
        )
        primary.add_child(secondary)
        trunk.add_child(primary)
    tree.execute_functions()
    mesher = config(m.ManifoldMesher(), radial_n_points=20, smooth_iterations=3)
    mesh = mesher.mesh_tree(tree)
    verts = mesh.get_vertices().copy().reshape(-1, 3)
    faces = mesh.get_polygons()[::-1].copy().reshape(-1, 4)
    radii = mesh.get_float_attribute("radius").copy()
    dirs = mesh.get_vector3_attribute("direction").copy().reshape(-1, 3)
    uv = mesh.get_uvs().copy().reshape(-1, 2)[mesh.get_uv_loops()[::-1]].reshape(-1, 4, 2)
    return verts, faces, radii, dirs, uv


def export(seed, raised):
    verts, quads, radius, direction, uv = generate(seed, raised)
    assert all(np.isfinite(a).all() for a in (verts, radius, direction, uv))
    assert quads.min() >= 0 and quads.max() < len(verts)
    # Convert Z-up to Y-up and match the reference crown height at the same lot scale.
    def godot(v):
        return v[:, [0, 2, 1]] * [1, 1, -1]

    verts = godot(verts)
    verts[:, 1] *= 6.22 / verts[:, 1].max()
    verts[:, 1] -= .09
    verts[:, [0, 2]] *= (1 + .48 * np.exp(-np.maximum(0, verts[:, 1]) * 3.5))[:, None]
    direction = godot(direction)
    # Blender quads are CCW. Emit triangles in Godot's clockwise order.
    corners = [0, 2, 1, 0, 3, 2]
    faces = quads[:, corners].reshape(-1, 3)
    uv = uv[:, corners].reshape(-1, 3, 2)
    a, b, c = verts[faces].transpose(1, 0, 2)
    n = np.cross(c - a, b - a)
    live = np.linalg.norm(n, axis=1) > 1e-10
    center = (a + b + c) / 3
    base = (center[:, 1] < .35) & live
    if (center[base][:, [0, 2]] * n[base][:, [0, 2]]).sum() < 0:
        faces, uv, n = faces[:, ::-1], uv[:, ::-1], -n
    normals = np.zeros_like(verts)
    for corner in faces.T:
        np.add.at(normals, corner, n)
    normals /= np.maximum(np.linalg.norm(normals, axis=1, keepdims=True), 1e-15)
    live &= (np.linalg.norm(normals[faces], axis=2) > .9).all(axis=1)
    # Spread 98 foliage sockets over fine branches, using the existing oak's
    # two shoots per secondary branch. No camera or scene coordinates.
    candidates = np.flatnonzero((radius < .023) & (verts[:, 1] > (3.18 if raised else 2.65)) &
                                 (np.linalg.norm(direction, axis=1) > .2))
    assert len(candidates) >= 98
    points = verts[candidates]
    score = points[:, 1].copy()
    sockets = []
    for _ in range(98):
        i = score.argmax()
        sockets.append(candidates[i])
        score = np.minimum(score, ((points - points[i]) ** 2).sum(axis=1))
    def flat(a):
        return a.ravel().tolist() if a.dtype.kind in 'iu' else a.astype(float).round(7).ravel().tolist()
    return dict(vertices=flat(verts), normals=flat(normals), faces=flat(faces[live]),
                uv=flat(uv[live]), tips=flat(verts[sockets]), axes=flat(direction[sockets]))


if __name__ == "__main__":
    raised = "--raised" in sys.argv[2:]
    data = export(6119, raised)
    assert data == export(6119, raised), "Non-deterministic oak"
    print(len(data["faces"]) // 3, "wood triangles,", len(data["tips"]) // 3, "shoots")
    Path(sys.argv[1]).write_text(json.dumps(data, allow_nan=False, separators=(",", ":")))

