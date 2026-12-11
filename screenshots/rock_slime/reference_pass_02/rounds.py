"""Three cumulative Blender review passes over the saved rock slime candidate."""
import colorsys
import json
import math
from pathlib import Path
import runpy
import sys

import bpy
from mathutils import Vector, geometry
from mathutils.bvhtree import BVHTree
import numpy as np

ROOT = Path(r"D:\Slime\screenshots\rock_slime\reference_pass_02")
PREVIOUS = ROOT.parent / "reference_pass_01"
RECIPE = runpy.run_path(r"D:\Slime\assets\models\make_rock_slime.py")
MODEL_PARTS = ("RecessedEyes", "EyeCatchlights", "MossTufts", "CrownLeaves",
               "FlowerPetals", "FlowerCenters")
STAGES = ("rock_slime_stone.blend", "rock_slime_face.blend", "rock_slime_crown.blend", "rock_slime_final.blend")
VIEWS = ("02_stone", "03_face", "04_final", "05_final")
smooth = RECIPE["smoothstep"]
rgb = RECIPE["rgb"]


def principled(material):
    return next(node for node in material.node_tree.nodes if node.type == "BSDF_PRINCIPLED")


def read_colors(mesh):
    values = np.empty(len(mesh.vertices) * 4, dtype=np.float32)
    mesh.color_attributes["Paint"].data.foreach_get("color", values)
    return values.reshape(-1, 4)


def write_colors(mesh, colors):
    mesh.color_attributes["Paint"].data.foreach_set("color", colors.ravel())
    mesh.update()


def sphere_grid():
    yield Vector((0, -1, 0))
    for row in range(1, 128):
        latitude = -math.pi / 2 + math.pi * row / 128
        radius = math.cos(latitude)
        for col in range(200):
            longitude = -math.pi + math.tau * col / 200
            yield Vector((math.sin(longitude) * radius, math.sin(latitude),
                          math.cos(longitude) * radius))
    yield Vector((0, 1, 0))


def soften_stone():
    stone = bpy.data.objects["StoneBody"]
    mesh = stone.data
    before = [vertex.co.copy() for vertex in mesh.vertices]
    coarse = [Vector(RECIPE["blender"](RECIPE["boulder"](direction, [])))
              for direction in sphere_grid()]
    assert len(before) == len(coarse)
    after = []
    for old, rounder in zip(before, coarse):
        face = (1 - smooth(0.46, 0.88, abs(old.x))) * (1 - smooth(0.25, 0.53, abs(old.z - 0.20)))
        weight = 0.52 * (1 - face * smooth(0.39, 0.59, -old.y))
        shift = (rounder - old) * weight
        if shift.length > 0.065:
            shift.length = 0.065
        after.append(old + shift)
    mesh.calc_loop_triangles()
    triangles = [tuple(triangle.vertices) for triangle in mesh.loop_triangles]
    tree = BVHTree.FromPolygons(before, triangles, all_triangles=True)
    max_delta = max((b - a).length for a, b in zip(before, after))
    assert max_delta < 0.070
    old_sole = min(point.z for point in before)
    new_sole = min(point.z for point in after)
    assert abs(new_sole - old_sole) < 0.01

    for name in MODEL_PARTS:
        part = bpy.data.objects[name]
        assert part.matrix_world.is_identity, name
        for vertex in part.data.vertices:
            anchor, _, triangle_id, _ = tree.find_nearest(vertex.co)
            i, j, k = triangles[triangle_id]
            mapped = geometry.barycentric_transform(
                anchor, before[i], before[j], before[k], after[i], after[j], after[k]
            )
            vertex.co += mapped - anchor
        part.data.update()
    for vertex, point in zip(mesh.vertices, after):
        vertex.co = point
    mesh.update()
    bpy.data.objects["StudioGround"].location.z += new_sole - old_sole
    material = stone.active_material
    shader = principled(material)
    shader.inputs["Coat Weight"].default_value = 0.17
    shader.inputs["Coat Roughness"].default_value = 0.34
    normal = next(node for node in material.node_tree.nodes if node.type == "NORMAL_MAP")
    normal.inputs["Strength"].default_value = 0.49
    return {"max_surface_shift": max_delta, "sole_shift": new_sole - old_sole,
            "normal_strength": 0.49, "coat_weight": 0.17}


def shape_eyes(point):
    if point.y >= -0.57:
        return
    for center_x, center_z, width, height in RECIPE["EYES"]:
        dx, dz = point.x - center_x, point.z - center_z
        distance = math.hypot(dx / width, dz / height)
        weight = 1.0 - smooth(0.94, 1.75, distance)
        point.x -= dx * 0.022 * weight
        point.z -= dz * 0.105 * weight


def paint_cheeks(material):
    tree = material.node_tree
    shader = principled(material)
    stone_color = shader.inputs["Base Color"].links[0].from_socket
    coords = next(node for node in tree.nodes if node.type == "TEX_COORD")
    axes = tree.nodes.new("ShaderNodeSeparateXYZ")
    axes.label, axes.location = "Local face axes", (-1070, 410)
    tree.links.new(coords.outputs["Object"], axes.inputs[0])

    def math_node(operation, label, value, second, location):
        node = tree.nodes.new("ShaderNodeMath")
        node.operation, node.label, node.location = operation, label, location
        tree.links.new(value, node.inputs[0])
        if isinstance(second, (int, float)):
            node.inputs[1].default_value = second
        else:
            tree.links.new(second, node.inputs[1])
        return node.outputs[0]

    mirror = math_node("ABSOLUTE", "Mirror the cheeks", axes.outputs["X"], 0.0, (-900, 550))
    dx = math_node("SUBTRACT", "Cheek offset", mirror, 0.49, (-720, 550))
    tilt = math_node("MULTIPLY", "Tilt the stroke", dx, 0.23, (-550, 350))
    dz = math_node("SUBTRACT", "Cheek height", axes.outputs["Z"], 0.036, (-720, 170))
    slant = math_node("ADD", "Slanted height", dz, tilt, (-370, 250))
    uv = tree.nodes.new("ShaderNodeCombineXYZ")
    uv.label, uv.location = "Cheek position", (-190, 545)
    tree.links.new(dx, uv.inputs["X"])
    tree.links.new(slant, uv.inputs["Z"])
    aspect = tree.nodes.new("ShaderNodeVectorMath")
    aspect.label, aspect.location = "Cheek dimensions", (5, 545)
    aspect.operation = "MULTIPLY"
    aspect.inputs[1].default_value = (10.85, 0.0, 27.5)
    tree.links.new(uv.outputs[0], aspect.inputs[0])
    distance = tree.nodes.new("ShaderNodeVectorMath")
    distance.operation, distance.location = "LENGTH", (185, 545)
    tree.links.new(aspect.outputs[0], distance.inputs[0])
    edge = tree.nodes.new("ShaderNodeMapRange")
    edge.label, edge.location = "Soft edge of the salmon stroke", (360, 545)
    edge.interpolation_type = "SMOOTHSTEP"
    for key, value in (("From Min", 0.65), ("From Max", 1.0), ("To Min", 0.88), ("To Max", 0)):
        edge.inputs[key].default_value = value
    tree.links.new(distance.outputs["Value"], edge.inputs["Value"])
    front = math_node("LESS_THAN", "Front of the rock", axes.outputs["Y"], -0.52, (200, 830))
    mask = math_node("MULTIPLY", "Cheek coverage", edge.outputs[0], front, (555, 640))
    color = tree.nodes.new("ShaderNodeMixRGB")
    color.label, color.location = "Coral face paint", (730, 475)
    tree.links.new(mask, color.inputs[0])
    tree.links.new(stone_color, color.inputs[1])
    color.inputs[2].default_value = (*rgb("e58972"), 1)
    tree.links.new(color.outputs[0], shader.inputs["Base Color"])
    shader.location = (955, 355)
    next(node for node in tree.nodes if node.type == "OUTPUT_MATERIAL").location = (1270, 355)


def refine_face():
    stone = bpy.data.objects["StoneBody"]
    eyes = bpy.data.objects["RecessedEyes"]
    lights = bpy.data.objects["EyeCatchlights"]
    for vertex in stone.data.vertices:
        shape_eyes(vertex.co)
    stone.data.update()
    paint_cheeks(stone.active_material)

    for obj in (eyes, lights):
        for vertex in obj.data.vertices:
            shape_eyes(vertex.co)
        obj.data.update()
    for sign in (-1, 1):
        glint = [vertex for vertex in lights.data.vertices if vertex.co.x * sign > 0]
        center = sum((vertex.co.copy() for vertex in glint), Vector()) / len(glint)
        for vertex in glint:
            vertex.co.x = center.x + 1.40 * (vertex.co.x - center.x)
            vertex.co.z = center.z + 1.18 * (vertex.co.z - center.z)
            vertex.co.y -= 0.004
    lights.data.update()
    lens_colors = read_colors(eyes.data)
    lens_colors[:, :3] *= 0.80
    write_colors(eyes.data, lens_colors)
    principled(eyes.active_material).inputs["Specular IOR Level"].default_value = 0.13
    principled(lights.active_material).inputs["Emission Strength"].default_value = 1.18
    return {"eye_height_scale": 0.895, "glint_width_scale": 1.40,
            "glint_height_scale": 1.18, "cheek_half_width": 1.0 / 10.85}


def ground_moss():
    body = bpy.data.objects["StoneBody"].data
    moss = bpy.data.objects["MossTufts"].data
    body.calc_loop_triangles()
    tree = BVHTree.FromPolygons(
        [vertex.co.copy() for vertex in body.vertices],
        [tuple(triangle.vertices) for triangle in body.loop_triangles], all_triangles=True
    )
    for vertex in moss.vertices:
        hit, normal, _, _ = tree.find_nearest(vertex.co)
        lift = (vertex.co - hit).dot(normal)
        if lift > 0.006:
            vertex.co -= normal * (0.42 * (lift - 0.006))
    moss.update()
    moss_colors = read_colors(moss)
    for row in moss_colors:
        hue, saturation, value = colorsys.rgb_to_hsv(*row[:3])
        row[:3] = colorsys.hsv_to_rgb(hue, min(0.90, saturation * 1.19), value * 0.96)
    write_colors(moss, moss_colors)

    colors = read_colors(body)
    green = np.array(rgb("777032"))
    # The extensions taper below the present front and rear moss runners.
    runners = ((-0.52, -0.72, 0.42, 0.14, 0.13), (-0.31, -0.72, 0.50, 0.16, 0.08),
               (0.52, 0.62, 0.46, 0.14, 0.13), (-0.19, 0.70, 0.49, 0.15, 0.11))
    count = 0
    for vertex in body.vertices:
        point = vertex.co
        if point.z < 0.25:
            continue
        p = Vector((point.x, point.z, -point.y))
        noise_value = RECIPE["rough_noise"](p, 23)
        weight = 0.0
        for x, y, z, reach, width in runners:
            streak_x = point.x - x + (point.z - z) * (0.40 if x > 0 else -0.4)
            distance = (streak_x / width)**2 + ((point.y - y) / 0.31)**2 + ((point.z - z) / reach)**2
            weight = max(weight, (1 - smooth(0.24, 1.0, distance - 0.22 * noise_value)))
        if weight > 0.0:
            amount = 0.68 * weight
            colors[vertex.index, :3] = (1 - amount) * colors[vertex.index, :3] + amount * green
            count += 1
    write_colors(body, colors)
    return count


def warm_rig():
    scene = bpy.context.scene
    scene.world.node_tree.nodes.get("Background").inputs["Strength"].default_value = 0.38
    for name, energy, size in (("Broad warm key", 1080, 1.70),
                               ("Cool bounce", 177, 4.0),
                               ("Warm rim", 710, 1.53)):
        light = bpy.data.objects[name].data
        light.energy, light.size = energy, size
        if name != "Cool bounce":
            h, s, v = colorsys.rgb_to_hsv(*light.color)
            light.color = colorsys.hsv_to_rgb(h, s * 1.17, v)
    ground = principled(bpy.data.objects["StudioGround"].active_material)
    color = ground.inputs["Base Color"].default_value
    ground.inputs["Base Color"].default_value = tuple(component * 0.77 for component in color[:3]) + (1.0,)


def shape_crown_and_light():
    vertices = ground_moss()
    warm_rig()
    return {"moss_relief_scale": 0.58, "moss_runner_vertices": vertices,
            "world_strength": 0.38, "key_size": 1.70, "key_power": 1080}


def add_patina():
    material = bpy.data.objects["StoneBody"].active_material
    tree = material.node_tree
    shader = principled(material)
    seam = next(node for node in tree.nodes if node.label == "Fine mineral cells")
    cheek = next(node for node in tree.nodes if node.label == "Coral face paint")
    beneath = cheek.inputs[1].links[0].from_socket
    cells = tree.nodes.new("ShaderNodeTexVoronoi")
    cells.label, cells.location = "Natural variance between mineral plates", (-275, -1060)
    cells.inputs["Scale"].default_value = seam.inputs["Scale"].default_value
    tree.links.new(seam.inputs["Vector"].links[0].from_socket, cells.inputs["Vector"])
    value = tree.nodes.new("ShaderNodeMapRange")
    value.label, value.location = "Muted stone midtones", (-40, -1060)
    value.interpolation_type = "SMOOTHSTEP"
    for key, param in (("From Min", 0.18), ("From Max", 0.80), ("To Min", 0.68), ("To Max", 0.93)):
        value.inputs[key].default_value = param
    tree.links.new(cells.outputs["Color"], value.inputs["Value"])
    patina = tree.nodes.new("ShaderNodeMixRGB")
    patina.label, patina.location = "Stone patina", (525, -950)
    patina.blend_type = "MULTIPLY"
    patina.inputs[0].default_value = 1.0
    tree.links.new(beneath, patina.inputs[1])
    tree.links.new(value.outputs[0], patina.inputs[2])
    tree.links.new(patina.outputs[0], cheek.inputs[1])
    shader.inputs["Specular IOR Level"].default_value = 0.39
    shader.inputs["Coat Weight"].default_value = 0.13
    return {"patina_min_multiplier": 0.68, "patina_max_multiplier": 0.93,
            "stone_specular_ior_level": 0.39, "coat_weight": 0.13}


def save_stage(filename):
    preferences = bpy.context.preferences.filepaths
    original = preferences.save_version
    try:
        preferences.save_version = 0
        bpy.ops.wm.save_as_mainfile(filepath=str(ROOT / filename))
    finally:
        preferences.save_version = original


def capture_stage(output):
    scene = bpy.context.scene
    original = (scene.camera.matrix_world.copy(), scene.render.filepath, scene.cycles.device)
    argv = sys.argv
    try:
        sys.argv = ["render_review.py", "--", str(output)]
        runpy.run_path(str(PREVIOUS / "render_review.py"))
    finally:
        sys.argv = argv
        scene.camera.matrix_world, scene.render.filepath, scene.cycles.device = original
        bpy.context.view_layer.update()


def run_round(index):
    original = PREVIOUS / "rock_slime_candidate.blend" if index == 0 else ROOT / STAGES[index - 1]
    assert Path(bpy.data.filepath) == original, bpy.data.filepath
    detail = (soften_stone, refine_face, shape_crown_and_light, add_patina)[index]()
    bpy.context.view_layer.update()
    save_stage(STAGES[index])
    (ROOT / VIEWS[index]).mkdir(exist_ok=True)
    (ROOT / VIEWS[index] / "adjustments.json").write_text(json.dumps(detail, indent=2), encoding="utf-8")
    capture_stage(ROOT / VIEWS[index])
    print("REVIEWED", STAGES[index], json.dumps(detail))
