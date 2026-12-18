"""Build the Hero01 greave study from the pinned assembled model in background Blender."""
import hashlib
import json
from pathlib import Path
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree


def alloy(name, color, metal, roughness, grain):
    mat = bpy.data.materials.new('Greave | ' + name)
    mat.use_nodes = True
    mat.diffuse_color = (*color, 1)
    mat.metallic, mat.roughness = metal, roughness
    graph = mat.node_tree
    shader = graph.nodes['Principled BSDF']
    shader.inputs['Base Color'].default_value = mat.diffuse_color
    shader.inputs['Metallic'].default_value = metal
    shader.inputs['Roughness'].default_value = roughness
    if not grain:
        return mat

    def node(kind, label, location, **values):
        item = graph.nodes.new('ShaderNode' + kind)
        item.location, item.label = location, label
        for port, value in values.items():
            if isinstance(value, bpy.types.NodeSocket):
                graph.links.new(value, item.inputs[port])
            else:
                item.inputs[port].default_value = value
        return item

    position = node('TexCoord', 'Metres', (-1260, 220)).outputs['Object']
    mapping = node('Mapping', 'Draw direction', (-1050, -130), Vector=position,
                   Rotation=(.08, -.10, .12), Scale=(1, 1, .135))
    brushed = node('TexNoise', 'Drawn grain', (-805, -195), Vector=mapping.outputs[0],
                   Scale=1590, Detail=2.0, Roughness=.56, Distortion=.32).outputs['Fac']
    clouds = node('TexNoise', 'Temper', (-815, 275), Vector=position,
                  Scale=66, Detail=4.0, Roughness=.59).outputs['Fac']
    tone = node('ValToRGB', 'Oxide variation', (-530, 395), Fac=clouds)
    for stop, location, gain in zip(tone.color_ramp.elements, (.26, .74), (1 - grain, 1 + grain)):
        stop.position = location
        stop.color = (*[value * gain for value in color], 1)
    graph.links.new(tone.outputs[0], shader.inputs['Base Color'])
    polish = node('MixRGB', 'Brushing and wear', (-485, 60), Fac=.48, Color1=clouds, Color2=brushed)
    spread = node('MapRange', 'Satin response', (-235, 55), Value=polish.outputs[0])
    for port, value in [('From Min', .25), ('From Max', .75),
                        ('To Min', roughness - grain * .43), ('To Max', roughness + grain * .43)]:
        spread.inputs[port].default_value = value
    graph.links.new(spread.outputs[0], shader.inputs['Roughness'])
    grain_normal = node('Bump', 'Polish marks', (-456, -215), Strength=.26, Distance=.00012, Height=brushed)
    forging = node('Bump', 'Forged surface', (-220, -277), Strength=.32, Distance=.00042,
                   Height=clouds, Normal=grain_normal.outputs[0])
    graph.links.new(forging.outputs[0], shader.inputs['Normal'])
    return mat


def replace_mesh(obj, vertices, faces, slots, materials, sharp=()):
    mesh = bpy.data.meshes.new(obj.name + ' | relief')
    mesh.from_pydata(vertices, [], faces)
    assert not mesh.validate(), obj.name
    for material in materials:
        mesh.materials.append(material)
    for face, slot in zip(mesh.polygons, slots, strict=True):
        face.material_index = slot
        face.use_smooth = True
    for edge in mesh.edges:
        if tuple(sorted(edge.vertices)) in sharp:
            edge.use_edge_sharp = True
    mesh.update()
    obj.data = mesh


def make_spine(obj, grid, ring, materials):
    section = [(-1, -.18), (-.90, .16), (-.75, .55), (-.53, .78), (0, .90),
               (.53, .78), (.75, .55), (.90, .16), (1, -.18)]
    bands = [2, 1, 3, 1, 1, 3, 1, 2]
    count = len(section)
    vertices, faces, slots, creases = [], [], [], set()
    radial = np.array((0, -1 if ring == 0 else 1, 0))
    rows = [*range(2, 79), *range(81, 97)]
    for row_index, row in enumerate(rows):
        half = np.interp(row, [2, 22, 60, 88, 96], [1.75, 2.08, 1.86, 1.68, 1.97])
        if ring:
            half *= .85
        for across, height in section:
            direction = -1 if across < 0 else 1
            arc = grid[(ring + np.arange(5) * direction) % len(grid), row]
            widths = np.abs(arc[:, 0] - arc[0, 0])
            position = np.array([np.interp(abs(across) * half, widths, axis) for axis in arc.T])
            vertices.append((position + radial * height) / 1000)
        if not row_index:
            continue
        for index, slot in enumerate(bands):
            start = (row_index - 1) * count + index
            faces.append((start, start + count, start + count + 1, start + 1))
            slots.append(slot)
            if index in (1, 3, 5, 7):
                creases.add((start, start + count))
    for start, reverse in [(0, False), (len(vertices) - count, True)]:
        cap = tuple(range(start, start + count))
        faces.append(cap[::-1] if reverse else cap)
        slots.append(1)
    replace_mesh(obj, vertices, faces, slots, materials, creases)


def relief(group, materials):
    shell = group.objects['Greave.Shell.L']
    grid = np.array([vertex.co[:] for vertex in shell.data.vertices]).reshape(160, 159, 3) * 1000
    for obj in group.objects:
        assert obj.data.users == 1 and len(obj.data.materials) == 4
        for index, material in enumerate(materials[:4]):
            obj.data.materials[index] = material
        for material in materials[4:]:
            obj.data.materials.append(material)
        if obj == shell:
            for edge in obj.data.edges:
                first, second = edge.vertices
                if first % 159 == second % 159 == 98:
                    edge.use_edge_sharp = True
            for face in obj.data.polygons:
                if face.index % 159 == 98:
                    face.material_index = 3
        elif obj.name.endswith('midrib'):
            make_spine(obj, grid, 0 if obj.name.startswith('Shin') else 80, materials)
        else:
            obj.data.flip_normals()
            if 'diagonal' in obj.name:
                for edge in obj.data.edges:
                    first, second = edge.vertices
                    if first % 6 == second % 6 and first % 6 in (2, 3):
                        edge.use_edge_sharp = True
                for face in obj.data.polygons:
                    if face.index % 5 == 3:
                        face.material_index = 3
            elif obj.name.startswith('Palm') and 'vein' not in obj.name:
                for face in obj.data.polygons:
                    if face.material_index == 1:
                        face.material_index = 4
        obj.data.update()
    return grid


def inlay(group, grid, materials, attached):
    shell = group.objects['Greave.Shell.L']
    surface = BVHTree.FromPolygons([vertex.co * 1000 for vertex in shell.data.vertices],
                                   [face.vertices[:] for face in shell.data.polygons])
    paths = [
        ((295, 3.4), (284, 4.2), (275, 10.5), .55),
        ((265, 3.7), (258, 6.0), (246, 15.2), .47),
        ((293, 36.5), (278, 32), (259, 24), .54),
        ((276, 65), (265, 45), (238, 34.8), .61),
        ((268, 94), (252, 73), (235, 43), .48),
        ((258, 113), (245, 109), (221, 92), .50),
        ((228, 124), (214, 110), (201, 85), .47),
        ((205, 21), (221, 21), (240, 16), .36),
    ]
    if attached:
        paths = [
            ('Palm | heart', 'Shin | midrib', 308, 284, .50, .43),
            ('Palm | branch A', 'Palm | branch B', 296, 265, .66, .51),
            ('Palm | branch B', 'Shin | fork', 259, 233, .68, .48),
            ('Palm | branch B', 'Palm | branch A', 242, 214, .60, .46),
            ('Shin | edge', 'Shin | return', 261, 238, .59, .48),
            ('Shin | return', 'Shin | rear', 244, 211, .68, .52),
            ('Shin | rear', 'Shin | return', 223, 196, .45, .35),
        ]
    for sign, side in [(-1, 'Inner'), (1, 'Outer')]:
        vertices, faces, slots = [], [], []
        def spine(name, heights):
            central = name.endswith('midrib')
            obj = group.objects[name if central else name + '.' + side]
            count = 9 if central else 5
            ridge = np.array([vertex.co[:] for vertex in obj.data.vertices])[count // 2::count][::-1] * 1000
            assert ridge[0, 2] <= min(heights) and max(heights) <= ridge[-1, 2], name
            return np.array([np.interp(heights, ridge[:, 2], axis) for axis in ridge.T]).T

        for path in paths:
            samples = np.linspace(0, 1, 56)
            if attached:
                parent, neighbor, top, bottom, reach, width = path
                heights = np.linspace(top, bottom, len(samples))
                branch = spine(parent, heights)
                gap = spine(neighbor, heights) - branch
                guesses = branch + gap * (reach * (1 - samples[:, None]) ** 1.28)
            else:
                tip, handle, base, width = path
                curve = np.array([(1 - amount) ** 2 * np.array(tip) + 2 * amount * (1 - amount) * np.array(handle)
                                  + amount ** 2 * np.array(base) for amount in samples])
                guesses = []
                for height, angle in curve:
                    index = angle * sign * len(grid) / 360
                    column = int(np.floor(index))
                    fraction = index - column
                    arc = grid[column, :95] * (1 - fraction) + grid[column + 1, :95] * fraction
                    guesses.append([np.interp(height, arc[::-1, 2], values[::-1]) for values in arc.T])
            line, normals = [], []
            for guess in guesses:
                if attached:
                    axis = Vector((guess[0] - (141 - .103 * guess[2]), guess[1] - 17, 0)).normalized()
                    point, normal, _, _ = surface.ray_cast(Vector(guess) + axis * 12, -axis, 17)
                    assert point is not None and normal.dot(axis) > 0
                else:
                    point, normal, _, _ = surface.find_nearest(Vector(guess))
                line.append(point[:])
                normals.append(normal[:])
            for step, (point, normal, tangent) in enumerate(zip(line, normals, np.gradient(line, axis=0))):
                lateral = np.cross(normal, tangent)
                lateral /= np.linalg.norm(lateral)
                taper = .025 + .975 * np.sin(samples[step] * np.pi * .65)
                start = len(vertices)
                for offset, rise in [(-1, -.12), (-.65, .09), (0, .255), (.65, .09), (1, -.12)]:
                    position = point + taper * (lateral * width * offset + np.array(normal) * rise)
                    vertices.append(position / 1000)
                if step:
                    for index, slot in enumerate([2, 4, 1, 2]):
                        current = start + index
                        faces.append((current - 5, current, current + 1, current - 4))
                        slots.append(slot)
        sprig = bpy.data.objects.new('Palm | secondary.' + side, bpy.data.meshes.new('Sprig'))
        group.objects.link(sprig)
        sprig.parent = shell.parent
        replace_mesh(sprig, vertices, faces, slots, materials)
        if attached:
            tree = geometry(sprig)[0]
            for path_index, (parent, *_) in enumerate(paths):
                obj = group.objects[parent + '.' + side]
                hits = tree.overlap(geometry(obj)[0])
                assert any(face // 440 == path_index for face, _ in hits), (sprig.name, obj.name)


def surface_details(group, grid, materials):
    shell = group.objects['Greave.Shell.L']
    surface = BVHTree.FromPolygons([vertex.co * 1000 for vertex in shell.data.vertices],
                                   [face.vertices[:] for face in shell.data.polygons])
    vertices, faces, slots = [], [], []
    for ring in [15, 40, 64, 96, 120, 145]:
        center, normal, _, _ = surface.find_nearest(Vector(grid[ring, 91]))
        along = normal.orthogonal().normalized()
        other = normal.cross(along)
        for step, (radius, height, slot) in enumerate([(1.43, -.18, 2), (1.33, .13, 2), (1.13, .24, 1),
                                                       (.97, .47, 3), (.60, .67, 1), (.22, .72, 1)]):
            start = len(vertices)
            for index, angle in enumerate(np.arange(16) * np.pi / 8):
                radial = along * np.cos(angle) + other * np.sin(angle)
                vertices.append((center + normal * height + radial * radius) / 1000)
                if step:
                    current, following = start + index, start + (index + 1) % 16
                    faces.append((current - 16, following - 16, following, current))
                    slots.append(slot)
        faces.append(tuple(range(start, start + 16)))
        slots.append(1)

    random = np.random.default_rng(147)
    marks = []
    scratch, fleck = (5, 1) if len(materials) > 5 else (1, 3)
    for trial in range(380):
        ring = random.integers(4, 157)
        row = random.choice([*range(7, 75), *range(85, 90)])
        if abs(ring - 80) < 4:
            continue
        center, normal, _, _ = surface.find_nearest(Vector(grid[ring, row]))
        length = random.uniform(1.6, 8.3) if trial % 4 else random.uniform(8.3, 17)
        if any((point - center).length < (span + length) * .52 + 1.5 for point, span in marks):
            continue
        marks.append((center, length))
        bearing = random.choice([-1, 1]) * random.uniform(.3, .96)
        vertical = Vector((-.10, -.04, 1))
        tangent = (vertical - normal * normal.dot(vertical)).normalized()
        direction = tangent * np.cos(bearing) + normal.cross(tangent) * np.sin(bearing)
        side = normal.cross(direction)
        width = random.uniform(.105, .235)
        nick = random.choice([.2, .4, .6, .8])
        for step, fraction in enumerate(np.linspace(0, 1, 11)):
            point = center + direction * (length * (fraction - .5))
            point += side * (.014 * length * np.sin(fraction * np.pi) + random.uniform(-.04, .04))
            point, axis, _, _ = surface.find_nearest(point)
            cut = max(.04, np.sin(fraction * np.pi)) * width
            chip = abs(fraction - nick) < .06
            if chip:
                cut *= 2.25
            start = len(vertices)
            for offset, rise in [(-1, -.018), (-.52, .032), (.06, .075), (.7, .038), (1, -.018)]:
                vertices.append((point + side * (cut * offset) + axis * rise) / 1000)
            if step:
                for index, slot in enumerate([2, 2, fleck if chip else scratch, 2]):
                    current = start + index
                    faces.append((current - 5, current, current + 1, current - 4))
                    slots.append(slot)
    mesh = bpy.data.meshes.new('Pins')
    obj = bpy.data.objects.new('Greave | engraved wear and pins.L', mesh)
    group.objects.link(obj)
    obj.parent = shell.parent
    replace_mesh(obj, vertices, faces, slots, materials)
    return len(marks)


def geometry(obj):
    mesh = obj.data
    mesh.calc_loop_triangles()
    triangles = [tuple(face.vertices) for face in mesh.loop_triangles]
    assert min(face.area for face in mesh.loop_triangles) > 0, obj.name
    tree = BVHTree.FromPolygons([obj.matrix_world @ vertex.co for vertex in mesh.vertices],
                                triangles, all_triangles=True)
    return tree, triangles


def verify(side):
    group = bpy.data.collections['04 | Greave.' + side]
    neighbors = ['02 | Left knee' if side == 'L' else '02 | Right knee', '05 | Boot.' + side]
    adjacent = {obj.name: geometry(obj)[0] for name in neighbors for obj in bpy.data.collections[name].objects}
    count = 0
    for obj in group.objects:
        tree, triangles = geometry(obj)
        count += len(triangles)
        for name, other in adjacent.items():
            assert not tree.overlap(other), (obj.name, name)
        overlaps = [(first, second) for first, second in tree.overlap(tree)
                    if not set(triangles[first]).intersection(triangles[second])]
        assert not overlaps, (obj.name, len(overlaps), overlaps[:4])
    return count


def build(destination):
    if destination not in ('hero1_greave_v2', 'hero1_greave_v3', 'hero1_greave_v4', 'hero1_greave_v5'):
        raise ValueError(destination)
    work = Path(__file__).resolve().parents[1] / 'production/.local/hero1/build'
    assembly = work.parent / 'assembly/v1/model.blend'
    target = work / destination
    if (target / 'Hero01.blend').exists():
        raise FileExistsError(target)
    assert bpy.app.background
    bpy.ops.wm.open_mainfile(filepath=str(assembly), load_ui=False, use_scripts=False)
    left = bpy.data.collections['04 | Greave.L']
    right = bpy.data.collections['04 | Greave.R']
    assert len(left.objects) == len(right.objects) == 33
    steel = (.076, .057, .044), .87, .424, .265
    if destination == 'hero1_greave_v3':
        steel = (.144, .110, .086), .785, .432, .175
    elif destination in ('hero1_greave_v4', 'hero1_greave_v5'):
        steel = (.107, .082, .064), .795, .414, .157
    materials = [
        alloy('Burnished steel', *steel),
        alloy('Old gold', (.77, .374, .108), .89, .306, .153),
        alloy('Engraving', (.035, .018, .010), .58, .48, 0),
        alloy('Polished bevel', (.95, .609, .282), .92, .234, .048),
        alloy('Gold inlay', (.89, .417, .082), .84, .293, .112),
    ]
    if destination != 'hero1_greave_v2':
        materials.append(alloy('Weathered scratch', (.26, .158, .075), .80, .466, 0))
    shell = left.objects['Greave.Shell.L']
    original = [vertex.co[:] for vertex in shell.data.vertices]
    grid = relief(left, materials)
    marks = surface_details(left, grid, materials)
    if destination in ('hero1_greave_v4', 'hero1_greave_v5'):
        inlay(left, grid, materials, destination == 'hero1_greave_v5')
    reflection = Matrix.Diagonal((-1, 1, 1, 1))
    for obj in left.objects:
        name = obj.name.removesuffix('.L') + '.R'
        mirrored = right.objects.get(name)
        mesh = obj.data.copy()
        mesh.transform(reflection)
        mesh.flip_normals()
        mesh.update()
        if mirrored:
            mirrored.data = mesh
        else:
            mirrored = bpy.data.objects.new(name, mesh)
            right.objects.link(mirrored)
            mirrored.parent = shell.parent
    bpy.context.view_layer.update()
    assert all(vertex.co[:] == point for vertex, point in zip(shell.data.vertices, original, strict=True))
    counts = [verify(side) for side in ('L', 'R')]
    assert counts[0] == counts[1]
    bpy.data.orphans_purge(do_recursive=True)
    assert all(mat.users == len(left.objects) * 2 for mat in materials)
    checks = dict(assembly_sha256=hashlib.sha256(assembly.read_bytes()).hexdigest(),
                  triangles_each=counts[0], marks_each=marks, cuff_pins_each=6,
                  shell_displacement_mm=0, static_knee_boot_intersections=0, self_intersections=0)
    target.mkdir(exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(target / 'Hero01.blend'), compress=True)
    (target / 'checks.json').write_text(json.dumps(checks, indent=2))
    print(checks)


if __name__ == '__main__':
    build(sys.argv[-1])
