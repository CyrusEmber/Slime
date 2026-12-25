"""Run in background Blender with -- <fresh field oak draft.blend>."""
import math
from pathlib import Path
import random
import sys

import struct
import zlib

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from make_oak import export_parts, sleeve


def fan(fork=False):
    # A wide folded spray, or one narrow four-triangle arm of a fork.
    points, indices, uv = [], [], []
    cols = 2 if fork else 3
    for j in range(3):
        for i in range(cols):
            t, v = j / 2, i / (cols - 1)
            fold = 0 if fork else .094 * abs(2 * v - 1)
            points.append((t, .115 * (j == 1) - fold, v - .5))
            uv.append((t, v, 1))
            if i and j:
                a = cols * (j - 1) + i - 1
                indices.extend((a, a + cols, a + 1, a + 1, a + cols, a + cols + 1))
    return dict(points=points, indices=indices, leaf=uv)


def spray(seed, size, narrow):
    """Rasterize in physical spray space. A fork arm is half as wide."""
    rng = random.Random(seed)
    lighting = random.Random(seed + 1729)
    height = size // 2 if narrow else size
    x, y = np.meshgrid((np.arange(size, dtype=np.float32) + .5) / size,
                       (np.arange(height, dtype=np.float32) + .5 - height / 2) / size + .5)
    rgba = np.zeros((height, size, 4), dtype=np.float32)
    # Linear RG is tangent-space normal XY. B is visibility, A is transmission.
    detail = np.empty_like(rgba)
    detail[:] = (.5, .5, 1, .45)
    leaves = []

    def segment(a, b, width):
        dx, dy = b[0] - a[0], b[1] - a[1]
        t = np.clip(((x - a[0]) * dx + (y - a[1]) * dy) / (dx * dx + dy * dy), 0, 1)
        mask = (x - a[0] - dx*t)**2 + (y - a[1] - dy*t)**2 <= (width * (1 - .26*t))**2
        rgba[mask] = (.45, .34, .18, 1)
        detail[mask] = (.5, .5, .68, .015)

    # The leaves overlap in small groups, with open sky between the shoots.
    spine = [(0, .5), (.21, .48), (.42, .52), (.62, .49), (.81, .52)]
    for i, (a, b) in enumerate(zip(spine, spine[1:])):
        segment(a, b, .010 - i * .0018)
    count = 6 if narrow else 9
    for i in range(count):
        side = (-1 if i % 2 else 1) * (1 if seed % 2 else -1)
        t = (i + 1) * 3.375 / count
        a, b = spine[int(t)], spine[int(t) + 1]
        start = np.array(a) + (np.array(b) - a) * (t % 1)
        extent = rng.uniform(.095, .137) if narrow else rng.uniform(.24, .335)
        end = np.array([min(.81, start[0] + rng.uniform(.115, .23)),
                        .5 + side * extent * (1 - .5 * (i / count) ** 3)])
        middle = (start + end) / 2 + np.array([-.023, .01 * side])
        segment(start, middle, .0058)
        segment(middle, end, .0042)
        heading = math.atan2(*(end - middle)[::-1])
        pairs = 4 if narrow else 7
        for j in range(pairs):
            u = (j + 1) / pairs
            p = start + (middle - start) * 2 * u if u < .5 else middle + (end - middle) * (2*u - 1)
            angle = heading + (-1 if j % 2 else 1) * (1.43 - .95*u) + rng.uniform(-.28, .28)
            leaves.append((p, angle, rng.uniform(.116, .174)))
    for j in range(9):
        leaves.append(((.52 + j*.036, .49 + j*.003), (-1)**j * (1.15 - j*.14), .158))
    rng.shuffle(leaves)
    for (px, py), angle, length in leaves:
        dx, dy = math.cos(angle), math.sin(angle)
        border = height / (2 * size) - abs(py - .5)
        length = min(length, (1 - px - .018) / max(.3, dx), (border - .015) / max(.32, abs(dy)))
        radius = int(length * size * 1.14)
        cx, cy = int(px * size), int((py - .5) * size + height / 2)
        box = np.s_[max(0, cy-radius):cy+radius+1, max(0, cx-radius):cx+radius+1]
        u = ((x[box]-px)*dx + (y[box]-py)*dy) / length
        v = (-(x[box]-px)*dy + (y[box]-py)*dx) / (length * rng.uniform(.76, 1.06))
        v += rng.uniform(-.088, .088) * np.sin(u*math.pi)
        # Round unequal lobes on both sides of a short petiole.
        d = ((u-.51)/.49)**2 + (v/.139)**2
        for j, width in enumerate((.151, .214, .25, .21, .146)):
            for sign in (-1, 1):
                lobe = ((u - .136 - j*.17 - sign*v*.38 - rng.uniform(-.013, .013))/.095)**2
                lobe += ((v - sign*width*.73)/(.52*width))**2
                d = np.minimum(d, lobe)
        mask = (d <= 1) | ((u >= 0) & (u < .2) & (abs(v) < .013))
        vein = (np.abs((u - abs(v)*.51 + .119) % .17 - .085) < .007) & (abs(v) < .27)
        # Each leaf has a different pitch and roll, plus a raised midrib,
        # two curved halves and a curled tip. Godot's tangent Y points up.
        slope = lighting.uniform(-.42, .45) + .58 * (u - .45)
        roll = lighting.uniform(-.62, .62) + .46 * np.tanh(25*v) + .36*v
        nx, ny = dx*slope - dy*roll, -(dy*slope + dx*roll)
        scale = .5 / np.sqrt(1 + nx*nx + ny*ny)
        surface = detail[box]
        # Only a leaf underneath the current one receives its contact shade.
        shade_mask = (rgba[box][..., 3] > 0) & ~mask
        shadow = np.clip((1.85 - d) * 1.1, 0, 1)
        surface[shade_mask, 2] *= 1 - .39 * shadow[shade_mask]
        surface[mask, 0] = (.5 + nx * scale)[mask]
        surface[mask, 1] = (.5 + ny * scale)[mask]
        surface[mask, 2] = (.82 + .18 * u)[mask]
        thin = .59 + .24 * u + .12 * (d > .73) - .27 * vein - .36 * (abs(v) < .014)
        surface[mask, 3] = np.clip(thin[mask], .08, .98)
        shade = .80 + .22*u + .07*(v > 0) + .11*(d > .77) + .21*vein + .4*(abs(v) < .009)
        color = np.array([.69, .765, .31]) * rng.uniform(.79, 1.13)
        color[0] *= rng.uniform(.80, 1.04)
        rgba[box][mask, :3] = np.clip(shade[mask, None] * color, 0, 1)
        rgba[box][mask, 3] = 1
    return rgba, detail


def save_rgba(name, image):
    # Store raw channels, including the non-opacity alpha in the data texture.
    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))

    height, width, _ = image.shape
    header = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    rows = np.rint(255 * image.clip(0, 1)).astype(np.uint8)
    pixels = b"".join(b"\x00" + row.tobytes() for row in rows)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(pixels)) + chunk(b"IEND", b"")
    (Path(__file__).parents[1] / "textures" / name).write_bytes(png)


def atlas():
    # Wide sprays use the top two thirds, narrow arms the bottom third.
    tiles = [spray(350 + i, 768, i >= 2) for i in range(4)]
    for k, name in enumerate(("oak_sprays.png", "oak_leaf_detail.png")):
        rows = [np.concatenate([tiles[i][k], tiles[i + 1][k]], axis=1) for i in (0, 2)]
        save_rgba(name, np.concatenate(rows, axis=0))


if __name__ == "__main__":
    export_parts({
        "bark": sleeve(18, 18, 7, .092),
        "root": sleeve(4, 6, 3, .067),
        "limb": sleeve(8, 8, 3, .072),
        "branch": sleeve(4, 5, 2, .04),
        "twig": sleeve(2, 3, 1, 0),
        "blade": fan(),
        "fork": fan(True),
    }, "field_oak_sprays.json")
    atlas()
