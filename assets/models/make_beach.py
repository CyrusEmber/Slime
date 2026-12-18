"""Blender 5.x: build editable, unit-scale parts without touching the active scene."""
import json
import runpy
from math import cos, sin, tau, pi
from pathlib import Path
from random import Random

import bmesh
import bpy
import numpy as np
from mathutils import Vector

HERE = Path(__file__).resolve().parent


class Strips:
    def __init__(self):
        self.bm = bmesh.new()

    def strip(self, rows, loop=False, layer=None, light=1.0):
        last = None
        for j, row in enumerate(rows):
            verts = [self.bm.verts.new(p) for p in row]
            if layer is not None:
                for k, v in enumerate(verts):
                    v[layer] = (j/(len(rows)-1), k/(len(row)-1), light)
            if last:
                for i in range(0 if loop else 1, len(row)):
                    self.bm.faces.new([last[i-1], last[i], verts[i], verts[i-1]])
            last = verts


def loose_fibres(rows, rng, splits):
    # Start in the folded lip, then split and fray away from the next leaf base.
    for k in rng.sample([1, 2, 3], rng.randint(1, 3)):
        p = Vector(rows[1][k])
        outward = Vector((p.x, p.y, 0)).normalized()
        across = Vector((-outward.y, outward.x, 0))
        length = rng.uniform(.011, .037)
        width = rng.uniform(.015, .042)
        lift = rng.uniform(.045, .156)
        drift = rng.uniform(-.11, .11)
        # A short, broad splinter and a fine thread can peel from the same ridge.
        fork = splits.random() < .56
        for short in range(2 if fork else 1):
            strand = []
            if short:
                length *= splits.uniform(.27, .62)
                width *= 1.48
                lift *= .53
                drift = -.58*drift + .05
            for t, w in [(0, 1), (.28, .88), (.66, .54), (1, .045)]:
                center = (p + outward * (lift*t*(1.8-.8*t) - .022)
                          + across * (drift*t*t) - Vector((0, 0, length*t)))
                strand.append([center + width*w*(v*across - abs(v)*.59*outward)
                               for v in (1, 0, -1)])
            yield strand


def bake_grain():
    # Repeat around the stem and along the roots, including through the angle seam.
    size = 512
    v, u = np.indices((size, size), dtype=np.float32) / size
    rng = np.random.default_rng(313)

    def noise(x, cols, rows):
        a, b = (x % 1)*cols, v*rows
        i, j = np.floor(a).astype(int), np.floor(b).astype(int)
        a, b = a-i, b-j
        a, b = a*a*(3-2*a), b*b*(3-2*b)
        grid = rng.uniform(-1, 1, (rows, cols))
        def line(r):
            return (1-a)*grid[r, i % cols] + a*grid[r, (i+1) % cols]
        return (1-b)*line(j) + b*line((j+1) % rows)

    x = u + .009*noise(u, 11, 4) + .002*noise(u, 33, 9)
    bundle = noise(x, 47, 4)
    thread = noise(x, 172, 11)
    furrow = np.clip((-noise(x, 81, 6) + .24*thread - .39)*2.5, 0, 1)
    fray = noise(x, 224, 52)
    # Split short sections along the grain without striping the whole shaft.
    seam = np.maximum(0, 1 - 7*abs(noise(x, 52, 5))) * np.clip(2*fray + .6*bundle, 0, 1)
    furrow = np.maximum(furrow, seam)
    height = .31*bundle + .24*thread - .62*furrow + .13*fray
    dx = np.roll(height, 1, 1) - np.roll(height, -1, 1)
    dy = np.roll(height, 1, 0) - np.roll(height, -1, 0)
    gain = .5 / np.sqrt(1 + dx*dx + dy*dy)
    atlas = np.ones((size, size, 4), dtype=np.float32)
    atlas[..., 0] = .5 + dx*gain
    atlas[..., 1] = .5 + dy*gain
    atlas[..., 2] = np.clip(.69 + .16*bundle + .21*thread + .10*fray - .37*furrow, .13, 1)
    image = bpy.data.images.new("Palm grain", width=size, height=size, alpha=False)
    image.colorspace_settings.name = "Non-Color"
    image.pixels.foreach_set(atlas.ravel())
    image.filepath_raw = str(HERE.parent / "textures" / "palm_grain.png")
    image.save()
    bpy.data.images.remove(image)


def bark():
    s = Strips()
    rng = Random(411)
    fibre_rng = Random(904)
    splits = Random(242)
    strands = []

    def shell(a, h, radius):
        taper = 1 - .29*h + .68*max(0, 1-5*h)**2
        r = radius*taper*(1 + .036*cos(6*a+4*h) + .019*sin(13*a-7*h))
        return r*cos(a), r*sin(a), h

    # A continuous inner stem supports staggered, curling leaf bases.
    s.strip([[shell(tau*i/16, j/22, .92) for i in range(16)]
             for j in range(-1, 23)], True)
    for j in range(19):
        count = rng.randrange(6, 9)
        for i in range(count):
            a = tau*i/count + j*2.4
            h0 = j + rng.uniform(-.14,.14) + .24*sin(2*a+j*.43)
            flare = rng.uniform(.09,.36)*(.08+.92*j/18)
            skew = rng.uniform(-.22,.22)
            rows = []
            for t, width, r in [(-.16,.83,.86),(-.05,1.01,1.04+flare),
                                (.14,1.04,1.06+flare*.33),(.88,1.08,.98),(1.28,.86,.87)]:
                row = []
                for v in (-1,-.46,0,.46,1):
                    edge = abs(v)
                    theta = a + (v*width+.21*t)*pi/count
                    cut = -.15*(1-edge) + skew*v + rng.uniform(-.13,.13)
                    h = (h0 + t + cut*(1-.48*t))/19
                    scale = min(1, .16 + 1.84*max(h,0))
                    ridge = r-.096*edge**3 + .035*cos(v*6+a)
                    row.append(shell(theta,h,.917+(ridge-.917)*scale))
                rows.append(row)
            s.strip(rows)
            if j > 2 and fibre_rng.random() < .34 + .041*j:
                strands.append(list(loose_fibres(rows, fibre_rng, splits)))
    # Shuffle clusters, keeping neighbouring strands together at low densities.
    fibre_rng.shuffle(strands)
    fibres = Strips()
    for cluster in strands:
        for ribbon in cluster:
            fibres.strip(ribbon)
    return s.bm, fibres.bm, sum(map(len, strands))


def root():
    s = Strips()
    # Long buttress ridge with two finer roots peeling away near the sand.
    for side in (0, -1, 1):
        rows = []
        for j in range(10):
            u = j/9
            t = u if not side else .37 + .58*u
            width = .16*(1-u)**1.55+.017
            height = .42*(1-t)**2+.067-.16*t**5
            bend = .064*sin(t*7.1) + .021*sin(t*15) + side*.195*u
            if side:
                width *= .45
                height *= .54
            rows.append([(t, bend+width*cos(i*tau/9), height+1.25*width*sin(i*tau/9))
                         for i in range(9)])
        s.strip(rows, True)
    return s.bm


def frond():
    s = Strips()
    rng = Random(32)
    leaflet = s.bm.verts.layers.float_vector.new("Leaf")

    def axis(t):
        return Vector((t, .036*sin(4*t), .295*sin(t*pi*.97)-.145*t*t))

    # The spine thins towards the tip. Each pinna has its own fold, twist and droop.
    s.strip([[axis(i/20) + Vector((0, cos(a*tau/5), sin(a*tau/5)))*(.014-.012*i/20)
              for a in range(5)] for i in range(21)], True)
    for side in (-1, 1):
        for i in range(21):
            t = .085+.043*i+rng.uniform(-.009,.009)
            span = (.12+.88*sin(pi*t)**.74)*rng.uniform(.87,1.12)
            sweep = rng.uniform(.106,.215)
            arc = rng.uniform(.076,.202)
            roll = rng.uniform(-.63,.63)
            breadth = rng.uniform(.74,1.06)
            if i in ((4, 12, 17) if side == 1 else (6, 15)):
                span *= .47
                breadth *= .73
            rows = []
            for u, width in [(0,.018),(.24,.028),(.53,.024),(.79,.015),(.94,.006),(1,.00065)]:
                reach = u*(1.20-.20*u)
                along = t + sweep*reach*min(1,(1.04-t)*2.2)
                mid = axis(along) + Vector((0, side*.187*span*reach,
                           span*(.035*sin(u*pi)-arc*u*u)))
                # Follow the main rachis slope so the leaf folds instead of twisting through it.
                slope = .295*.97*pi*cos(along*pi*.97)-.29*along
                dx = breadth*width
                rows.append([mid+Vector((v*dx, -side*v*dx*.54,
                             dx*(v*(slope+roll*u)-abs(v)*.22))) for v in (-side,0,side)])
            s.strip(rows, layer=leaflet, light=rng.uniform(.75,1.18))
    return s.bm


def blade():
    s = Strips()
    leaflet = s.bm.verts.layers.float_vector.new("Leaf")
    # A folded base opens into a flat blade with a long, recurved point.
    profile = [(0,0,.36), (.018,.28,.63), (.058,.53,.81), (.117,.72,.96),
               (.196,.86,1), (.28,.946,.97), (.37,.991,.92), (.46,1,.84),
               (.55,.984,.72), (.64,.945,.59), (.73,.88,.44), (.83,.777,.31),
               (.92,.644,.16), (1,.48,.012)]
    s.strip([[(x, v*w, h-abs(v)*.022*w) for v in (1,0,-1)] for x,h,w in profile], layer=leaflet)
    return s.bm


def scallop():
    # Radiating ribs close around a low lip. The hinge sits just inside the sand.
    s = Strips()
    rows = []
    for t, h in [(.04, .015), (.32, .22), (.65, .28), (.90, .13), (1, .04), (.96, -.025)]:
        row = []
        for i in range(21):
            a = (i-10)*.111
            rib = i % 2
            r = t*(.79+.21*cos(a))*(1-.052*float(rib)*t)
            row.append((r*sin(a)*.91, r*cos(a)-.39,
                        h*(1-.25*abs(a)) - .057*rib*sin(pi*t)))
        rows.append(row)
    s.strip(rows)
    return s.bm


def daisy():
    s = Strips()
    rng = Random(51)
    # A tubular stem ends in a shallow, domed disc of florets.
    for rings, n in [([(-1,.053),(-.64,.045),(-.33,.038),(-.001,.048)],5),
                     ([(0,.25),(.066,.339),(.17,.262),(.226,.073)],12)]:
        s.strip([[(r*cos(tau*i/n),r*sin(tau*i/n),z) for i in range(n)] for z,r in rings], True)
    s.bm.faces.new(list(s.bm.verts)[-12:])
    for i in range(11):
        a = i*tau/11+rng.uniform(-.045,.045)
        axis = Vector((cos(a),sin(a),0))
        side = Vector((-sin(a),cos(a),0))
        length = rng.uniform(.84,1.05)
        cup = rng.uniform(-.04,.14)
        rows = []
        for t,w,h in [(.21,.06,.05),(.50,.135,.09),(.83,.186,.13),(.96,.148,.12),(1,.07,.10)]:
            rows.append([axis*(t*length - .042*abs(v)*t) + side*(v*w+.033*t*t)
                         + Vector((0,0,h+cup*t*t+.055*abs(v))) for v in (1,0,-1)])
        s.strip(rows)
    return s.bm


def part_lods(name, part):
    """Subsample the original parametric grids. Keep every blade, petal and root."""
    count = len(part["points"])
    levels = []
    for far in (False, True):
        indices = []

        def grid(start, stride, rows, cols, closed=False):
            for y0, y1 in zip(rows, rows[1:]):
                for j in range(0 if closed else 1, len(cols)):
                    a, b = (start + y0*stride + cols[k] for k in (j-1, j))
                    d, c = (start + y1*stride + cols[k] for k in (j-1, j))
                    indices.extend((c, b, a, d, c, a))

        if name == "blade":
            assert count == 14*3
            rows = [0, 2, 5, 8, 11, 13] if far else [0, 1, 3, 5, 7, 9, 11, 13]
            grid(0, 3, rows, [0, 2] if far else range(3))
        elif name == "daisy":
            assert count == 68 + 11*15
            grid(0, 5, [0, 2, 3], [0, 2, 4] if far else range(5), True)
            cols = list(range(0, 12, 2)) if far else list(range(12))
            grid(20, 12, [0, 1, 3], cols, True)
            for j in range(2, len(cols)):
                indices.extend((56+cols[j], 56+cols[j-1], 56))
            for start in range(68, count, 15):
                grid(start, 3, [0, 2, 4] if far else [0, 1, 2, 4], [0, 2] if far else range(3))
        elif name == "frond":
            assert count == 105 + 42*18
            grid(0, 5, range(0, 21, 4 if far else 2), range(5), True)
            for start in range(105, count, 18):
                grid(start, 3, [0, 1, 3, 5] if far else [0, 1, 2, 3, 5], [0, 2] if far else range(3))
        elif name == "bark":
            assert (count-384) % 25 == 0
            grid(0, 16, [0, 1, 3, 5, 8, 11, 14, 17, 20, 23], range(0, 16, 2 if far else 1), True)
            for start in range(384, count, 25):
                grid(start, 5, [0, 1, 4] if far else [0, 1, 2, 4], [0, 2, 4])
        elif name == "root":
            assert count == 270
            for start in range(0, count, 90):
                grid(start, 9, range(0, 10, 3) if far else [0, 1, 3, 5, 7, 9],
                     [0, 2, 4, 6] if far else [0, 1, 3, 4, 6, 7], True)
        elif name == "fibres":
            assert count == part["strand_count"]*12
            for start in range(0, count, 12):
                grid(start, 3, [0, 3] if far else [0, 2, 3], [0, 2])
        else:
            return []
        assert 0 <= min(indices) and max(indices) < count
        assert len(indices) < len(levels[-1] if far else part["indices"])
        levels.append(indices)
    return levels


def export(scene, sculpt):
    # Mesh parts only. Object transforms lay out the Blender contact sheet.
    parts = {"rock": sculpt["runtime_part"]()}
    for obj in scene.objects:
        if obj.get("master"):
            continue
        m = obj.data
        m.calc_loop_triangles()
        name = obj.name.split(".")[0]
        parts[name] = dict(
            points=[[round(x, 6),round(z, 6),round(-y, 6)] for x,y,z in
                    (v.co for v in m.vertices)],
            indices=[i for tri in m.loop_triangles for i in reversed(tri.vertices)])
        if name == "fibres":
            parts[name]["strand_count"] = obj["strand_count"]
        if "Leaf" in m.attributes:
            parts[name]["leaf"] = [[round(x, 5) for x in v.vector] for v in m.attributes["Leaf"].data]
        if lods := part_lods(name, parts[name]):
            parts[name]["lods"] = lods
    (HERE/"beach_parts.json").write_text(json.dumps(parts, separators=(",", ":"))+"\n")
    bpy.data.libraries.write(str(HERE.parents[1] / "production/models/beach/model.blend"), {scene}, compress=True)


def build():
    scene = bpy.data.scenes.new("Beach • parts")
    sculpt = runpy.run_path(str(HERE / "shore_sculpt.py"))
    bake_grain()
    skin, fibres, strand_count = bark()
    sculpt["bake"]()
    sculpt["master"](scene)
    for i, (name, bm) in enumerate([
        ("bark",skin),("root",root()),("frond",frond()),("blade",blade()),
        ("daisy",daisy()),("fibres",fibres),("shell",scallop())]):
        mesh = bpy.data.meshes.new(name)
        bm.to_mesh(mesh)
        bm.free()
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        scene.collection.objects.link(obj)
        obj.location = ((i%4)*1.45, -1.65 - 1.0*(i//4), 0)
        obj.scale = {"bark": (.13,.13,1.5), "blade": (.36,.06,.62), "shell": (.45,.45,.45), "daisy": (.2,.2,.2)}.get(name,(1,1,1))
        if name == "bark":
            trunk = obj
        if name == "fibres":
            obj.location = trunk.location
            obj.scale = trunk.scale
            obj["strand_count"] = strand_count
        print(name, len(mesh.vertices), len(mesh.polygons))
    export(scene, sculpt)
    return scene


if __name__ == "__main__":
    build()
