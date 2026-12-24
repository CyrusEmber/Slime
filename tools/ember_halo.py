"""Blender background builder. Pass a new draft directory after --."""
import math
import random
import sys
from pathlib import Path

import bpy
import bmesh

out = Path(sys.argv[sys.argv.index("--") + 1]).resolve()
out.mkdir(parents=True, exist_ok=True)
if (out / "ember_halo.blend").exists():
    raise FileExistsError("Choose a new draft directory")
bpy.ops.wm.read_factory_settings(use_empty=True)
rng = random.Random(173)
# A folded section in radial/depth coordinates. Raised lips catch the light.
section = [(-1, -.45), (-.98, .36), (-.76, .87), (-.52, 1),
           (-.4, .74), (-.12, .62), (.13, .83), (.54, .99),
           (.69, .73), (.92, .57), (1, -.25), (.62, -.86),
           (.1, -.94), (-.54, -.77)]
vertices, faces = [], []


def arc(start, end, phase):
    count = round((end - start) * 1.7)
    sides = len(section)
    base = len(vertices)
    breaks = [[rng.uniform(0, .069) for _ in section] for _ in range(2)]
    for i in range(count + 1):
        t = i / count
        a = math.radians(start + (end - start) * t)
        edge = min(i, count - i)
        erosion = math.exp(-edge / 6)
        radius = 1.236 + .009 * math.sin(8*a) + .005 * math.cos(23*a + phase)
        width = .049 + .005 * math.sin(17*a + phase) + rng.uniform(-.004, .004)
        depth = .068 * math.cos(3*a + phase) + .012 * math.sin(14*a)
        for j, (r, z) in enumerate(section):
            # Stagger the exposed strata. Decay the tear into the arc without folding it.
            shift = breaks[int(t > .5)][j] * erosion * (1 if t < .5 else -1)
            theta = a + shift
            grain = rng.uniform(-.004, .004)
            d = radius + r * width * (1 - .23 * erosion) + grain
            height = depth + z * .044 + r * .024 * math.sin(11*a + phase)
            height += grain + .005 * math.sin(j*5 + a*33)
            vertices.append((d*math.cos(theta), -height, d*math.sin(theta)))
        if i:
            for j in range(sides):
                k = base + (i-1)*sides
                left, right = k+j, k+(j+1) % sides
                faces.append((left, right, right+sides, left+sides))
    for k in (base, base + count*sides):
        center = len(vertices)
        vertices.append(tuple(sum(v[c] for v in vertices[k:k+sides])/sides for c in range(3)))
        for j in range(sides):
            faces.append((center, k+j, k+(j+1) % sides))


arc(38, 181, 0.0)
arc(-91, 20, 2.1)
mesh = bpy.data.meshes.new("EmberHalo")
mesh.from_pydata(vertices, [], faces)
bm = bmesh.new()
bm.from_mesh(mesh)
bmesh.ops.triangulate(bm, faces=list(bm.faces))
bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
assert all(e.is_manifold for e in bm.edges)
assert all(f.calc_area() > 1e-10 for f in bm.faces)
bm.to_mesh(mesh)
bm.free()
mesh.update()
obj = bpy.data.objects.new("EmberHalo", mesh)
bpy.context.collection.objects.link(obj)
bpy.context.view_layer.objects.active = obj
obj.select_set(True)
bronze = bpy.data.materials.new("Aged bronze")
bronze.diffuse_color = (.20, .089, .035, 1)
bronze.metallic = .86
bronze.roughness = .38
mesh.materials.append(bronze)
bpy.ops.wm.save_as_mainfile(filepath=str(out / "ember_halo.blend"))
bpy.ops.wm.obj_export(filepath=str(out / "ember_halo.obj"), export_materials=False,
                      export_selected_objects=True, forward_axis='NEGATIVE_Z', up_axis='Y')
print("HALO", len(mesh.vertices), "vertices,", len(mesh.polygons), "triangles")
