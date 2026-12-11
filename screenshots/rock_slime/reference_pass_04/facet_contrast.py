"""Temper tonal contrast on five of the existing shallow cuts."""
import hashlib
import json
import math
from pathlib import Path
import runpy

import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import numpy as np

ROOT = Path(r"D:\Slime\screenshots\rock_slime\reference_pass_04")
PRIOR = ROOT.parent / "reference_pass_03"
TOOLS = runpy.run_path(str(PRIOR / "reshape.py"))
BASELINE = PRIOR / "rock_slime_shallow_facets.blend"
OUTPUT = ROOT / "rock_slime_facet_contrast.blend"
DETAILS = json.loads((PRIOR / "facets" / "adjustments.json").read_text(encoding="utf-8"))
TARGETS = (
    (0, "side", 0.18, -0.025),
    (9, "side", -0.16, 0.042),
    (12, "back", -0.17, 0.035),
    (13, "back", 0.17, -0.028),
    (23, "back", 0.13, -0.020),
)


def geometry_digest():
    key = hashlib.sha256()
    meshes = sorted((obj for obj in bpy.context.scene.objects if obj.type == "MESH"), key=lambda obj: obj.name)
    for obj in meshes:
        key.update(obj.name.encode())
        key.update(TOOLS["points_of"](obj.data).tobytes())
        matrix = np.asarray(obj.matrix_world, dtype=np.float32)
        key.update(matrix.tobytes())
    return key.hexdigest()


def match_facets(mesh):
    points = TOOLS["points_of"](mesh).astype(np.float64)
    tri = np.asarray(TOOLS["triangles_of"](mesh))
    corners = points[tri]
    centers = corners.mean(axis=1)
    cross = np.cross(corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0])
    area = np.linalg.norm(cross, axis=1)
    normal = cross / np.maximum(area[:, None], 1e-10)
    normals_reversed = np.einsum("ij,ij->i", normal, centers) < 0
    normal[normals_reversed] *= -1
    result = []
    for key, view, value, roughness in TARGETS:
        previous = DETAILS["facet_details"][key]
        location = np.asarray(previous["center"])
        distance = np.linalg.norm(centers - location, axis=1)
        radius = max(previous["breadth_m"], previous["height_m"]) * 0.57 + 0.048
        nearby = np.flatnonzero((distance < radius) & (area > 1e-7))
        probes = nearby[np.argsort(distance[nearby])[:110]]
        best, best_score = None, 0.0
        for probe in probes:
            candidate_normal = normal[probe]
            delta = corners[nearby] - centers[probe]
            coplanar = (np.max(abs(delta @ candidate_normal), axis=1) < 0.0008)
            coplanar &= (normal[nearby] @ candidate_normal) > math.cos(math.radians(2))
            faces = nearby[coplanar]
            score = float(area[faces].sum() / (1 + 9 * distance[probe]))
            if score > best_score:
                best, best_score = faces, score
        assert best is not None and len(best) >= 12, (key, best_score)
        core = np.unique(tri[best])
        assert len(core) >= 14
        # Only the first ring beside each matching plane participates in its transition.
        faces_with_core = np.isin(tri, core).any(axis=1)
        edge = np.setdiff1d(np.unique(tri[faces_with_core]), core)
        edge = edge[(points[edge, 2] > -0.40) & (points[edge, 2] < 0.64)]
        mask = np.zeros(len(points), dtype=np.float32)
        mask[edge], mask[core] = 0.27, 1.0
        result.append({"prior_facet": key, "view": view, "base_value_change": value,
                       "roughness_shift": roughness, "core": core, "mask": mask,
                       "core_vertices": len(core), "transition_vertices": len(edge)})
    return points, tri, result


def assign_attribute(mesh, name, values):
    attribute = mesh.attributes.new(name, "FLOAT", "POINT")
    attribute.data.foreach_set("value", values)
    mesh.update()


def material_controls(material):
    tree = material.node_tree
    shader = TOOLS["HELPERS"]["principled"](material)
    stone_color = shader.inputs["Base Color"].links[0].from_socket
    stone_roughness = shader.inputs["Roughness"].links[0].from_socket

    def attribute(name, label, position):
        node = tree.nodes.new("ShaderNodeAttribute")
        node.attribute_name, node.label, node.location = name, label, position
        return node.outputs["Fac"]

    tone = attribute("FacetTone", "Value of selected shallow facets", (770, -590))
    mix = tree.nodes.new("ShaderNodeMixRGB")
    mix.label, mix.location = "Local facet value", (1110, 510)
    mix.blend_type = "MULTIPLY"
    mix.inputs[0].default_value = 1
    tree.links.new(stone_color, mix.inputs[1])
    tree.links.new(tone, mix.inputs[2])
    tree.links.new(mix.outputs[0], shader.inputs["Base Color"])

    offset = attribute("FacetRoughnessOffset", "Roughness of selected shallow facets", (770, -820))
    add = tree.nodes.new("ShaderNodeMath")
    add.label, add.location = "Local facet roughness", (1110, -45)
    add.operation, add.use_clamp = "ADD", True
    tree.links.new(stone_roughness, add.inputs[0])
    tree.links.new(offset, add.inputs[1])
    tree.links.new(add.outputs[0], shader.inputs["Roughness"])
    shader.location = (1350, 445)
    next(node for node in tree.nodes if node.type == "OUTPUT_MATERIAL").location = (1670, 445)


def save():
    preferences = bpy.context.preferences.filepaths
    previous = preferences.save_version
    try:
        preferences.save_version = 0
        bpy.ops.wm.save_as_mainfile(filepath=str(OUTPUT))
    finally:
        preferences.save_version = previous


def render_samples(scene, points, triangles, patches):
    camera = scene.camera
    camera_pose = camera.matrix_world.copy()
    tree = BVHTree.FromPolygons([Vector(p) for p in points], triangles.tolist(), all_triangles=True)
    reports = []
    try:
        for name, yaw in (("side", 58), ("back", 180)):
            angle = math.radians(yaw)
            camera.location = (math.sin(angle) * 5.5, -math.cos(angle) * 5.5, 0.97)
            TOOLS["RECIPE"]["aim"](camera, (0, 0, 0.03))
            bpy.context.view_layer.update()
            direction = camera.matrix_world.to_quaternion() @ Vector((0, 0, 1))
            frames = []
            for directory in (PRIOR / "facets", ROOT / "after"):
                img = bpy.data.images.load(str(directory / (name + ".png")), check_existing=False)
                try:
                    width, height = img.size
                    pixels = np.empty(width * height * 4, dtype=np.float32)
                    img.pixels.foreach_get(pixels)
                    frames.append(pixels.reshape(height, width, 4)[..., :3])
                finally:
                    bpy.data.images.remove(img)
            for patch in patches:
                if patch["view"] != name:
                    continue
                pixels = set()
                for coordinate in points[patch["core"]]:
                    p = Vector(coordinate)
                    hit, _, _, _ = tree.ray_cast(p + 4 * direction, -direction, 4.02)
                    if hit is None or (hit - p).length > 0.007:
                        continue
                    xy = world_to_camera_view(scene, camera, p)
                    x, y = int(xy.x * width), int(xy.y * height)
                    if 0 <= x < width and 0 <= y < height:
                        pixels.add((x, y))
                assert len(pixels) >= 10, (patch["prior_facet"], len(pixels))
                x, y = np.asarray(sorted(pixels)).T
                colors = np.array([0.2126, 0.7152, 0.0722])
                means = [float((frame[y, x] @ colors).mean()) for frame in frames]
                reports.append({
                    **{key: value for key, value in patch.items() if key not in {"core", "mask"}},
                    "sample_pixels": len(pixels),
                    "mean_pixel_luma_before": round(means[0], 4),
                    "mean_pixel_luma_after": round(means[1], 4),
                })
    finally:
        camera.matrix_world = camera_pose
        bpy.context.view_layer.update()
    return reports


def run():
    assert Path(bpy.data.filepath) == BASELINE, bpy.data.filepath
    scene = bpy.context.scene
    before = geometry_digest()
    stone = bpy.data.objects["StoneBody"]
    points, triangles, patches = match_facets(stone.data)
    tone = np.ones(len(points), dtype=np.float32)
    roughness = np.zeros(len(points), dtype=np.float32)
    for patch in patches:
        tone += patch["mask"] * patch["base_value_change"]
        roughness += patch["mask"] * patch["roughness_shift"]
    assert not np.any(((tone != 1.0) | (roughness != 0)) & (points[:, 2] <= -0.40))
    assign_attribute(stone.data, "FacetTone", tone)
    assign_attribute(stone.data, "FacetRoughnessOffset", roughness)
    material_controls(stone.active_material)
    assert geometry_digest() == before
    save()
    TOOLS["HELPERS"]["capture_stage"](ROOT / "after")
    compare = json.loads((ROOT / "after" / "metrics.json").read_text(encoding="utf-8"))
    original = json.loads((PRIOR / "facets" / "metrics.json").read_text(encoding="utf-8"))
    assert compare == original, (compare, original)
    assert geometry_digest() == before
    report = {
        "baseline": BASELINE.name, "candidate": OUTPUT.name,
        "identical_mesh_position_and_transform_sha256": before,
        "same_camera_view_projections": compare,
        "tinted_vertices": int(np.count_nonzero(tone != 1.0)),
        "facets": render_samples(scene, points, triangles, patches),
    }
    (ROOT / "review_metrics.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
    print(json.dumps(report, indent=2))
