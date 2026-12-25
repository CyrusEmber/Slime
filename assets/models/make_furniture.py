"""Blender -b --factory-startup --python-exit-code 1 -P assets/models/make_furniture.py -- draft.blend"""
import json
import math
import sys
from pathlib import Path

import bpy


def turned(name, profile, n):
    """Unroll each frustum as a fan of congruent trapezoids, seam at +X."""
    vertices = [(r * math.cos(math.tau * i / n), r * math.sin(math.tau * i / n), z)
                for r, z in profile for i in range(n)]
    faces, charts = [], []
    for j, ((r, z), (s, h)) in enumerate(zip(profile, profile[1:])):
        length = math.hypot(h - z, s - r)
        chord = 2 * math.sin(math.pi / n)
        angle = 2 * math.asin((s - r) * chord / (2 * length))

        def uv(i, top):
            if not angle:
                return i * r * chord, top * length
            radius = length * (r / (s - r) + top)
            return radius * math.sin(i * angle), radius * math.cos(i * angle) - length * r / (s - r)

        for i in range(n):
            a, b = j * n + i, j * n + (i + 1) % n
            faces.append((a, b, b + n, a + n))
            charts.append([uv(i, 0), uv(i + 1, 0), uv(i + 1, 1), uv(i, 1)])
    for ring, sign in [(0, -1), (len(profile) - 1, 1)]:
        indices = list(range(ring * n, (ring + 1) * n))[::sign]
        faces.append(indices)
        charts.append([(vertices[k][0], sign * vertices[k][1]) for k in indices])

    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    if mesh.validate():
        raise ValueError(name)
    layer = mesh.uv_layers.new(name="MaterialMetres")
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location.x = len(bpy.context.collection.objects) * 0.5
    for poly, chart in zip(mesh.polygons, charts, strict=True):
        for loop, pair in zip(poly.loop_indices, chart, strict=True):
            layer.data[loop].uv = pair
    for edge in mesh.edges:
        a, b = edge.vertices
        edge.use_seam = a // n == b // n or a % n == b % n == 0
    mesh.calc_loop_triangles()
    result = []
    for tri in mesh.loop_triangles:
        p = [mesh.vertices[i].co for i in tri.vertices]
        uv = [layer.data[i].uv for i in tri.loops]
        if (uv[1] - uv[0]).cross(uv[2] - uv[0]) <= 0:
            raise ValueError(f"{name}: flipped UV")
        for i in range(3):
            ratio = (uv[i] - uv[i-1]).length / (p[i] - p[i-1]).length
            if abs(ratio - 1) > 0.001:
                raise ValueError(f"{name}: UV scale {ratio}")
        for (x, y, z), (u, v) in zip(p, uv):
            result.extend(round(k, 7) for k in (x, z, -y, u, v))
    print(name, len(mesh.loop_triangles), "triangles")
    return result


bpy.ops.wm.read_factory_settings(use_empty=True)
parts = {
    "leg": turned("Turned oak", [
        (.055, 0), (.055, .045), (.041, .062), (.043, .115), (.054, .132),
        (.054, .15), (.037, .17), (.044, .40), (.059, .445), (.058, .48),
        (.043, .51), (.059, .534), (.059, .63)], 12),
    "bowl": turned("Earthenware", [
        (.061, 0), (.061, .012), (.081, .019), (.116, .058), (.123, .082),
        (.123, .091), (.111, .091), (.105, .065), (.077, .035), (.057, .026)], 20),
}
path = Path(__file__).with_name("furniture_parts.json")
path.write_text(json.dumps(parts, separators=(",", ":")) + "\n", encoding="utf8")
if "--" in sys.argv:
    bpy.ops.wm.save_as_mainfile(filepath=str(Path(sys.argv[sys.argv.index("--")+1]).resolve()))
