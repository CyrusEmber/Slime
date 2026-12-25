"""Bake the two small canopy templates. See oak_lobes_NOTICES.txt for MIT credits."""
import math
from pathlib import Path
import random
import sys

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from make_field_oak import save_rgba
from make_oak import export_parts


def lobe():
    # Two staggered rings and two poles. Duplicate only the UV seam and pole
    # charts. Noise is sampled by direction at runtime to keep them welded.
    points, tex, indices = [], [], []

    def vertex(i, row):
        u = (i + .5 * (row in (0, 2))) / 5
        h = (1., 1/math.sqrt(5), -1/math.sqrt(5), -1.)[row]
        r = math.sqrt(1 - h*h)
        angle = 2 * math.pi * (u % 1)
        points.append((r * math.cos(angle), h, r * math.sin(angle)))
        tex.append((u / 1.1, (row + .04) / 3.08, 1 / (.83 + .41*u/1.1)))
        return len(points) - 1

    top = [vertex(i, 1) for i in range(6)]
    bottom = [vertex(i, 2) for i in range(6)]
    for i in range(5):
        a, b, c, d = top[i], top[i+1], bottom[i], bottom[i+1]
        for tri in [(a,b,vertex(i,0)), (a,c,b), (c,d,b), (c,vertex(i+1,3),d)]:
            x, y, z = (np.array(points[j]) for j in tri)
            indices.extend(tri if np.dot(x, np.cross(z-x, y-x)) > 0 else tri[::-1])
    return dict(points=points, indices=indices, leaf=tex)


def oak_radius(theta):
    # MTree's m=7 oak superformula, n1=2, n2=n3=4, cosine lobed margin.
    # Phase locks the terminal lobe to +X. Reduce the margin near the stalk.
    phase = (7 * theta + math.pi) * .25
    r = (np.cos(phase)**4 + np.sin(phase)**4)**-.5
    weight = np.clip((1 + np.cos(theta)) * 2.4, 0, 1)
    lobed = r * (1 + .15 * (1 + np.cos(7 * theta))) / (math.sqrt(2) * 1.3)
    return 1 - .71 * weight * (1 - lobed)


def blade():
    # Retain the seven peaks and valleys in the low-budget boundary ring.
    # The cupped perimeter and raised central vein remain real geometry.
    points, tex, indices = [], [], []
    for i in range(15):
        t = i * math.pi / 7
        r = float(oak_radius(t)) if i < 14 else 0.
        u = .5 + .5 * r * math.cos(t)
        v = r * math.sin(t) * (.75 + .25 * u)
        height = .11*u*u - .095*v*v + .036*(i == 14) + .012*abs(v)**4
        points.append((u, height, .35*v))
        tex.append((u, .5+.5*v, 1))
        if i < 14:
            indices.extend((14, i, (i+1) % 14))
    return dict(points=points, indices=indices, leaf=tex)


def bake():
    # The upper 3/4 wrap a lobe. The bottom chart belongs to the 3D leaves.
    w, h = 1536, 1024
    rgb = np.zeros((h, w, 4), dtype=np.float32)
    data = np.empty_like(rgb)
    data[:] = (.5, .5, 1, .32)
    rng = random.Random(6119)
    period = round(w / 1.1)

    def paint(box, x, y, angle, value, solid=False):
        cosine, sine = math.cos(angle), math.sin(angle)
        u = x*cosine + y*sine
        v = (-x*sine + y*cosine) / (.7 * (.875 + .125*np.clip(u, -1, 1)))
        distance = np.sqrt(u*u + v*v) / oak_radius(np.arctan2(v, u))
        mask = np.ones_like(u, dtype=bool) if solid else distance < 1
        veins = np.abs((u-.53*np.abs(v)+.14) % .31 - .155) < .014
        ridge = np.abs(v) < .031
        layer, surface = rgb[box], data[box]
        under = (layer[..., 3] > 0) & ~mask
        surface[under, 2] *= 1 - .48*np.clip((1.34-distance[under])*3, 0, 1)
        light = .91 + .14*u + .095*(v>0) + .19*veins + .36*ridge + .12*(distance>.83)
        layer[mask, :3] = light[mask,None] * value
        layer[mask, 3] = 1
        slope = (.0 if solid else rng.uniform(-.5,.5)) + .17*u
        roll = (.0 if solid else rng.uniform(-.6,.6)) + .34*np.tanh(8*v) + .28*v
        f = .5 / np.sqrt(1 + slope*slope + roll*roll)
        surface[mask,0] = (.5 + (slope*cosine-roll*sine)*f)[mask]
        surface[mask,1] = (.5 - (slope*sine+roll*cosine)*f)[mask]
        surface[mask,2] = (.9 + .1*u)[mask]
        surface[mask,3] = (.71 + .18*distance - .22*veins - .32*ridge)[mask]

    # Overlapping rosettes with irregular gaps preserve the interior sky holes.
    for _ in range(144):
        cx, cy = rng.randrange(period), rng.randrange(768)
        hue = np.array([rng.uniform(.51,.66), .755, .288]) * rng.uniform(.83,1.14)
        turn = rng.random()*math.tau
        for j in range(7):
            a = turn + j * 2.4 + rng.uniform(-.38,.38)
            size = rng.uniform(24,43)
            px = cx + math.cos(a)*size*.85
            py = cy + math.sin(a)*size*.85
            start, end = max(0,int(py-size-1)), min(768,int(py+size+2))
            if end <= start:
                continue
            shade = hue * rng.uniform(.77,1.15)
            state = rng.getstate()
            for dx in (0,period,-period):
                left, right = max(0,int(px+dx-size-1)), min(w,int(px+dx+size+2))
                if left >= right:
                    continue
                rng.setstate(state)
                y,x = np.mgrid[start:end,left:right]
                paint(np.s_[start:end,left:right], (x-px-dx)/size, (y-py)/size, a, shade)
    y,x = np.mgrid[:240,:384]
    paint(np.s_[776:1016,8:392], x/191.5-1, (y/119.5-1)*.7, 0,
          np.array([.61,.76,.29]), True)
    save_rgba("oak_lobes.png", rgb)
    save_rgba("oak_lobes_detail.png", data)


if __name__ == "__main__":
    export_parts({"lobe": lobe(), "oak_leaf": blade()}, "oak_lobes.json")
    bake()
