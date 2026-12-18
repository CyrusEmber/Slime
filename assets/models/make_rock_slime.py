"""Build the Blender source and three turntable renders of the Phase 1 rock slime."""

import argparse
import json
import math
from pathlib import Path
import random
import sys

import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.noise import noise
import numpy as np


MODELS = Path(__file__).resolve().parent
SOURCE = MODELS.parents[1] / "production/models/rock_slime"
ROCK_COLOR = SOURCE / "rock_slime_stone.png"
SOLE = -0.646
EYES = [(-0.284, 0.216, 0.104, 0.148), (0.282, 0.228, 0.100, 0.144)]
RNG = random.Random(285)
FACE_COLORS = (
    "6a5646", "7a6b60", "6b5748", "77675a", "7c716a", "978478", "82746a", "766e67",
    "6b594c", "756353", "6a584b", "80756e", "746c67", "8c7a6a", "837870", "9a8a7f", "7b7168",
)


def clamp(value, low=0.0, high=1.0):
    return min(max(value, low), high)


def smoothstep(lo, hi, value):
    t = clamp((value - lo) / (hi - lo))
    return t * t * (3 - 2 * t)


def rgb(hex_color):
    channels = [int(hex_color[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(v / 12.92 if v < 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in channels)


def blender(point):
    # Asset coordinates are X right, Y up, Z front, as in Godot.
    return (point[0], -point[2], point[1])


def rough_noise(point, scale, offset=(0.0, 0.0, 0.0)):
    return noise(Vector(point) * scale + Vector(offset), noise_basis="PERLIN_ORIGINAL")


def frame(normal):
    tangent = Vector((0, 1, 0)).cross(normal).normalized()
    if tangent.length_squared < 0.001:
        tangent = Vector((1, 0, 0))
    return tangent, normal.cross(tangent).normalized()


def material(name, color, roughness, *, painted=False):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1.0)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    if painted:
        tint = nodes.new("ShaderNodeVertexColor")
        tint.layer_name = "Paint"
        mat.node_tree.links.new(tint.outputs["Color"], bsdf.inputs["Base Color"])
    return mat, bsdf


def surface_map(name, pixels, *, data=True):
    height, width = pixels.shape[:2]
    image = bpy.data.images.new(name, width, height, alpha=True)
    image.colorspace_settings.name = "Non-Color" if data else "sRGB"
    rgba = np.ones((height, width, 4), dtype=np.float32)
    rgba[:, :, :3] = pixels
    image.pixels.foreach_set(rgba.ravel())
    image.update()
    image.file_format = "PNG"
    image.pack()
    return image


def rock_material():
    mat, bsdf = material("Weathered taupe stone", (1, 1, 1), 0.67, painted=True)
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    tint = next(node for node in nodes if node.type == "VERTEX_COLOR")
    albedo = bpy.data.images.load(str(ROCK_COLOR), check_existing=True)
    width, height = albedo.size
    color = np.zeros(width * height * 4, dtype=np.float32)
    albedo.pixels.foreach_get(color)
    values = color.reshape(height, width, 4)[:, :, :3].mean(axis=2)
    low, mid, high = np.percentile(values, (5, 50, 95))
    detail = (values - mid) / max(high - low, 0.001)
    micro = np.clip(0.88 + 0.26 * detail, 0.60, 1.0)
    microcolor = surface_map("Stone micro color", np.repeat(micro[..., None], 3, axis=2), data=False)
    texture = nodes.new("ShaderNodeTexImage")
    texture.label = "Stone color"
    texture.image = microcolor
    blend = nodes.new("ShaderNodeMixRGB")
    blend.blend_type = "MULTIPLY"
    blend.inputs[0].default_value = 1.0
    links.new(texture.outputs["Color"], blend.inputs[1])
    links.new(tint.outputs["Color"], blend.inputs[2])
    links.new(blend.outputs[0], bsdf.inputs["Base Color"])

    bpy.data.images.remove(albedo)
    left, right = np.roll(values, 1, 1), np.roll(values, -1, 1)
    down, up = np.roll(values, 1, 0), np.roll(values, -1, 0)
    gradients = np.stack(((left - right) * 3.8, (down - up) * 3.8, np.ones_like(values)), axis=-1)
    gradients /= np.linalg.norm(gradients, axis=-1, keepdims=True)
    normal_image = surface_map("Stone micro relief", gradients * 0.5 + 0.5)
    normal_texture = nodes.new("ShaderNodeTexImage")
    normal_texture.image = normal_image
    normal_map = nodes.new("ShaderNodeNormalMap")
    normal_map.inputs["Strength"].default_value = 0.90
    links.new(normal_texture.outputs["Color"], normal_map.inputs["Color"])
    links.new(normal_map.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def body_envelope(direction):
    x, y, z = direction
    point = Vector((x * (1.027 - 0.155 * y), y * 0.869 - 0.03, z * (1.004 - 0.092 * y)))
    point.x += 0.052 * (y + 0.21) + 0.025 * z
    point.z += 0.022 * x - 0.017 * y
    return point * (1.0 + 0.046 * rough_noise(direction, 2.05, (3, 0, 0)))


def carve_planes():
    # Depth and location are authored separately for each chipped area of the boulder.
    cuts = [
        (-0.77, -0.54, 0.69, 0.074), (-0.13, -0.68, 0.94, 0.061),
        (0.59, -0.63, 0.73, 0.079), (0.97, -0.31, 0.28, 0.055),
        (0.94, 0.30, 0.61, 0.071), (0.37, 0.57, 0.90, 0.067),
        (-0.61, 0.64, 0.76, 0.047), (-0.99, 0.08, 0.30, 0.060),
        (-0.72, -0.49, -0.64, 0.067), (0.05, -0.48, -1.0, 0.069),
        (0.65, -0.42, -0.88, 0.072), (0.93, 0.25, -0.68, 0.065),
        (-0.43, 0.21, -1.0, 0.060), (0.31, 0.63, -0.88, 0.048),
        (-0.55, 0.20, 0.99, 0.052), (0.18, 0.24, 1.0, 0.053),
        (-0.81, 0.57, -0.66, 0.053),
    ]
    planes = []
    for x, y, z, depth in cuts:
        direction = Vector((x, y, z)).normalized()
        normal = Vector((x / 1.06, y / 0.86, z / 0.96)).normalized()
        planes.append((normal, normal.dot(body_envelope(direction)) - depth))
    return planes


def boulder(direction, planes, *, paint=False):
    point = body_envelope(direction)
    nearest = 1.0
    next_nearest = 1.0
    face_index = -1
    for index, (normal, offset) in enumerate(planes):
        approach = point.dot(normal)
        if approach <= 0.15:
            continue
        boundary = (offset + 0.004 * rough_noise(point, 11.4, (0, index, 0))) / approach
        if boundary < nearest:
            next_nearest = nearest
            nearest, face_index = boundary, index
        elif boundary < next_nearest:
            next_nearest = boundary
    joint = next_nearest - nearest
    bevel = max(0.020 - joint, 0.0) / 0.020
    cut = 1.0 - nearest
    point *= nearest - 0.005 * bevel * bevel
    point += direction * (0.008 * rough_noise(point, 9.6) + 0.003 * rough_noise(point, 44.0))
    deposits = smoothstep(-0.31, 0.49, rough_noise(point, 13.1, (face_index, 0, 8)))
    mineral = (1.0 - smoothstep(0.004, 0.016, joint)) * deposits if face_index >= 0 else 0.0
    point += direction * (0.0028 * mineral)
    bevel = max(0.114 - abs(point.y - SOLE), 0.0) / 0.114
    point.y = max(point.y, SOLE) + 0.0285 * bevel * bevel
    point.y += 0.021 * smoothstep(SOLE + 0.087, SOLE, point.y) * (point.x**2 + point.z**2)
    if point.z > 0.40:
        for x, y, width, height in EYES:
            aperture = math.hypot((point.x - x) / width, (point.y - y) / height)
            point.z -= 0.147 * (1.0 - smoothstep(0.61, 1.10, aperture))
    return (point, rock_paint(point, face_index, cut, mineral)) if paint else point


def moss_amount(point):
    edge = 0.58 + 0.12 * point.x + 0.06 * point.z
    for x, z, shape, depth in ((-0.57, 0.59, 6.4, 0.25), (0.34, -0.55, 8.3, 0.17), (-0.45, -0.49, 11.0, 0.15)):
        edge -= depth * math.exp(-shape * ((point.x - x)**2 + (point.z - z)**2))
    edge += 0.065 * rough_noise(point, 5.0) + 0.035 * rough_noise(point, 24.0)
    patches = smoothstep(0.32, 0.60, point.y - edge + 0.48)
    return patches


def rock_paint(point, face_index, cut, mineral):
    p = point
    weathered = 1.0 + 0.25 * rough_noise(p, 2.7, (2, 8, 1)) + 0.13 * rough_noise(p, 11.0)
    band = smoothstep(-0.66, -0.37, p.y + 0.22 * rough_noise(p, 3.2, (5, 2, 7)))
    color = Vector(rgb("786457")).lerp(Vector(rgb("8d7d70")), band)
    if face_index >= 0:
        color = color.lerp(Vector(rgb(FACE_COLORS[face_index])), smoothstep(0.001, 0.025, cut))
    color = color.lerp(Vector(rgb("ccb198")), mineral * 0.86) * weathered
    color = color.lerp(Vector(rgb("655f2a")), 0.87 * moss_amount(p))
    if p.z > 0.50:
        for sign in (-1, 1):
            cheek_x = (p.x - sign * 0.493) / 0.117
            cheek_y = (p.y - 0.020 - sign * 0.028 * cheek_x) / 0.050
            flush = 1.0 - smoothstep(0.62, 1.13, math.hypot(cheek_x, cheek_y))
            color = color.lerp(Vector(rgb("d69580")), flush * (0.94 + 0.06 * rough_noise(p, 46.0)))
    return tuple(clamp(c) for c in color)


class MeshBatch:
    def __init__(self):
        self.points = []
        self.faces = []
        self.colors = []

    def add(self, points, faces, colors):
        start = len(self.points)
        self.points.extend(points)
        self.faces.extend(tuple(start + index for index in face) for face in faces)
        self.colors.extend(colors)

    def object(self, name, mat, *, uvs=None):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([blender(p) for p in self.points], [], self.faces)
        mesh.update()
        colors = mesh.color_attributes.new(name="Paint", type="FLOAT_COLOR", domain="POINT")
        colors.data.foreach_set("color", np.array([(*c, 1.0) for c in self.colors], dtype=np.float32).ravel())
        if uvs:
            texcoords = mesh.uv_layers.new(name="UVMap")
            for polygon in mesh.polygons:
                loops = polygon.loop_indices
                params = [uvs[mesh.loops[index].vertex_index] for index in loops]
                crossing = max(p[0] for p in params) - min(p[0] for p in params) > 0.5
                for index, (u, v) in zip(loops, params):
                    texcoords.data[index].uv = ((u + int(crossing and u < 0.5)) * 2.0, v)
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
        mesh.materials.append(mat)
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        return obj


def make_body(mat):
    batch = MeshBatch()
    uvs = [(0.5, 0.0)]
    columns, rows = 200, 128
    planes = carve_planes()
    samples = [boulder(Vector((0, -1, 0)), planes, paint=True)]
    for row in range(1, rows):
        latitude = -math.pi / 2 + math.pi * row / rows
        radius = math.cos(latitude)
        for col in range(columns):
            longitude = -math.pi + math.tau * col / columns
            direction = Vector((math.sin(longitude) * radius, math.sin(latitude), math.cos(longitude) * radius))
            samples.append(boulder(direction, planes, paint=True))
            uvs.append((col / columns, row / rows))
    samples.append(boulder(Vector((0, 1, 0)), planes, paint=True))
    points, colors = zip(*samples)
    uvs.append((0.5, 1.0))
    faces = []
    for col in range(columns):
        following = (col + 1) % columns
        faces.append((0, following + 1, col + 1))
        for row in range(rows - 2):
            first = 1 + row * columns
            faces.append((first + col, first + following, first + columns + following, first + columns + col))
        last = 1 + (rows - 2) * columns
        faces.append((last + col, last + following, len(points) - 1))
    batch.add(points, faces, colors)
    obj = batch.object("StoneBody", mat, uvs=uvs)
    obj["rock_facets"] = json.dumps([(*normal, offset) for normal, offset in planes])
    return obj, BVHTree.FromPolygons(points, faces), planes


def ellipsoid(batch, center, axes, color, sides=8):
    u, v, w = axes
    ring = [u * math.cos(math.tau * i / sides) + v * math.sin(math.tau * i / sides) for i in range(sides)]
    points = [center + direction for direction in ring] + [center + w, center - w]
    faces = [(sides, i, (i + 1) % sides) for i in range(sides)]
    faces += [(sides + 1, (i + 1) % sides, i) for i in range(sides)]
    batch.add(points, faces, [color] * len(points))


def make_eyes(tree):
    lens = MeshBatch()
    glints = MeshBatch()
    eye_colors = (Vector(rgb("100b09")), Vector(rgb("482e22")))
    for cx, cy, width, height in EYES:
        def surface_z(x, y):
            hit, _, _, _ = tree.ray_cast(Vector((x, y, 2.0)), Vector((0, 0, -1)))
            return hit.z

        left, right = surface_z(cx - width * 1.22, cy), surface_z(cx + width * 1.22, cy)
        bottom, top = surface_z(cx, cy - height * 1.17), surface_z(cx, cy + height * 1.17)
        depth = (left + right + bottom + top) * 0.25 + 0.035
        tilt_x, tilt_y = (right - left) / 2.44, (top - bottom) / 2.34

        def lens_position(u, v):
            dome = 0.024 * (1.0 - clamp((u * u + v * v) / (0.94**2)))
            return Vector((cx + width * u, cy + height * v, depth + tilt_x * u + tilt_y * v - 0.095 + dome))

        rings, sides = 12, 52
        points = [lens_position(0, 0)]
        colors = [tuple(eye_colors[0])]
        faces = []
        for ring in range(1, rings + 1):
            for side in range(sides):
                angle = math.tau * side / sides
                u = 0.96 * ring / rings * math.cos(angle)
                v = 0.96 * ring / rings * math.sin(angle)
                points.append(lens_position(u, v))
                colors.append(tuple(eye_colors[0].lerp(eye_colors[1], 0.78 * (1 - smoothstep(-0.82, 0.15, v)))))
        for side in range(sides):
            next_side = (side + 1) % sides
            faces.append((0, side + 1, next_side + 1))
            for ring in range(rings - 1):
                i = 1 + ring * sides
                faces.append((i + side, i + sides + side, i + sides + next_side, i + next_side))
        lens.add(points, faces, colors)
        glint = lens_position(-0.20, 0.40)
        glint.z += 0.005
        ellipsoid(glints, glint, (Vector((0.025, 0, 0)), Vector((0, 0.031, 0)), Vector((0, 0, 0.012))),
                  rgb("fff2d8"), sides=14)
    lens_mat, obsidian = material("Polished obsidian", rgb("130e0c"), 0.35, painted=True)
    obsidian.inputs["Specular IOR Level"].default_value = 0.19
    glint_mat, shader = material("Eye catchlight", rgb("fff2d8"), 0.43)
    shader.inputs["Emission Color"].default_value = (*rgb("fff1d6"), 1.0)
    shader.inputs["Emission Strength"].default_value = 0.64
    return [lens.object("RecessedEyes", lens_mat), glints.object("EyeCatchlights", glint_mat)]


def swept_leaf(batch, origin, long, across, up, length, width, lift, thickness, colors):
    samples = 8
    points, faces, paint = [], [], []
    for row in range(samples + 1):
        t = row / samples
        taper = max(0.045, math.sin(math.pi * t) ** 0.55 * (0.66 + 0.66 * t))
        for column in (-1.0, -0.52, 0.0, 0.52, 1.0):
            cup = (lift * (0.35 * t + 0.71 * t * t + 0.50 * column * column * taper)
                   + width * 0.14 * (1.0 - abs(column)) * taper)
            points.append(origin + long * (length * t) + across * (width * taper * column) + up * cup)
            paint.append(tuple(Vector(colors[0]).lerp(Vector(colors[1]), 0.22 + 0.77 * t)))
    for row in range(samples):
        for col in range(4):
            i = row * 5 + col
            faces.append((i, i + 5, i + 6, i + 1))
    # Match winding to the outward normal, including when the leaf is tilted.
    if long.cross(across).dot(up) < 0:
        faces = [tuple(reversed(face)) for face in faces]
    count = len(points)
    underside = [point - up * (thickness * (0.30 + 0.70 * math.sin(math.pi * (i // 5) / samples)))
                 for i, point in enumerate(points)]
    bottom_faces = [tuple(count + i for i in reversed(face)) for face in faces]
    outline = list(range(5)) + [row * 5 + 4 for row in range(1, samples + 1)]
    outline += [samples * 5 + col for col in range(3, -1, -1)] + [row * 5 for row in range(samples - 1, 0, -1)]
    sides = [(a, a + count, b + count, b) for a, b in zip(outline, outline[1:] + outline[:1])]
    batch.add(points + underside, faces + bottom_faces + sides, paint * 2)


def make_crown(tree, planes):
    moss, leaves, petals, centers = MeshBatch(), MeshBatch(), MeshBatch(), MeshBatch()
    greens = [rgb(s) for s in ("4b4a23", "5f6027", "6f6c2f", "7a7638", "8b8141", "9a8f49")]
    for _ in range(13400):
        y = RNG.uniform(0.38, 1.0)
        azimuth = RNG.uniform(-math.pi, math.pi)
        radius = math.sqrt(1.0 - y * y)
        direction = Vector((math.sin(azimuth) * radius, y, math.cos(azimuth) * radius))
        point = boulder(direction, planes)
        coverage = moss_amount(point)
        if RNG.random() > coverage**1.64 * 0.82:
            continue
        start = point + direction * 0.40
        hit, normal, _, _ = tree.ray_cast(start, -direction)
        if hit is None:
            continue
        u, v = frame(normal)
        angle = RNG.uniform(0, math.tau)
        tuft = (u * math.cos(angle) + v * math.sin(angle)).normalized()
        radius = RNG.uniform(0.004, 0.020) * (0.49 + coverage * 0.77)
        base = hit + normal * RNG.uniform(0.004, 0.014)
        ellipsoid(moss, base, (tuft * radius, normal.cross(tuft) * radius * 0.66, normal * radius * 0.58),
                  RNG.choice(greens), sides=5)
        if RNG.random() < 0.70:
            for stem in range(2):
                long = (tuft * (-1 if stem else 1) + normal * RNG.uniform(0.64, 1.25)).normalized()
                across = normal.cross(tuft).normalized()
                length = radius * RNG.uniform(1.1, 2.7)
                point = base + long * length
                moss.add([base - across * radius * 0.20, point, base + across * radius * 0.24],
                         [(0, 1, 2)], [greens[2], RNG.choice(greens[3:]), greens[1]])

    flower_sites = [
        ((-0.51, 0.71, 0.51), 0.180, -0.18),
        ((-0.245, 0.785, 0.56), 0.111, 0.39),
        ((0.351, 0.898, 0.24), 0.137, 0.20),
        ((0.25, 0.86, -0.47), 0.106, -0.11),
    ]
    for site, size, phase in flower_sites:
        direction = Vector(site).normalized()
        center, normal, _, _ = tree.ray_cast(boulder(direction, planes) + direction * 0.4, -direction)
        normal = normal.lerp(direction, 0.48).normalized()
        u, v = frame(normal)
        for index in range(5):
            angle = phase + math.tau * index / 5
            long = (u * math.cos(angle) + v * math.sin(angle)).normalized()
            across = normal.cross(long).normalized()
            swept_leaf(leaves, center + normal * 0.018 + long * size * 0.18, long, across, normal,
                       size * RNG.uniform(0.61, 0.94), size * 0.225, 0.016, 0.006,
                       (rgb("566337"), rgb("7f894d")))
            petal_top = center + normal * (0.035 + size * 0.12)
            swept_leaf(petals, petal_top + long * size * 0.04, long, across, normal,
                       size * RNG.uniform(0.76, 0.96), size * 0.275, size * 0.17, 0.013,
                       (rgb("daceb5"), rgb("f5ede2")))
        center += normal * (0.044 + size * 0.13)
        ellipsoid(centers, center, (u * size * 0.21, v * size * 0.21, normal * size * 0.104),
                  rgb("e4ae4d"), sides=12)
        for seed in range(18):
            angle = seed * 2.4
            distance = size * 0.192 * math.sqrt(seed / 18)
            spot = center + (u * math.cos(angle) + v * math.sin(angle)) * distance + normal * size * 0.082
            ellipsoid(centers, spot, (u * size * 0.034, v * size * 0.034, normal * size * 0.042),
                      RNG.choice([rgb("e8aa37"), rgb("f2c359"), rgb("d49837")]), sides=5)

    results = []
    for batch, name, tone in ((moss, "MossTufts", "777332"), (leaves, "CrownLeaves", "758146"),
                              (petals, "FlowerPetals", "eee4d6"), (centers, "FlowerCenters", "e4ae4d")):
        mat, _ = material(name, rgb(tone), 0.76, painted=True)
        results.append(batch.object(name, mat))
    return results


def aim(obj, target):
    obj.rotation_euler = (Vector(target) - obj.location).to_track_quat("-Z", "Y").to_euler()


def area_light(name, location, target, color, power, size):
    data = bpy.data.lights.new(name, "AREA")
    data.color = color
    data.energy = power
    data.shape = "DISK"
    data.size = size
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    obj.location = location
    aim(obj, target)


def studio(floor):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 24
    scene.cycles.use_denoising = True
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.compute_device_type = "OPTIX"
        prefs.refresh_devices()
        for device in prefs.devices:
            device.use = device.type == "OPTIX"
        if any(device.type == "OPTIX" for device in prefs.devices):
            scene.cycles.device = "GPU"
    except (AttributeError, TypeError, ValueError):
        pass
    scene.render.resolution_x = 800
    scene.render.resolution_y = 672
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "AgX"
    scene.world = bpy.data.worlds.new("Studio ambient")
    scene.world.use_nodes = True
    background = scene.world.node_tree.nodes.get("Background")
    background.inputs["Color"].default_value = (0.29, 0.27, 0.25, 1.0)
    background.inputs["Strength"].default_value = 0.56
    backdrop, _ = material("Warm studio ground", rgb("4a4035"), 0.95)
    bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, floor - 0.004))
    ground = bpy.context.object
    ground.name = "StudioGround"
    ground.data.materials.append(backdrop)
    area_light("Broad warm key", (3.6, -4.4, 5.5), (0, 0, 0), (1.0, 0.83, 0.66), 970, 2.3)
    area_light("Cool bounce", (-4.0, -3.3, 2.0), (0, 0, -0.1), (0.71, 0.80, 1.0), 225, 4.0)
    area_light("Warm rim", (2.3, 4.5, 4.6), (0, 0, 0.1), (1.0, 0.82, 0.61), 515, 2.2)
    data = bpy.data.cameras.new("ReviewCamera")
    camera = bpy.data.objects.new("ReviewCamera", data)
    bpy.context.collection.objects.link(camera)
    data.type = "ORTHO"
    data.ortho_scale = 2.75
    scene.camera = camera
    return scene, camera


def measure_silhouette(scene, camera, stone):
    bpy.context.view_layer.update()
    points = [world_to_camera_view(scene, camera, stone.matrix_world @ vertex.co) for vertex in stone.data.vertices]
    left, right = min(p.x for p in points), max(p.x for p in points)
    bottom, top = min(p.y for p in points), max(p.y for p in points)
    lower = [p.x for p in points if p.y <= bottom + (top - bottom) * 0.05]
    return {
        "aspect": (right - left) * scene.render.resolution_x / ((top - bottom) * scene.render.resolution_y),
        "sole_width_ratio": (max(lower) - min(lower)) / (right - left),
    }


def export_model(path):
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE / "model.blend"))
    bpy.ops.object.select_all(action="DESELECT")
    for obj in bpy.data.collections["Pure Rock Slime"].objects:
        obj.select_set(True)
    # glTF multiplies the image by the vertex colors. Blender previews that
    # multiplication with a Mix node, which the exporter does not need.
    mat = bpy.data.materials["Weathered taupe stone"]
    texture = next(node for node in mat.node_tree.nodes if node.label == "Stone color")
    shader = mat.node_tree.nodes.get("Principled BSDF")
    mat.node_tree.links.new(texture.outputs["Color"], shader.inputs["Base Color"])
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True, export_extras=True,
                             export_tangents=True, export_vertex_color="ACTIVE")


def main():
    args = argparse.ArgumentParser()
    action = args.add_mutually_exclusive_group(required=True)
    action.add_argument("--render", metavar="DIRECTORY", type=Path)
    action.add_argument("--export", metavar="FILE.GLB", type=Path)
    config = args.parse_args(sys.argv[sys.argv.index("--") + 1:])
    if config.export:
        export_model(config.export)
        return
    config.render.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    model = bpy.data.collections.new("Pure Rock Slime")
    bpy.context.scene.collection.children.link(model)
    stone, tree, planes = make_body(rock_material())
    characters = [stone, *make_eyes(tree), *make_crown(tree, planes)]
    for obj in characters:
        for collection in tuple(obj.users_collection):
            collection.objects.unlink(obj)
        model.objects.link(obj)
    floor = min(vertex.co.z for vertex in stone.data.vertices)
    scene, camera = studio(floor)
    silhouettes = {}
    for name, degrees in (("front", 0), ("side", 58), ("back", 180)):
        turn = math.radians(degrees)
        camera.location = (math.sin(turn) * 5.5, -math.cos(turn) * 5.5, 0.97)
        aim(camera, (0, 0, 0.03))
        scene.render.filepath = str(config.render / (name + ".png"))
        if name == "front":
            bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE / "model.blend"))
        silhouettes[name] = measure_silhouette(scene, camera, stone)
        bpy.ops.render.render(write_still=True)
    (config.render / "silhouettes.json").write_text(json.dumps(silhouettes, indent=2), encoding="utf-8")


if __name__ == "__main__":
    main()
