"""Blender -b --factory-startup --python-exit-code 1 -P assets/models/make_oak.py -- draft.blend"""
import json
import math
from pathlib import Path
import sys

import bpy


def sleeve(rows, sides, grooves, relief, contact=None):
    """Longitudinal, uneven furrows. Taper, fluting and branch collars belong to the sweep."""
    points = []
    for j in range(rows + 1):
        t = j / rows
        for i in range(sides):
            a = math.tau * i / sides
            drift = .13 * math.sin(6 * t + 2 * a) + .08 * math.cos(9 * t - 3 * a)
            phase = (a + drift) * grooves + .55 * math.sin(5 * a - 11 * t)
            cleft = (.5 + .5 * math.cos(phase)) ** 2.5
            ridge = .28 * math.sin(phase * 1.97 + 14 * t) + .4 * math.cos(3 * a + t * 2)
            r = 1 + relief * (ridge - cleft)
            points.append((r * math.cos(a), t, r * math.sin(a)))

    def triangles(dr, ds):
        result = []
        for j in range(0, rows, dr):
            for i in range(0, sides, ds):
                a, b = j * sides + i, j * sides + (i + ds) % sides
                c, d = a + dr * sides, b + dr * sides
                result.extend((a, b, c, c, b, d))
        return result

    return dict(points=points, indices=triangles(1, 1),
                contact=triangles(*contact) if contact else [])


def leaf():
    # Narrow petiole, four pairs of rounded lobes and a folded, pointed terminal lobe.
    profile = [(0, .009), (.095, .011), (.15, .14), (.235, .245), (.29, .184),
               (.386, .312), (.46, .219), (.549, .345), (.623, .25),
               (.726, .314), (.784, .202), (.862, .22), (.951, .127), (1, .008)]
    points, uv, indices = [], [], []
    for j, (t, width) in enumerate(profile):
        for side in (-1, 0, 1):
            z = width * side
            y = .086 * math.sin(math.pi * t) - .148 * abs(z) - .075 * t ** 3
            points.append((t, y + z * (.25 * t - .08), z))
            uv.append((t, .5 + side * .5, .86 if t < .11 else 1))
        if j:
            for a in (3 * j - 3, 3 * j - 2):
                indices.extend((a, a + 3, a + 1, a + 1, a + 3, a + 4))
    return dict(points=points, indices=indices, leaf=uv)


def cushion():
    # An irregular dome, with an inset skirt that sinks into the supporting bark.
    mesh = sleeve(8, 16, 6, .16)
    vertices = []
    for x, t, z in mesh["points"]:
        width = math.cos(t * 1.535)
        tuft = .13 * math.cos(17 * x + 9 * z) * math.sin(11 * z - 4 * x)
        vertices.append((x * width, math.sin(t * 1.535) - .29 + tuft, z * width))
    mesh["points"] = vertices
    return mesh


def export_parts(parts, filename):
    target = Path(sys.argv[sys.argv.index("--") + 1]).resolve()
    if target.exists() or target.suffix != ".blend":
        raise ValueError("Choose a fresh .blend path")
    target.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for i, (name, part) in enumerate(parts.items()):
        mesh = bpy.data.meshes.new(name)
        ids = part["indices"]
        # Preview in Blender Z-up with outward normals. The table uses Godot's clockwise order.
        mesh.from_pydata([(x, -z, y) for x, y, z in part["points"]], [],
                         [ids[k:k + 3][::-1] for k in range(0, len(ids), 3)])
        mesh.update()
        if mesh.validate() or any(p.area <= 0 for p in mesh.polygons):
            raise ValueError(name)
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        obj.location = (2.6 * (i % 4), 3 * (i // 4), 0)
        uv = mesh.uv_layers.new(name="Leaf" if "leaf" in part else "Grain")
        for poly in mesh.polygons:
            start = None
            for k in poly.loop_indices:
                index = mesh.loops[k].vertex_index
                x, y, z = part["points"][index]
                if "leaf" in part:
                    u, v = part["leaf"][index][:2]
                else:
                    u, v = math.atan2(-z, x) / math.tau, -1.65 * y
                    if start is None:
                        start = u
                    u -= round(u - start)
                uv.data[k].uv = (u, v)
        part["points"] = [[round(x, 6), round(z, 6), round(-y, 6)]
                          for x, y, z in (vertex.co for vertex in mesh.vertices)]
    bpy.ops.wm.save_as_mainfile(filepath=str(target), compress=True)
    Path(__file__).with_name(filename).write_text(
        json.dumps(parts, separators=(",", ":")) + "\n", encoding="utf-8")


if __name__ == "__main__":
    export_parts({
        "bark": sleeve(48, 72, 14, .103, (4, 6)),
        "root": sleeve(16, 24, 6, .112, (4, 4)),
        "limb": sleeve(24, 24, 6, .093, (4, 4)),
        "branch": sleeve(8, 8, 3, .048),
        "twig": sleeve(4, 5, 2, 0),
        "moss": cushion(),
        "blade": leaf(),
    }, "oak_parts.json")
