"""Build a review copy of the currently open rock slime source."""
import math
from pathlib import Path
import runpy

import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import numpy as np

ROUND = Path(r"D:\Slime\screenshots\rock_slime\reference_pass_01")
SOURCE = Path(r"D:\Slime\assets\models\source\rock_slime.blend")
RECIPE = Path(r"D:\Slime\assets\models\make_rock_slime.py")


def moss_amount(point):
    edge = 0.725 + 0.07 * point.x + 0.025 * point.z
    runners = (
        (-0.59, 0.61, 0.38, 8.0, 22.0),
        (-0.27, 0.63, 0.17, 20.0, 16.0),
        (0.08, 0.44, 0.14, 23.0, 14.0),
        (0.43, 0.25, 0.16, 13.0, 19.0),
        (-0.18, -0.56, 0.25, 19.0, 12.0),
        (0.50, -0.57, 0.32, 18.0, 14.0),
    )
    for x, z, depth, spread_x, spread_z in runners:
        dx, dz = point.x - x, point.z - z
        edge -= depth * math.exp(-spread_x * dx * dx - spread_z * dz * dz)
    edge += 0.083 * noise(point, 5.8) + 0.042 * noise(point, 26.0)
    return smoothstep(0.36, 0.59, point.y - edge + 0.48)


def rebuild_crown(stone, recipe):
    planes = recipe["carve_planes"]()
    boulder = recipe["boulder"]
    directions = [Vector((0, -1, 0))]
    for row in range(1, 128):
        latitude = -math.pi / 2 + math.pi * row / 128
        radius = math.cos(latitude)
        for col in range(200):
            longitude = -math.pi + math.tau * col / 200
            directions.append(Vector((
                math.sin(longitude) * radius, math.sin(latitude),
                math.cos(longitude) * radius,
            )))
    directions.append(Vector((0, 1, 0)))
    points, colors = zip(*(boulder(direction, planes, paint=True) for direction in directions))
    assert len(points) == len(stone.data.vertices)
    tolerance = max(
        (vertex.co - Vector(recipe["blender"](point))).length
        for vertex, point in zip(stone.data.vertices, points)
    )
    assert tolerance < 0.00001, f"Source mesh differs from its procedural recipe ({tolerance})"
    stone.data.color_attributes["Paint"].data.foreach_set(
        "color", np.asarray([(*color, 1.0) for color in colors], dtype=np.float32).ravel()
    )
    faces = [tuple(polygon.vertices) for polygon in stone.data.polygons]
    tree = BVHTree.FromPolygons(points, faces)
    crown = recipe["make_crown"](tree, planes)
    generated_materials = [obj.active_material for obj in crown]
    moss = bpy.data.objects["MossTufts"]
    old_mesh = moss.data
    moss.data = crown[0].data
    moss.data.materials[0] = old_mesh.materials[0]
    for obj in crown:
        mesh = obj.data
        bpy.data.objects.remove(obj, do_unlink=True)
        if not mesh.users:
            bpy.data.meshes.remove(mesh)
    for material in generated_materials:
        if not material.users:
            bpy.data.materials.remove(material)
    bpy.data.meshes.remove(old_mesh)
    moss.data.name = "MossTufts"


def detail_stone(stone, rgb):
    tree = stone.active_material.node_tree
    nodes, links = tree.nodes, tree.links
    shader = next(node for node in nodes if node.type == "BSDF_PRINCIPLED")
    paint = shader.inputs["Base Color"].links[0].from_socket
    grain = next(node for node in nodes if node.type == "TEX_IMAGE" and node.label == "Stone color")
    normal = next(node for node in nodes if node.type == "NORMAL_MAP")
    normal.inputs["Strength"].default_value = 0.62

    def node(kind, label, position):
        result = nodes.new(kind)
        result.label = label
        result.location = position
        return result

    coords = node("ShaderNodeTexCoord", "Rock local coordinates", (-1120, -470))
    distortion = node("ShaderNodeTexNoise", "Vein edge weathering", (-920, -340))
    distortion.inputs["Scale"].default_value = 14.0
    distortion.inputs["Detail"].default_value = 2.0
    links.new(coords.outputs["Object"], distortion.inputs["Vector"])
    offset = node("ShaderNodeVectorMath", "Small surface displacement", (-720, -390))
    offset.operation = "SCALE"
    offset.inputs["Scale"].default_value = 0.044
    links.new(distortion.outputs["Color"], offset.inputs[0])
    shifted = node("ShaderNodeVectorMath", "Distorted sample position", (-520, -305))
    shifted.operation = "ADD"
    links.new(coords.outputs["Object"], shifted.inputs[0])
    links.new(offset.outputs["Vector"], shifted.inputs[1])
    seams = node("ShaderNodeTexVoronoi", "Fine mineral cells", (-320, -300))
    seams.feature = "DISTANCE_TO_EDGE"
    seams.inputs["Scale"].default_value = 3.9
    links.new(shifted.outputs["Vector"], seams.inputs["Vector"])

    def remap(label, source, values, position):
        mapping = node("ShaderNodeMapRange", label, position)
        mapping.interpolation_type = "SMOOTHSTEP"
        for key, value in zip(("From Min", "From Max", "To Min", "To Max"), values):
            mapping.inputs[key].default_value = value
        links.new(source, mapping.inputs["Value"])
        return mapping.outputs["Result"]

    width = remap("Narrow weathered edges", seams.outputs["Distance"],
                  (0.004, 0.037, 1.0, 0.0), (-110, -360))
    gaps = remap("Gaps between mineral deposits", distortion.outputs["Fac"],
                 (0.44, 0.65, 0.0, 0.75), (-510, -655))
    mask = node("ShaderNodeMath", "Broken mineral veins", (90, -370))
    mask.operation = "MULTIPLY"
    links.new(width, mask.inputs[0])
    links.new(gaps, mask.inputs[1])
    vein = node("ShaderNodeMixRGB", "Warm mineral inlay", (300, 260))
    links.new(mask.outputs[0], vein.inputs[0])
    links.new(paint, vein.inputs[1])
    vein.inputs[2].default_value = (*rgb("b49a80"), 1.0)
    links.new(vein.outputs["Color"], shader.inputs["Base Color"])
    roughness = remap("Weathered stone roughness", grain.outputs["Color"],
                      (0.59, 1.0, 0.66, 0.38), (300, -10))
    links.new(roughness, shader.inputs["Roughness"])
    shader.location = (530, 230)
    next(node for node in nodes if node.type == "OUTPUT_MATERIAL").location = (870, 230)


assert Path(bpy.data.filepath) == SOURCE, bpy.data.filepath
recipe = runpy.run_path(str(RECIPE))
noise, smoothstep = recipe["rough_noise"], recipe["smoothstep"]
recipe["boulder"].__globals__["moss_amount"] = moss_amount
stone = bpy.data.objects["StoneBody"]
rebuild_crown(stone, recipe)
detail_stone(stone, recipe["rgb"])

# The review file carries the stone maps and opens independently of the repo.
bpy.ops.file.pack_all()
bpy.context.scene.render.filepath = "//render.png"
bpy.context.view_layer.update()
preferences = bpy.context.preferences.filepaths
save_version = preferences.save_version
try:
    preferences.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(ROUND / "rock_slime_candidate.blend"))
finally:
    preferences.save_version = save_version
print("CANDIDATE_SAVED", bpy.data.filepath, len(stone.data.vertices), len(bpy.data.objects["MossTufts"].data.vertices))
