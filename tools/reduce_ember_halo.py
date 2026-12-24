"""Reduce the two closed, untextured OBJ arcs from tools/ember_halo.py."""
import argparse
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

from hero1_meshopt import simplify


def silhouette(xyz, triangles, diameter):
    size = int(diameter * 1.5)
    image = Image.new("1", (size, size))
    draw = ImageDraw.Draw(image)
    xy = xyz[:, :2] * (diameter * 0.5) + size / 2
    for triangle in xy[triangles]:
        draw.polygon(triangle.flatten().tolist(), fill=1)
    return np.asarray(image)


def reduce(source, target):
    if source.resolve() == target.resolve():
        raise ValueError("Keep the Blender export separate")
    lines = source.read_text().splitlines()
    xyz = np.array([line.split()[1:] for line in lines if line.startswith("v ")], dtype=np.float32)
    faces = np.array([[int(v.split('/')[0])-1 for v in line.split()[1:]]
                      for line in lines if line.startswith("f ")], dtype=np.uint32)
    a, b, c = xyz[faces].transpose(1, 0, 2)
    normals = np.zeros_like(xyz)
    np.add.at(normals, faces.flatten(), np.repeat(np.cross(b-a, c-a), 3, axis=0))
    normals /= np.linalg.norm(normals, axis=1, keepdims=True)
    # Pin the ends of both arcs, including their torn profiles.
    angle = np.degrees(np.arctan2(xyz[:, 1], xyz[:, 0]))
    tips = np.array([-91, 20, 38, 181])
    locked = np.min(abs((angle[:, None]-tips+180) % 360-180), axis=1) < 3
    radius = np.linalg.norm(xyz[:, :2], axis=1)
    for sector in range(-180, 180, 3):
        group = np.flatnonzero((angle >= sector) & (angle < sector+3))
        if group.size:
            locked[group[radius[group].argmin()]] = True
            locked[group[radius[group].argmax()]] = True
    for ratio in (0.10, 0.15, 0.18, 0.20, 0.22, 0.25, 0.27, 0.30):
        indices, error = simplify(faces, xyz, normals, ratio, 0.15, locked=locked)
        reduced = indices.reshape(-1, 3)
        edges = np.sort(np.stack([reduced, np.roll(reduced, 1, axis=1)], axis=2).reshape(-1, 2))
        if not np.all(np.unique(edges, axis=0, return_counts=True)[1] == 2):
            continue
        scores = []
        for diameter in (192, 576):
            full = silhouette(xyz, faces, diameter)
            low = silhouette(xyz, reduced, diameter)
            scores.append((low & full).sum() / (low | full).sum())
        print(len(faces), "->", len(reduced), "IoU", scores, "meshopt error", error)
        if min(scores) >= 0.96:
            break
    else:
        raise ValueError("No acceptable closed reduction")
    used, ids = np.unique(indices, return_inverse=True)
    with target.open("w", newline="\n") as out:
        out.write("o EmberHalo\n")
        np.savetxt(out, xyz[used], fmt="v %.6f %.6f %.6f")
        out.write("s off\n")
        np.savetxt(out, ids.reshape(-1, 3)+1, fmt="f %d %d %d")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("target", type=Path)
    args = parser.parse_args()
    reduce(args.source, args.target)
