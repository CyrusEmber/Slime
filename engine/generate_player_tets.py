"""Bake the player volume offline. Requires NumPy and SciPy; no runtime mesher."""
from pathlib import Path
import json

import numpy as np
from scipy.optimize import minimize
from scipy.spatial import Delaunay

ROOT = Path(__file__).resolve().parents[1]
obj = (ROOT / "assets/models/slime_soft.obj").read_text().splitlines()
skin = np.array([line.split()[1:] for line in obj if line.startswith("v ")], dtype=float)
faces = {tuple(sorted(int(v.split("/")[0]) - 1 for v in line.split()[1:]))
         for line in obj if line.startswith("f ")}
# Body-centered cubic lattice. Leave room for the exterior layer.
grid = np.indices((15, 15, 15)).reshape(3, -1).T - 7
grid = grid[(grid % 2 == grid[:, :1] % 2).all(axis=1)] * 0.065
radii = np.linalg.norm(grid, axis=1)
inside = grid[(radii < 0.416) & (radii > 0)]
points = np.vstack((skin, inside, np.zeros(3)))
mesh = Delaunay(points)
assert {tuple(sorted(f)) for f in mesh.convex_hull} == faces
cells = mesh.simplices.copy()
# Improve poor boundary elements while fixing the surface and origin.
a, b, c, d = points[cells].transpose(1, 0, 2)
sign = np.sign(np.sum((b-a)*np.cross(c-a, d-a), axis=1))
assert np.all(sign)
cells[sign < 0] = cells[sign < 0][:, [0, 1, 3, 2]]


def quality(x):
    points[len(skin):-1] = x.reshape(-1, 3)
    t = points[cells]
    a, b, c, d = t.transpose(1, 0, 2)
    cross = np.stack([np.cross(c-a, d-a), np.cross(d-a, b-a), np.cross(b-a, c-a)], axis=1)
    vol = ((b-a)*cross[:, 0]).sum(axis=1)
    floor = 0.00004
    safe = np.maximum(vol, floor)
    delta = t - t.mean(axis=1, keepdims=True)
    size = (delta**2).sum(axis=(1, 2))
    energy = size**3 / safe**2
    penalty = 1 + 2*(safe-vol)/safe
    dv = np.concatenate((-cross.sum(axis=1, keepdims=True), cross), axis=1)
    grad = energy[:, None, None] * (6*delta*(penalty/size)[:, None, None]
                                  - 2*dv/safe[:, None, None])
    g = np.zeros_like(points)
    np.add.at(g, cells, grad)
    return (energy*penalty).sum(), g[len(skin):-1].ravel()


fit = minimize(quality, inside.ravel(), jac=True, method="L-BFGS-B",
               bounds=list(zip(inside.ravel()-0.018, inside.ravel()+0.018)))
assert fit.success
quality(fit.x)
points = points.round(7)
a, b, c, d = points[cells].transpose(1, 0, 2)
volumes = ((b-a)*np.cross(c-a, d-a)).sum(axis=1)
print(len(points), len(cells), volumes.min(), volumes.sum()/6, fit.nit)
assert volumes.min() > 1e-6
out = ROOT / "data/player_tets.json"
out.write_text(json.dumps(dict(points=points.ravel().tolist(), cells=cells.ravel().tolist()),
                          separators=(",", ":")) + "\n")
