"""Make the rock silhouette rounder and add shallow geometric facets."""
import json
import math
from pathlib import Path
import random
import runpy

import bpy
from mathutils import Vector, geometry
from mathutils.bvhtree import BVHTree
import numpy as np

ROOT = Path(r"D:\Slime\screenshots\rock_slime\reference_pass_03")
PRIOR = ROOT.parent / "reference_pass_02"
HELPERS = runpy.run_path(str(PRIOR / "rounds.py"))
RECIPE = HELPERS["RECIPE"]
BASELINE = PRIOR / "rock_slime_final.blend"
ROUNDED = ROOT / "rock_slime_rounded.blend"
CANDIDATE = ROOT / "rock_slime_shallow_facets.blend"


def points_of(mesh):
    data = np.empty(len(mesh.vertices) * 3, dtype=np.float32)
    mesh.vertices.foreach_get("co", data)
    return data.reshape(-1, 3)


def triangles_of(mesh):
    mesh.calc_loop_triangles()
    return [tuple(tri.vertices) for tri in mesh.loop_triangles]


def move_surface(stone, base, altered):
    triangles = triangles_of(stone.data)
    start = [Vector(p) for p in base]
    end = [Vector(p) for p in altered]
    tree = BVHTree.FromPolygons(start, triangles, all_triangles=True)
    for name in HELPERS["MODEL_PARTS"]:
        attached = bpy.data.objects[name]
        assert attached.matrix_world.is_identity, name
        for vertex in attached.data.vertices:
            anchor, _, face, _ = tree.find_nearest(vertex.co)
            i, j, k = triangles[face]
            mapped = geometry.barycentric_transform(
                anchor, start[i], start[j], start[k], end[i], end[j], end[k]
            )
            vertex.co += mapped - anchor
        attached.data.update()
    stone.data.vertices.foreach_set("co", altered.ravel())
    stone.data.update()
    bpy.data.objects["StudioGround"].location.z += float(altered[:, 2].min() - base[:, 2].min())
    bpy.context.view_layer.update()


def anchored_lower_curve(stone, base):
    master = np.asarray(
        [RECIPE["blender"](RECIPE["boulder"](direction, [])) for direction in HELPERS["sphere_grid"]()],
        dtype=np.float32,
    )
    assert len(master) == len(base) == 25402
    x, y, z = base.T
    face = smooth(0.38, 0.62, -y) * (1 - smooth(0.42, 0.73, abs(x)))
    face *= 1 - smooth(0.23, 0.54, abs(z - 0.16))
    blend = (0.62 * (1 - face))[:, None]
    shaped = base + (master - base) * blend
    floor = float(base[:, 2].min())
    radius = np.hypot(shaped[:, 0] - 0.022, shaped[:, 1] / 0.91)
    from_floor = np.maximum(shaped[:, 2] - floor, 0.0)
    lift = 0.066 * smooth(0.34, 0.82, radius) * (1 - smooth(0.01, 0.30, from_floor))
    shaped[:, 2] += lift
    shaped[:, 2] += floor - shaped[:, 2].min()
    assert abs(float(shaped[:, 2].min()) - floor) < 0.001
    return shaped.astype(np.float32), {
        "lowest_point_m": floor,
        "max_sole_rounding_lift_m": float(lift.max()),
        "max_total_surface_shift_m": float(np.linalg.norm(shaped - base, axis=1).max()),
    }


def smooth(lo, hi, value):
    t = np.clip((value - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


def smooth_grid(points):
    """Average only to compute cutting normals on the low-frequency envelope."""
    ring = points[1:-1].reshape(127, 200, 3).copy()
    for _ in range(8):
        south = np.concatenate((np.tile(points[0], (1, 200, 1)), ring[:-1]))
        north = np.concatenate((ring[1:], np.tile(points[-1], (1, 200, 1))))
        ring = 0.50 * ring + 0.125 * (
            south + north + np.roll(ring, 1, axis=1) + np.roll(ring, -1, axis=1)
        )
    return np.concatenate((points[:1], ring.reshape(-1, 3), points[-1:]))


def generate_cuts(stone, base):
    guide = BVHTree.FromPolygons(
        [Vector(p) for p in smooth_grid(base)], triangles_of(stone.data), all_triangles=True
    )
    rng = random.Random(9061)
    floor = float(base[:, 2].min())
    x, y, z = base.T
    socket_distance = np.full(len(base), np.inf, dtype=np.float32)
    for cx, cz, w, h in RECIPE["EYES"]:
        socket_distance = np.minimum(socket_distance, np.hypot((x - cx) / w, (z - cz) / h))
    protected = ((y < -0.56) & (socket_distance < 1.27)) | (z < floor + 0.16)
    usable = []
    altered = base.copy()
    for count, latitude, phase in ((13, 0.38, 0.29), (14, 0.00, 0.57), (12, -0.33, 0.13)):
        for index in range(count):
            angle = math.tau * (index + phase + rng.uniform(-0.18, 0.18)) / count
            up = latitude + rng.uniform(-0.125, 0.11)
            direction = Vector((math.cos(angle), math.sin(angle), up)).normalized()
            hit, normal, face, _ = guide.ray_cast(direction * 3, -direction)
            if hit is None:
                continue
            if normal.dot(direction) < 0:
                normal.negate()
            vector = np.asarray(normal, dtype=np.float32)
            if any(float(previous @ vector) > 0.988 for previous, _, _ in usable):
                continue
            height = altered @ vector
            depth = rng.uniform(0.0095, 0.0250)
            boundary = float(height.max()) - depth
            positive = np.maximum(height - boundary, 0)
            if (positive[protected] > 0.0005).any():
                continue
            bevel = rng.uniform(0.0045, 0.0095)
            shave = np.where(positive > bevel, positive - bevel * 0.5, positive**2 / (2 * bevel))
            core = shave >= 0.003
            if int(core.sum()) < 12:
                continue
            center = altered[core].mean(axis=0)
            if np.linalg.norm(center - np.asarray(hit)) > 0.42:
                continue
            altered -= shave[:, None] * vector
            usable.append((vector, boundary + bevel * 0.5, {
                "center": center.tolist(),
                "nominal_depth_m": depth,
                "max_cut_m": float(shave.max()),
                "vertices_cut_3mm_or_more": int(core.sum()),
            }))
    readable = []
    for vector, surface, item in usable:
        delta = altered - np.asarray(item["center"], dtype=np.float32)
        near = np.linalg.norm(delta, axis=1) < 0.38
        planar = near & (abs(altered @ vector - surface) < 0.0005)
        if int(planar.sum()) < 6:
            continue
        tangent = Vector(vector).cross(Vector((0, 0, 1))).normalized()
        across = tangent.cross(Vector(vector)).normalized()
        item["planar_vertices"] = int(planar.sum())
        item["breadth_m"] = float(np.ptp(delta[planar] @ np.asarray(tangent)))
        item["height_m"] = float(np.ptp(delta[planar] @ np.asarray(across)))
        readable.append(item)
    assert len(readable) >= 20, len(readable)
    assert np.allclose(altered[:, 2].min(), base[:, 2].min(), atol=0.001)
    return altered, {"verified_shallow_facets": len(readable),
                     "max_cut_m": float(np.linalg.norm(altered - base, axis=1).max()),
                     "facet_details": readable}


def save(filepath):
    prefs = bpy.context.preferences.filepaths
    versions = prefs.save_version
    try:
        prefs.save_version = 0
        bpy.ops.wm.save_as_mainfile(filepath=str(filepath))
    finally:
        prefs.save_version = versions


def capture(stage):
    directory = ROOT / stage
    directory.mkdir(parents=True, exist_ok=True)
    HELPERS["capture_stage"](directory)


def capture_clay():
    assert Path(bpy.data.filepath) == CANDIDATE
    stone = bpy.data.objects["StoneBody"]
    mesh = stone.data
    existing_materials = set(bpy.data.materials)
    with bpy.data.libraries.load(str(BASELINE), link=False) as (source, target):
        assert "StoneBody" in source.meshes
        target.meshes = ["StoneBody"]
    older = target.meshes[0]
    studio = bpy.context.view_layer
    original_override = studio.material_override
    visibility = {bpy.data.objects[name]: bpy.data.objects[name].hide_render
                  for name in HELPERS["MODEL_PARTS"]}
    clay, shader = RECIPE["material"]("Geometry review clay", (0.24, 0.24, 0.24), 0.60)
    shader.inputs["Specular IOR Level"].default_value = 0.24
    try:
        for part in visibility:
            part.hide_render = True
        studio.material_override = clay
        stone.data = older
        capture("clay_before")
        stone.data = mesh
        capture("clay_after")
    finally:
        stone.data = mesh
        studio.material_override = original_override
        for part, hidden in visibility.items():
            part.hide_render = hidden
        bpy.data.meshes.remove(older)
        for mat in set(bpy.data.materials) - existing_materials:
            if not mat.users:
                bpy.data.materials.remove(mat)
        bpy.context.view_layer.update()
    print("CLAY_REVIEW_CAPTURED")


def run(round_name):
    expected, output, deform = {
        "rounded": (BASELINE, ROUNDED, anchored_lower_curve),
        "facets": (ROUNDED, CANDIDATE, generate_cuts),
    }[round_name]
    assert Path(bpy.data.filepath) == expected, bpy.data.filepath
    assert bpy.context.mode == "OBJECT"
    stone = bpy.data.objects["StoneBody"]
    base = points_of(stone.data)
    changed, metrics = deform(stone, base)
    move_surface(stone, base, changed)
    stage = ROOT / round_name
    stage.mkdir(exist_ok=True)
    save(output)
    (stage / "adjustments.json").write_text(json.dumps(metrics, indent=2), encoding="utf-8")
    capture(round_name)
    print("SAVED", output, {key: value for key, value in metrics.items() if key != "facet_details"})
