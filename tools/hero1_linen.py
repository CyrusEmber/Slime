"""Bake periodic plain-weave data for the Hero1 cloth shader (144 mm repeat)."""
from pathlib import Path

import numpy as np
from PIL import Image


def weave(size=1024, threads=128):
    rng = np.random.default_rng(2485)
    y, x = np.indices((size, size), dtype=np.float32) * (threads / size)

    def noise(rows, cols):
        # Periodic bilinear value noise, including across the tile boundary.
        values = rng.standard_normal((rows, cols), dtype=np.float32)
        u, v = x * (cols / threads), y * (rows / threads)
        i, j = u.astype(int), v.astype(int)
        tx, ty = u - i, v - j
        right, down = (i + 1) % cols, (j + 1) % rows
        return ((values[j, i] * (1 - tx) + values[j, right] * tx) * (1 - ty)
                + (values[down, i] * (1 - tx) + values[down, right] * tx) * ty)

    def yarn(axis, vertical):
        def along(a, b):
            return noise(a, b) if vertical else noise(b, a)
        coord = axis + 0.085 * along(12, 64) + 0.035 * along(46, 90)
        width = np.clip(0.48 + 0.055 * along(24, 128), 0.33, 0.59)
        radius = (coord - np.rint(coord)) / width
        profile = np.sqrt(np.maximum(0, 1 - radius * radius))
        fibre = 0.11 * along(110, 512) + 0.10 * along(18, 128) + 0.08 * along(4, 128)
        return profile, np.cos(np.pi * coord), fibre

    warp, u, a = yarn(x, True)
    weft, v, b = yarn(y, False)
    # Alternating over/under crossings with irregular flax bundles.
    over = warp * (0.67 + 0.33 * u * v)
    under = weft * (0.67 - 0.33 * u * v)
    fibre = np.where(over > under, a, b)
    height = np.maximum(over, under) + 0.33 * fibre + 0.034 * noise(size, size)
    dye = 0.52 + (height - height.mean()) * 0.57 + fibre * 0.58 + 0.045 * noise(12, 12)
    slopes = [0.5 + 0.48 * (np.roll(height, 1, k) - np.roll(height, -1, k)) for k in (1, 0)]
    return np.rint(np.clip(np.stack([*slopes, dye], axis=-1), 0, 1) * 255).astype('uint8')


if __name__ == '__main__':
    target = Path(__file__).resolve().parents[1] / 'assets/textures/hero1/linen_data.png'
    Image.fromarray(weave()).save(target)
