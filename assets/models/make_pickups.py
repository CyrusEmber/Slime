"""Build the five standalone harvest items in background Blender 5.x.

blender --factory-startup -b --python-exit-code 1 -P assets/models/make_pickups.py
Append -- preview to render the sheet and individual views after reopening it.
"""
import json
import sys
from math import cos, exp, pi, sin, sqrt, tau
from pathlib import Path
from random import Random

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Vector as V, noise
from mathutils.bvhtree import BVHTree

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import make_harvest as h
from make_harvest import Z, blend, radial, tint
from make_harvest_lods import strip, triangles

OUT = h.OUT / "pickups"
SOURCE = HERE.parents[1] / "production/models/harvest/model.blend"
TARGET = HERE.parents[1] / "production/models/pickups/model.blend"
ITEMS = ("berry", "grain", "chia_seed", "mushroom", "mycelium")
EXTRACT = ("item_berry", "item_mushroom")
KERNELS = {"grain": 48, "chia_seed": 192}


def seed_material(chia):
    """Chia has irregular light marbling on individual dark or ivory seeds."""
    if not chia:
        return h.surface("Wheat", .34, 8, .18, 2, .035)
    mat = h.surface("Chia", .33, 4.8, .38, 1)
    tree = mat.node_tree
    mix = next(n for n in tree.nodes if n.type == "MIX_RGB")
    grain = next(n for n in tree.nodes if n.type == "TEX_NOISE")
    ramp = tree.nodes.new("ShaderNodeValToRGB")
    ramp.location = (-538, -280)
    ramp.color_ramp.elements[0].position = .44
    ramp.color_ramp.elements[0].color = (.31, .27, .24, 1)
    ramp.color_ramp.elements[1].position = .59
    ramp.color_ramp.elements[1].color = (2.4, 2.37, 2.32, 1)
    ramp.color_ramp.elements.new(.53).color = (.81, .84, .91, 1)
    tree.nodes.remove(next(n for n in tree.nodes if n.type == "MAP_RANGE"))
    tree.links.new(grain.outputs["Fac"], ramp.inputs[0])
    tree.links.new(ramp.outputs[0], mix.inputs[2])
    return mat


def settle(rng, count, chia):
    """Drop each oriented seed onto a height field of the preceding ellipsoids.

    Try a set of positions and prefer low, central contacts. The footprint and
    two Z intercepts come from the rotated ellipsoid's quadratic form.
    """
    pixels = 16
    y, x = np.mgrid[-18:19, -18:19]
    zmap = np.zeros((512, 512))
    for i in range(count):
        tilt = rng.uniform(-.53, .53)
        roll = rng.uniform(-.63, .63) if chia else rng.uniform(-1.47, 1.47)
        rotation = Euler((roll, tilt, rng.random()*tau)).to_matrix()
        radii = np.array([1, .69 if chia else .57, .46 if chia else .54])
        basis = np.array(rotation) * radii * rng.uniform(.88, 1.09)
        # A little compression keeps their fluted skins touching in silhouette.
        q = np.linalg.inv(basis @ basis.T * .92)
        b = (x*q[0, 2] + y*q[1, 2])/pixels
        c = (x*x*q[0, 0] + 2*x*y*q[0, 1] + y*y*q[1, 1])/pixels**2 - 1
        disc = b*b - q[2, 2]*c
        inside = disc > 0
        mid = -b[inside]/q[2, 2]
        half = np.sqrt(disc[inside])/q[2, 2]
        reach = 2 + (.98 if chia else .86)*(i+1)**(1/3)
        a, r = np.array([(rng.random()*tau, sqrt(rng.random())*reach) for _ in range(112)]).T
        cx = np.rint(pixels*r*np.cos(a)).astype(int)
        cy = np.rint(pixels*r*np.sin(a)*.87).astype(int)
        # Settle in a local hollow instead of balancing on a single high point.
        for step in (0, 4, 2, 1):
            if step:
                cx = cx[best] + step*np.tile([-1, 0, 1], 3)
                cy = cy[best] + step*np.repeat([-1, 0, 1], 3)
                r = np.hypot(cx, cy)/pixels
            cols = 256 + cx[:, None] + x[inside]
            rows = 256 + cy[:, None] + y[inside]
            heights = (zmap[rows, cols] - mid + half).max(axis=1)
            best = np.argmin(heights + r*(.24 if step else .91 if chia else .96))
        cells = rows[best], cols[best]
        z = heights[best]
        zmap[cells] = np.maximum(zmap[cells], z+mid+half)
        grounded = z + (mid-half).min() < .08
        yield V((cx[best]/pixels, cy[best]/pixels, z)), tuple(map(V, basis.T)), grounded


def seeds(chia):
    key = "chia_seed" if chia else "grain"
    h.materials[key] = seed_material(chia)
    rng = Random(1351 if chia else 249)
    sides, rings = (24, 15) if chia else (52, 32)
    for center, (axis, u, v), grounded in settle(rng, KERNELS[key], chia):
        if chia:
            color = tint(rng.choices(["655951", "545059", "afa6a0", "fff4e2"], [45, 29, 10, 16])[0])
        else:
            color = tint(rng.choice(["ed9a28", "ffb53a", "fcb233", "f3a436"]))
        rows = [[(center-axis, color*.52)]]
        for j in range(1, rings):
            t = -cos(pi*j/rings)
            belly = sin(pi*j/rings)**(.94 if chia else .90)
            width = belly*(1-(.066 if chia else .09)*t)
            row = []
            for k in range(sides):
                a = tau*k/sides
                groove = 0 if chia else exp(-39*(1-cos(a)))
                flutes = .009*cos(11*a+t*1.6) + .006*sin(18*a-t)
                heel = max(0, (-t-.78)/.22)**2
                fleck = heel*(.5+.5*cos(6*a))
                d = -u*sin(a) + v*(cos(a)-.36*groove)
                p = center + axis*t + d*(width*(1+flutes+.065*fleck)) + v*(.06*t*t*belly)
                c = color*(1+4*flutes-.79*groove)
                if not chia:
                    c = blend(c, tint("ffe5ac"), .91*fleck)
                row.append((p, c))
            rows.append(row)
        rows.append([(center+axis, color*.78)])
        if grounded:
            floor = min(p.z for row in rows for p, _ in row)
            for row in rows:
                for p, _ in row:
                    p.z -= floor
        strip(rows, key, True)
    return h.brush.finish("item_seed / " + key)


def ico(level):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=level, radius=1)
    bm.verts.index_update()
    points = [v.co.normalized() for v in bm.verts]
    faces = [tuple(v.index for v in f.verts) for f in bm.faces]
    bm.free()
    return points, faces


def earth(direction):
    """Shared radial surface for the broken soil and the threads wrapped over it."""
    lump = noise.fractal(direction*2.1, .71, 2.2, 5)
    r = 1 + .185*lump + .053*sin(5*direction.x + 3*direction.y)
    x, y, z = direction*r
    return V((x, .84*y, .78*max(-.79, z+.1*x-.05*y))), lump


def soil(rng):
    brush = h.brush
    points, faces = ico(6)
    for direction in points:
        p, lump = earth(direction)
        c = tint("63381e")*max(.14, 1+1.25*lump+rng.uniform(-.4, .4))
        brush.points.append(p)
        brush.colors.append((*c, 1))
    brush.faces.extend(faces)
    brush.slots.extend(["peat"]*len(faces))
    # Embed small clasts and flakes, with no loose terrain under the pickup.
    points, faces = ico(2)
    for i in range(520):
        z = rng.uniform(-.67, 1)
        d = radial(rng.random()*tau)*sqrt(1-z*z) + Z*z
        p, _ = earth(d)
        size = .017+.097*rng.random()**3
        c = tint(rng.choice(["522f1f", "79421e", "4b2c1c", "96552b", "58311f"]))
        scale = V((1, rng.uniform(.43, 1.1), rng.uniform(.36, 1)))
        start = len(brush.points)
        for v in points:
            f = rng.uniform(.69, 1.3)
            brush.points.append(p + (v*scale*f - d*.28)*size)
            brush.colors.append((*(c*f), 1))
        brush.faces.extend(tuple(start+i for i in face) for face in faces)
        brush.slots.extend(["peat"]*len(faces))


def thread(path, radius, color, sides):
    """Taper a ridged strand along its surface path with closed, pointed ends."""
    rows = [[(path[0], color*.67)]]
    u = (path[1]-path[0]).orthogonal().normalized()
    for i in range(1, len(path)-1):
        t = i/(len(path)-1)
        d = (path[i+1]-path[i-1]).normalized()
        v = d.cross(u).normalized()
        u = v.cross(d)
        width = radius*(1-.97*t)**.69*(1+.09*sin(27*t))*min(1, .37+8*t)
        row = []
        for j in range(sides):
            a = tau*j/sides
            ripple = cos(3*a+14*t)
            point = path[i] + (u*cos(a)+v*sin(a))*width*(1+.12*ripple)
            row.append((point, color*(1+.18*ripple)))
        rows.append(row)
    strip(rows + [[(path[-1], color*.74)]], "hyphae", True)


def filaments(points, directions, radius, color, depth):
    """Separate the main cords into tapering bundles of fine ivory fibres."""
    thread(points, radius*.76, color, 12 if depth == 2 else 7)
    for k in range(4 if depth == 2 else 1):
        path = []
        phase = k*2.4 + points[0].x*9
        for i, (p, normal) in enumerate(zip(points, directions)):
            t = i/(len(points)-1)
            tangent = points[min(i+1, len(points)-1)]-points[max(0, i-1)]
            across = normal.cross(tangent).normalized()
            angle = phase+2.8*t+.55*sin(15*t+phase)
            spread = .76+.24*sin(19*t+phase)+.11*cos(41*t)
            width = radius*spread*(1-.69*t)*min(1, 12*t, 12*(1-t))
            path.append(p + (across*cos(angle)*1.65+normal*sin(angle))*width)
        thread(path, radius*(.25-.036*k), color*(.88+.073*k), 6)


def mycelium():
    h.materials["peat"] = h.surface("Humus", .84, 21, .91, 1.3)
    h.materials["hyphae"] = h.surface("Mycelium", .53, 36, .36, 1, .05)
    rng = Random(1715)
    soil(rng)

    def grow(origin, heading, length, radius, depth, junction=None):
        # Walk on a sphere, then drape the branching network over the same clod.
        count = max(9, round(length*37))
        directions = [origin]
        phase = rng.random()*tau
        for i in range(count):
            d = directions[-1]
            side = d.cross(heading).normalized()
            drift = .09*sin(i*.32+phase)
            heading = (side.cross(d)+side*(drift+rng.uniform(-.2, .2))).normalized()
            directions.append((d+heading*(length/count)).normalized())
        points = [earth(d)[0]+d*(radius*.68) for d in directions]
        # Bridge deep pits. Fine filaments fade back into the soil.
        for _ in range(5):
            points[1:-1] = [blend(p, (a+b)*.5, .58) for a,p,b in zip(points, points[1:], points[2:])]
        if junction is None:
            junction = points[0] - origin*(2*radius)
        for i in range(5):
            points[i] = blend(junction, points[i], (i/5)**.7)
        color = tint(rng.choice(["ffecc9", "ffefcf", "f5d9b2"]))
        if depth:
            filaments(points, directions, radius, color, depth)
        else:
            thread(points, radius*.72, color, 5)
        if depth:
            for i in range(3, count-2, rng.randint(5, 7)):
                d = directions[i]
                ahead = (directions[i+1]-d).normalized()
                sign = rng.choice([-1, 1])
                turn = ahead + d.cross(ahead)*sign*rng.uniform(.49, 2.4)
                grow(d, turn, rng.uniform(.22, .46)*length, radius*rng.uniform(.31, .50), depth-1,
                     points[i])

    for i in range(10):
        a = tau*i/10+rng.uniform(-.24, .24)
        d = (radial(a)-Z*rng.uniform(.48, 1.08)).normalized()
        grow(d, Z+radial(a+pi/2)*rng.uniform(-.71, .71),
             rng.uniform(1.95, 2.88), rng.uniform(.028, .055), 2)
    # Shorter, lateral strands join the upright cords around the base.
    for i in range(7):
        a = tau*i/7
        d = (radial(a)-Z*rng.uniform(.27, .67)).normalized()
        grow(d, radial(a+pi/2)+Z*.24, rng.uniform(.96, 1.48), rng.uniform(.014, .024), 1)
    return h.brush.finish("item_mycelium")


def positions(mesh):
    points = np.empty((len(mesh.vertices), 3), np.float32)
    mesh.vertices.foreach_get("co", points.ravel())
    return points


def place(scene, item, spec, mesh):
    """Keep original object-space material coordinates. Size at the centered root."""
    group = bpy.data.collections.new(item)
    scene.collection.children.link(group)
    root = bpy.data.objects.new(item, None)
    group.objects.link(root)
    root.empty_display_size = .035
    root["model_id"] = spec["model_id"]
    obj = bpy.data.objects.new(mesh.name, mesh)
    group.objects.link(obj)
    obj.parent = root
    if item == "berry":
        obj.rotation_euler = (.77, -.35, -.65)
    points = positions(mesh) @ np.array(obj.rotation_euler.to_matrix()).T
    lo, hi = points.min(axis=0), points.max(axis=0)
    size = 2*spec["radius_m"]/max(hi-lo)
    obj.scale = (size,)*3
    obj.location = -V(hi+lo)*(.5*size)
    root.location = ((ITEMS.index(item)-2)*.325, 0, .5*(hi[2]-lo[2])*size)
    group.instance_offset = root.location.copy()
    group.asset_mark()
    group.asset_data.description = spec["label"] + " / " + spec["model_id"] + " / source"
    mesh.color_attributes.active_color = mesh.color_attributes["Pigment"]


def camera_at(scene, focus, width, angle):
    cam = scene.camera
    cam.data.ortho_scale = width
    cam.location = focus + V((0, -3*cos(angle), 3*sin(angle)))
    cam.rotation_euler = (pi/2-angle, 0, 0)


def studio(scene):
    rig = h.studio(scene)
    suns = {
        "Honey": ((-.82, .63, -.78), 6.1, .12, (1, .78, .54)),
        "Edge": ((-.69, -1, -.42), 12, .19, (1, .76, .47)),
        "Sky": ((.72, .71, -.81), 1.96, .38, (.58, .77, 1)),
    }
    for obj in rig.objects:
        if obj.type == "MESH":
            obj.location.z = -.0001
            tree = obj.active_material.node_tree
            shader = next(n for n in tree.nodes if n.type == "BSDF_PRINCIPLED")
            shader.inputs["Base Color"].default_value = (.625, .57, .583, 1)
        if obj.type == "LIGHT":
            direction, power, angle, color = suns[obj.name.split()[-1]]
            obj.data.energy, obj.data.angle, obj.data.color = power, angle, color
            obj.rotation_euler = V(direction).to_track_quat("-Z", "Y").to_euler()
    camera_at(scene, Z*.121, 1.69, .295)
    scene.view_settings.view_transform = "Khronos PBR Neutral"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = -1.31
    scene.render.resolution_x, scene.render.resolution_y = 2400, 580
    scene.render.filepath = "//pickups_"
    scene.cycles.samples = 48


def build():
    scene = bpy.data.scenes.new("Harvest • Pickups")
    with bpy.data.libraries.load(str(SOURCE)) as (_, target):
        target.meshes = list(EXTRACT)
    meshes = dict(zip(EXTRACT, target.meshes))
    h.brush, h.materials = h.Brush(), {}
    for item in ITEMS:
        spec = CATALOG[item]
        binding = spec["model_id"]
        if binding in EXTRACT:
            mesh = meshes[binding]
        elif binding == "item_seed":
            mesh = seeds(item == "chia_seed")
        else:
            assert binding == "item_mycelium"
            mesh = mycelium()
        print(item, mesh.name, len(mesh.vertices), flush=True)
        place(scene, item, spec, mesh)
    studio(scene)
    scene.view_layers[0].update()
    return scene


def prepare(scene):
    for obj in bpy.data.collections["Harvest • lighting"].objects:
        obj.hide_set(True)
    for area in bpy.context.screen.areas:
        if area.type == "VIEW_3D":
            view = area.spaces.active
            view.camera = scene.camera
            view.region_3d.view_distance = 1.8
            view.region_3d.view_location = Z*.12
            view.region_3d.view_perspective = "CAMERA"
            view.region_3d.view_camera_zoom = 12
            view.overlay.show_overlays = False
            view.shading.color_type = "VERTEX"
            view.shading.show_cavity = True
            view.clip_start = .001


def check_contacts(item, xyz, faces):
    """A grain must rest on the ground or touch an earlier grain in this pile."""
    count = KERNELS[item]
    shells = xyz.reshape(count, -1, 3)
    # Blender may split matching quads along different diagonals after shaping.
    groups = faces.reshape(count, -1, 3)
    previous = []
    for i, (shell, group) in enumerate(zip(shells, groups)):
        indices = group-i*len(shell)
        assert indices.min() >= 0 and indices.max() < len(shell), (item, i)
        tree = BVHTree.FromPolygons(shell.tolist(), indices.tolist(), all_triangles=True)
        assert abs(shell[:, 2].min()) < 1e-5 or any(tree.overlap(t) for t in previous), (item, i)
        previous.append(tree)


def audit():
    deps = bpy.context.evaluated_depsgraph_get()
    counts = {}
    with bpy.data.libraries.load(str(SOURCE)) as (_, reference):
        reference.meshes = list(EXTRACT)
    originals = dict(zip(EXTRACT, reference.meshes))
    for item in ITEMS:
        obj, = [o for o in bpy.data.collections[item].objects if o.type == "MESH"]
        mesh = obj.evaluated_get(deps).data
        faces = triangles(mesh)
        xyz = positions(mesh)
        binding = CATALOG[item]["model_id"]
        assert obj.parent["model_id"] == binding
        if item in KERNELS:
            check_contacts(item, xyz, faces)
        if binding in originals:
            source = originals[binding]
            assert np.array_equal(xyz, positions(source))
            assert np.array_equal(faces, triangles(source))
        points = xyz @ np.array(obj.matrix_local.to_3x3()).T + np.array(obj.location)
        lo, hi = points.min(axis=0), points.max(axis=0)
        assert np.allclose(lo, -hi, atol=1e-6), item
        assert abs(lo[2]+obj.parent.location.z) < 1e-6, item
        assert abs(max(hi-lo)-2*CATALOG[item]["radius_m"]) < 1e-6, item
        counts[item] = dict(model_id=binding, triangles=len(faces),
                            dimensions_m=(hi-lo).astype(float).round(5).tolist())
        print(item, counts[item], flush=True)
    (OUT/"counts.json").write_text(json.dumps(counts, indent=2)+"\n")


def preview(scene):
    def render(label):
        scene.render.filepath = str(OUT/(label+".png"))
        bpy.ops.render.render(write_still=True)

    render("pickups")
    for item in ITEMS:
        bpy.data.objects[item].rotation_euler.z = 1.42
    camera_at(scene, Z*.121, 1.69, .59)
    render("side")
    scene.render.resolution_x = scene.render.resolution_y = 1024
    for item in ITEMS:
        for other in ITEMS:
            bpy.data.collections[other].hide_render = other != item
        root = bpy.data.objects[item]
        root.rotation_euler.z = 0
        camera_at(scene, root.location, 2.62*CATALOG[item]["radius_m"], .36)
        render(item)


def pickup_specs(folder):
    # Blender only needs four scalar properties of the main Resource.
    specs = {}
    for path in folder.rglob("*.tres"):
        row = {}
        for line in path.read_text(encoding="utf-8").partition("[resource]\n")[2].splitlines():
            key, _, value = line.partition(" = ")
            if key in {"id", "label", "model_id", "radius_m"}:
                row[key] = json.loads(value)
        if row.get("id") in ITEMS:
            if row["id"] in specs:
                raise ValueError(f"Duplicate pickup in {path}")
            specs[row["id"]] = row
    return specs


if __name__ == "__main__":
    assert bpy.app.background, "Use a separate background process"
    CATALOG = pickup_specs(HERE.parents[1] / "data/items")
    OUT.mkdir(parents=True, exist_ok=True)
    bpy.data.libraries.write(str(OUT/"stage.blend"), {build()}, compress=True)
    bpy.ops.wm.open_mainfile(filepath=str(OUT/"stage.blend"))
    prepare(bpy.context.scene)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(TARGET), compress=True)
    bpy.ops.wm.open_mainfile(filepath=str(TARGET))
    audit()
    if "--" in sys.argv and "preview" in sys.argv[sys.argv.index("--")+1:]:
        preview(bpy.context.scene)
