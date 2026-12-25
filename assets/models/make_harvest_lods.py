"""Build harvest_lods.blend and the matching Godot render data with Blender 5.x.

blender --factory-startup -b --python-exit-code 1 -P assets/models/make_harvest_lods.py
Append -- reference to also export the unmodified source for the Godot fidelity check.
Then run Godot with --path . --script res://tools/bake_harvest.gd to build the runtime resources.
"""
import json
import sys
from math import cos, sin, tau, pi
from pathlib import Path
from random import Random

import bpy
import numpy as np
from mathutils import Vector as V

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import make_harvest as h
from make_harvest import X, Z, blend, radial, tint

BUILDERS = {
    "plant_berry_bush": (h.bush, [80000, 16000, 3200, 300]),
    "plant_wheat": (h.wheat, [45000, 13000, 2600, 120]),
    "plant_chia": (h.chia, [72000, 15000, 2200, 250]),
    "plant_fungi": (h.fungi, [34000, 8000, 1600, 120]),
}
OUT = h.OUT / "lod"
LIBRARY = HERE.parents[1] / "production/models/harvest/harvest_lods.blend"
# Stable indices into harvest.gdshader. Keep all eight surfaces in one draw.
SURFACES = ("plant", "bark", "fruit", "grain", "cap", "gill", "stem", "soil")


def strip(rows, material="plant", closed=False):
    """Join rings or ribbons. A one-point end forms a fan without degenerate faces."""
    mesh = h.brush
    last = []
    for row in rows:
        ids = []
        for p, c in row:
            ids.append(len(mesh.points))
            mesh.points.append(p)
            mesh.colors.append((*c, 1))
        if last:
            n = max(len(last), len(ids))
            for i in range(n if closed else n-1):
                face = [last[i % len(last)], last[(i+1) % len(last)],
                        ids[(i+1) % len(ids)], ids[i % len(ids)]]
                mesh.faces.append(tuple(dict.fromkeys(face)))
                mesh.slots.append(material)
        last = ids


def kite(a, b, side, color, mat="plant"):
    mid = blend(a, b, .46)
    strip([[(a, color*.55)], [(mid-side, color), (mid+side, color*.85)], [(b, color*1.3)]], mat)


class NearBrush(h.Brush):
    """LOD0 samples the sculpt's surfaces without changing its growth or scattering."""

    def grid(self, rows, mat, wrap=False, feature=None):
        if feature in ("berry", "chia"):
            # Keep the samples immediately before and after each serration.
            rows = [[row[i] for i in (0, 2, 4, 6, 8)]
                    for j, row in enumerate(rows) if j % 4 != 2]
        elif feature == "blade":
            rows = [row[::2] for row in rows]
        elif feature == "small":
            rows = rows[::2]
        elif feature == "drop":
            # Every floret, kernel, moss tuft and pebble retains its original axis.
            # Use single-vertex poles in place of the nearly coincident end rings.
            steps = 4 if mat == "grain" else 3
            n = min(len(rows[0]), 5 if mat == "soil" else 6)
            rings = []
            for j in range(steps+1):
                row = rows[round((len(rows)-1)*j/steps)]
                if j in (0, steps):
                    rings.append([(sum((p for p, _ in row), V())/len(row), row[0][1])])
                else:
                    rings.append([row[round(i*len(row)/n)] for i in range(n)])
            strip(rings, mat, True)
            return
        elif feature in ("tube", "vein") and len(rows[0]) == 4:
            if mat == "plant":
                # Follow the lit crest of each vein. A ribbon along the tube axis
                # sinks into the folded leaf where its coarser chords rise.
                ribbon = []
                for row in rows:
                    center = (row[0][0]+row[2][0])*.5
                    radius = (row[0][0]-center).length
                    normal = (row[0][0]-center).cross(row[1][0]-center).normalized()
                    side = normal.cross(Z).normalized()
                    if not side.length_squared:
                        side = normal.orthogonal().normalized()
                    if feature == "vein":
                        center += Z * (.8 * radius + .001)
                    ribbon.append([(center+side*radius*s, row[0][1]) for s in (-1, 1)])
                rows, wrap = ribbon, False
            elif mat == "fruit":
                # Keep the complete fine wheat awns, thin out only the fruit ribs.
                rows = rows[::2]
        elif mat == "fruit":
            rows = [row[::2] for row in rows[::2]]
        elif mat in ("stem", "gill", "cap"):
            # 96 samples retain alternating ridges for all 48 gills.
            rows = [row[::2] for row in rows]
        super().grid(rows, mat, wrap)


class MidBrush(h.Brush):
    """Reuse the full growth pass, including all seed draws, at the first switch."""

    def grid(self, rows, mat, wrap=False, feature=None):
        def sample(steps, sides):
            return [[row[round(i*len(row)/sides)] for i in range(sides)]
                    for row in (rows[round(j*(len(rows)-1)/steps)] for j in range(steps+1))]

        if feature in ("berry", "chia"):
            # Read the lobes at their extrema. Keep the fold and tint the midrib.
            stations = ([0, 3, 6, 9, 12, 16, 20, 23, 26, 29, 32] if feature == "berry"
                        else [0, 3, 5, 7, 9, 11, 13, 16, 19, 21, 23, 25, 27, 29, 32])
            rows = [[rows[j][0], (rows[j][4][0], rows[j][4][1]*1.16), rows[j][-1]]
                    for j in stations]
        elif feature == "vein":
            return
        elif feature == "small":
            strip([[rows[0][1]], rows[4], [rows[-1][1]]], mat)
            return
        elif feature == "blade":
            rows = [row[::2] for row in rows[::2]]
        elif feature == "drop":
            # Every kernel and petal retains its axis. Collapse the near-zero poles.
            if mat == "plant" and len(rows) == 4:
                # One bright wedge per moss tuft instead of a closed volume.
                strip([[rows[1][0], rows[1][2]], [rows[-1][0]]], mat)
                return
            if mat == "soil" and len(rows) == 5 and (rows[2][0][0]-rows[2][3][0]).length < .058:
                return
            rings = sample(3 if mat == "grain" else 2, 4 if mat != "plant" else 3)
            for j in (0, -1):
                rings[j] = [(sum((p for p, _ in rows[j]), V())/len(rows[j]), rows[j][0][1])]
            strip(rings, mat, True)
            return
        elif feature == "tube":
            if mat == "fruit" or (mat == "plant" and len(rows[0]) == 4):
                return
            if mat == "grain":
                # A tapered, curved strand at every original kernel.
                rows = [[row[0], row[2]] for row in rows[::2]]
                wrap = False
            else:
                rows = sample(min(5, (len(rows)+1)//2), 6 if mat == "bark" else 3)
        elif mat == "fruit":
            rows = sample(8, 16)  # sample a crest and a valley for each of the eight ribs
        elif mat in ("stem", "cap", "gill"):
            # Avoid aliasing the 48 gills into a single bright ring.
            count = 32
            rows = [[(row[k][0], (row[k][1]+row[k+2][1])*.5)
                     for k in range(0, 192, 192//count)] for row in rows]
        elif mat == "soil":
            rows = sample(3, 28)
        super().grid(rows, mat, wrap)


class DistantFloor(h.Brush):
    """Reuse the LOD1 footprint, larger pebbles and centre of each moss cushion."""

    def __init__(self):
        super().__init__()
        self.sprigs = 0

    def grid(self, rows, mat, wrap=False, feature=None):
        if feature == "small":
            self.sprigs += 1
            if self.sprigs % 6 == 1:
                strip([[rows[4][0], rows[4][-1]], [rows[0][1]]], mat)
        elif feature == "drop" and mat == "soil":
            ring = rows[len(rows)//2]
            side = len(ring)//2
            if len(rows) == 5 and (ring[0][0]-ring[side][0]).length < .098:
                return
            tip = rows[-1][0]
            strip([[ring[0], ring[side]], [tip]], mat)
            strip([[ring[side//2], ring[side+side//2]], [tip]], mat)
        elif mat == "soil":
            strip([rows[j][::4] for j in (0, 4, 9)], mat, True)


class Detail:
    """Simplified LOD2–3 shapes follow the original growth paths and seed stream."""

    def __init__(self, level, is_bush):
        self.level = level
        self.is_bush = is_bush
        self.blades = self.leaves = 0

    def stem(self, path, sizes, color, mat="plant", n=7, flute=0):
        lod = self.level
        twig = len(path) == 2
        trunk = mat == "bark" and not twig
        if twig and lod == 3:
            return
        segments = 1 if twig else (5-lod if trunk else 4-lod)
        if lod == 3 and self.is_bush:
            segments = 2  # Keep the bend between each branch and its hanging fruit.
        ids = [round(i*(len(path)-1)/segments) for i in range(segments+1)]
        colors = [color[i] for i in ids] if isinstance(color, list) else [color]*len(ids)
        if lod == 3 or not trunk:
            d = (path[-1]-path[0]).normalized()
            side = d.cross(V((.23, 1, .1))).normalized()
            strip([[(path[i]+side*s*sizes[i]*1.5, c) for s in [-1, 1]]
                   for i, c in zip(ids, colors)], mat)
        else:
            rings = 3
            h.tube([path[i] for i in ids], [sizes[i] for i in ids], colors, mat, rings, flute*.3)

    def leaf(self, p, d, length, width, rise, bend, c, kind, roll=0):
        lod = self.level
        across = Z.cross(d)*cos(roll)+Z*sin(roll)
        tip = p+d*length+Z*rise
        if kind == "small":
            return
        bush = kind == "berry"
        self.leaves += 1
        if lod == 3 and bush:
            if self.leaves % 4 == 2:
                # One folded fan covers the four leaves issuing from this joint.
                strip([[(p-d*.22+across*.16, c*.65), (p-d*.17-across*.17, c*.78)],
                       [(p+d*.13+across*.36+Z*bend, c), (p+d*.12-across*.36+Z*bend, c*.83)],
                       [(tip+d*.065, c*1.17)]])
            return
        if lod == 3:
            kite(p-d*.12-Z*.08, tip+Z*.034, across*width*1.29, c)
            return
        segments = 3 if bush else 5
        rows = [[(p, c*.54)]]
        for j in range(1, segments):
            t = j/segments
            radius = sin(pi*t)**.55
            w = width*radius*(1.19-.59*t)
            w *= 1.05 if bush else .98
            center = p+d*(length*t)+Z*(t*rise+4*t*(1-t)*bend)
            row = []
            for s in [1, 0, -1]:
                point = center+across*(s*w)+(d*.25-Z*.19)*abs(s)*w
                row.append((point, c*(.62+.58*t+.11*abs(s))))
            rows.append(row)
        strip(rows+[[(tip, c*1.27)]])

    def sunberry(self):
        lod = self.level
        sides = 8 if lod == 2 else 4
        rings = 4 if lod == 2 else 2
        c = tint("ff8101")
        rows = [[(-Z*.161, c*.69)]]
        for j in range(1, rings):
            a = j*pi/rings
            row = []
            for k in range(sides):
                p = radial(tau*k/sides)*(.154*sin(a)**.91)-Z*(.161*cos(a))
                row.append((p, c+tint("006500")*(.32*j/rings)))
            rows.append(row)
        strip(rows+[[(Z*.161, c*1.24)]], "fruit", True)
        return h.brush.finish("item_berry")

    def blade(self, p, d, reach, height, sag, width, c):
        lod = self.level
        self.blades += 1
        if lod == 3 and self.blades % 7 != 1:
            return
        steps = 6 if lod == 2 else 2
        rows = []
        for i in range(steps+1):
            t = i/steps
            center = p+d*reach*t**1.45+Z*(height*t-sag*t**2.65)
            roll = (1.3 if lod == 2 else .93)*sin(t*3+d.x)
            axis = Z.cross(d)*cos(roll)+Z*sin(roll)
            w = width*(1.06, 3.94)[lod-2]*sin(pi*(.2+.8*t))**.7
            rows.append([(center+axis*(w*s), c*(.51+.83*t+.1*s))
                         for s in ([1, -1] if i < steps else [0])])
        strip(rows)

    def ear(self, curve, color):
        lod = self.level
        steps = 5 if lod == 2 else 3
        path = [curve(j/steps*1.08) for j in range(steps+1)]
        if lod == 3:
            side = (path[-1]-path[0]).cross(V((.23, 1, .1))).normalized()
            strip([[(p+side*s*.069, color*(1+s*.25)) for s in [-1, 1]]
                   for p in path[:-1]]+[[(path[-1], color)]], "grain")
        else:
            widths = [.062*(1-.46*i/steps) for i in range(steps)]
            h.tube(path, widths+[.003], color*.84, "grain", 3)

    def grain(self, a, b, w, color, hair, row):
        if self.level == 2:
            if row != 2:
                kite(a, b, (b-a).cross(hair).normalized()*w*1.25, color*1.1, "grain")
            mid = b + hair*.53 + Z*.016
            side = hair.cross(V((0, 1, 0))).normalized()*.005
            strip([[(b, color)], [(mid-side, color), (mid+side, color)],
                   [(b+hair-Z*.052, color*1.4)]], "grain")

    def spike(self, b, axis, height, dry):
        lod = self.level
        c = tint("c4802e" if dry else "9251df")
        length = .074 if dry else .129
        if lod == 3:
            for d in (X, V((0, 1, 0))):
                kite(b, b+axis*height, d*length*1.29, c)
            return
        count = 5 if dry else 6
        path = [b+axis*(height*i/count) for i in range(count+1)]
        width = length*.91
        radii = [width*(1-.65*(j/count)**2) for j in range(count)]+[.005]
        h.tube(path, radii, [c*(.67+.47*j/count) for j in range(count+1)], n=4)
        for j in range(count):
            for k in range(5):
                d = radial(tau*k/5+j*2.4)
                tip = path[j]+d*length*(1-.54*(j/count)**2)+axis*.097
                kite(path[j], tip, Z.cross(d)*.046, c*(1.12+.28*sin(2*j+k)))

    def mushroom(self, source):
        lod = self.level
        rings = [[0, 2, 4, 6, 8, 11, 12, 13, 14, 15, 16, 17, 20], [1, 4, 7, 13, 16, 20]][lod-2]
        n = 20 if lod == 2 else 4
        rows = []
        for j in rings:
            if j in (0, 20):
                p, c = source[j][0]
                rows.append([(V((0 if j == 0 else .11, 0, p.z)), c)])
            else:
                row = [source[j][round(k*192/n)] for k in range(n)]
                if lod == 3 and j == 13:
                    row = [(p, tint("cf6723")) for p, c in row]
                rows.append(row)
        gill = rings.index(11 if lod < 3 else 13)
        neck = rings.index(8 if lod < 3 else 7)
        strip(rows[:neck+1], "stem", True)
        strip(rows[neck:gill+1], "gill", True)
        strip(rows[gill:], "cap", True)
        return h.brush.finish("item_mushroom")

    def soil(self, index):
        if self.level == 2:
            h.brush = DistantFloor()
            h.rng = Random(22+index)
            h.habitat(index)
            h.brush = h.Brush()
            return
        wide = index == 3
        rng = Random(22+index)
        radius = (1.11, .85, .93, 1.27)[index]
        n = 6
        height = .18 if wide else .076
        row = []
        for j in range(n):
            angle = j*tau/n
            p = radial(angle)*radius*(1+.048*sin(3*angle+index)+.025*sin(5*angle))
            p.y *= .78
            row.append((p, tint("815337")*rng.uniform(.57, 1.2)))
        strip([row, [(Z*height, tint("593522"))]], "soil", True)
        h.finish("Forest floor • "+h.group.name)


def build():
    scene = bpy.data.scenes.new("Harvest • game meshes")
    h.materials = h.palette()
    for lod in range(4):
        h.brush = (NearBrush, MidBrush, h.Brush, h.Brush)[lod]()
        layer = bpy.data.collections.new("LOD%d" % lod)
        scene.collection.children.link(layer)
        for i, (name, (builder, _)) in enumerate(BUILDERS.items()):
            detail = Detail(lod, is_bush=builder is h.bush)
            h.group = bpy.data.collections.new(f"{name}_LOD{lod}")
            layer.children.link(h.group)
            h.root = bpy.data.objects.new(h.group.name, None)
            h.group.objects.link(h.root)
            h.root.location = (-1.69 if i%2 == 0 else 1.69, 12.92 if i < 2 else -3.2, 0)
            h.group.instance_offset = h.root.location
            h.group.asset_mark()
            h.rng = Random(1849+i)
            if lod < 2:
                builder()
                h.rng = Random(22+i)
                h.habitat(i)
            else:
                builder(detail)
                detail.soil(i)
            for obj in h.group.objects:
                if obj.data:
                    obj.name = f"{obj.name.split(' • plant_')[0]}_LOD{lod}"
                    obj.data.color_attributes.active_color = obj.data.color_attributes["Pigment"]
        layer.hide_render = layer.hide_viewport = lod != 0
    rig = h.studio(scene)
    bpy.context.window.scene = scene
    for o in rig.objects:
        o.hide_set(True)
    for area in bpy.context.screen.areas:
        if area.type == 'VIEW_3D':
            view = area.spaces.active
            view.camera = scene.camera
            view.region_3d.view_perspective = 'CAMERA'
            view.region_3d.view_camera_zoom = 1
            view.overlay.show_overlays = False
            view.shading.color_type = 'VERTEX'
    scene.render.filepath = "//harvest_lod_"
    return scene


def triangles(mesh):
    mesh.calc_loop_triangles()
    indices = np.empty(3*len(mesh.loop_triangles), np.int32)
    mesh.loop_triangles.foreach_get("vertices", indices)
    xyz = np.empty(3*len(mesh.vertices), np.float32)
    mesh.vertices.foreach_get("co", xyz)
    points = xyz.reshape(-1, 3).astype(float)
    assert len(indices) and indices.min() >= 0 and indices.max() < len(points)
    assert np.isfinite(points).all(), mesh.name
    faces = points[indices.reshape(-1, 3)]
    area = np.cross(faces[:, 1]-faces[:, 0], faces[:, 2]-faces[:, 0])
    assert np.all(np.linalg.norm(area, axis=1) > 0), mesh.name
    keys = np.unique(points, axis=0, return_inverse=True)[1].ravel()
    ids = np.sort(keys[indices].reshape(-1, 3), axis=1)
    assert len(np.unique(ids, axis=0)) == len(ids), mesh.name
    return indices.reshape(-1, 3)


def godot(v):
    return [round(x, 7) for x in (v.x, v.z, -v.y)]


def surface_ids(mesh, surfaces=SURFACES):
    """The brush starts a separate grid at every material boundary."""
    palette = [surfaces.index(m.name.split(" / ")[-1].split(".")[0]) for m in mesh.materials]
    faces = np.empty(len(mesh.polygons), np.int32)
    mesh.polygons.foreach_get("material_index", faces)
    corners = np.empty(len(mesh.loops), np.int32)
    mesh.loops.foreach_get("vertex_index", corners)
    sizes = np.empty(len(faces), np.int32)
    mesh.polygons.foreach_get("loop_total", sizes)
    slots = np.repeat(np.asarray(palette)[faces], sizes)
    ids = np.full(len(mesh.vertices), -1, np.int32)
    ids[corners] = slots
    assert ids.min() >= 0 and np.array_equal(ids[corners], slots), mesh.name
    return ids


def export_reference():
    """Keep the source objects separate so textures follow each fruit and mushroom."""
    source = HERE.parents[1] / "production/models/harvest/model.blend"
    with bpy.data.libraries.load(str(source)) as (_, target):
        target.collections = list(BUILDERS)
    with (OUT / "reference.bin").open("wb") as stream:
        stream.write(b"HAR2")
        for group in target.collections:
            objects = [o for o in group.objects if o.type == "MESH"]
            stream.write(len(objects).to_bytes(4, "little"))
            for obj in objects:
                mesh = obj.data
                axes = obj.matrix_basis.to_3x3().col
                transform = [godot(v) for v in (axes[0], axes[2], -axes[1], obj.location)]
                stream.write(np.asarray(transform, dtype="<f4").tobytes())
                vertices = [godot(v.co) for v in mesh.vertices]
                normals = [godot(v.normal) for v in mesh.vertices]
                colors = np.empty((len(vertices), 4), np.float32)
                mesh.color_attributes["Pigment"].data.foreach_get("color", colors.ravel())
                colors[:, 3] = surface_ids(mesh) / 255.0
                for array, dtype in [(vertices, "<f4"), (normals, "<f4"), (colors, "<f4"),
                                     (triangles(mesh)[:, ::-1], "<i4")]:
                    data = np.asarray(array, dtype=dtype).tobytes()
                    stream.write(len(data).to_bytes(4, "little"))
                    stream.write(data)


def pack(objects, surfaces=SURFACES):
    data = dict(points=[], normals=[], colors=[], surfaces=[], indices=[])
    for o in objects:
        mesh = o.data
        offset = len(data["points"])//3
        data["surfaces"].extend(surface_ids(mesh, surfaces).tolist())
        data["indices"].extend((triangles(mesh)[:, ::-1]+offset).ravel().tolist())
        for v, attr in zip(mesh.vertices, mesh.color_attributes["Pigment"].data):
            data["points"].extend(godot(v.co))
            data["normals"].extend(godot(v.normal))
            data["colors"].extend(round(t, 5) for t in attr.color[:3])
    return data


def audit():
    report, assets = {}, {}
    for name, (_, limits) in BUILDERS.items():
        report[name] = []
        assets[name] = dict(levels=[], anchors=[])
        last = float("inf")
        for lod, limit in enumerate(limits):
            coll = bpy.data.collections[f"{name}_LOD{lod}"]
            objects = [o for o in coll.objects if o.data]
            items = [o for o in objects if o.name.startswith(("Sunberry 0", "Bolete "))]
            ground = [o for o in objects if o.name.startswith("Forest floor")]
            body = [o for o in objects if o not in items+ground]
            assert len(ground) == 1 and len(items) == {"plant_berry_bush": 7, "plant_fungi": 3}.get(name, 0)
            assert len({o.data for o in items}) <= 1
            anchors = []
            for item in items:
                transform = item.matrix_basis
                axes = transform.to_3x3().col
                anchors.append(sum([godot(v) for v in (axes[0], axes[2], -axes[1], item.location)], []))
            if lod == 0:
                assets[name]["anchors"] = anchors
            assert anchors == assets[name]["anchors"], (name, lod)
            data = dict(base=pack(body+ground), item=pack(items[:1]) if items else {})
            assets[name]["levels"].append(data)
            counts = [sum(len(o.data.loop_triangles) for o in group) for group in (body, items, ground)]
            total = sum(counts)
            print(name, lod, counts, total, "/", limit, flush=True)
            report[name].append(dict(lod=lod, body=counts[0], items=counts[1], floor=counts[2],
                                     triangles=total, budget=limit))
            assert total <= limit and total < last, (name, lod, total)
            last = total
    (OUT / "counts.json").write_text(json.dumps(report, indent=2))
    (OUT / "harvest_lods.json").write_text(json.dumps(assets, separators=(",", ":"))+"\n")


if __name__ == "__main__":
    assert bpy.app.background, "Use a separate background process"
    OUT.mkdir(parents=True, exist_ok=True)
    scene = build()
    bpy.data.libraries.write(str(OUT / "staging.blend"), {scene}, compress=True)
    bpy.ops.wm.open_mainfile(filepath=str(OUT / "staging.blend"))
    audit()
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(LIBRARY), compress=True)
    if "--" in sys.argv and "reference" in sys.argv[sys.argv.index("--")+1:]:
        export_reference()
