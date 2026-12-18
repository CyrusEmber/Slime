"""Shape the assembled Hero1 hood and mantle in millimetres."""
import bpy
import numpy as np
from mathutils.bvhtree import BVHTree


def bell(distance, radius):
    return np.exp(-(distance / radius)**2)


def fade(value):
    amount = np.clip(value, 0, 1)
    return amount**2 * (3 - 2 * amount)


def shape_hood(points):
    lateral, depth, height = points.T
    side = np.tanh(lateral / 28)
    back = fade((depth + 64) / 86)
    fold_line = depth + .65 * (height - 1050) - 4 * side
    pleat = (6 * bell(fold_line - 33, 13) - 7 * bell(fold_line - 16, 9)
             + 4 * bell(fold_line + 4, 11) - 4 * bell(fold_line + 19, 8))
    pleat *= bell(height - 1070, 45) * fade((depth + 72) / 38) * fade((height - 1018) / 35)
    slope = abs(lateral) - 33 - .43 * (1082 - height) + 3 * side
    drape = (8 * bell(slope - 12, 13) - 8 * bell(slope, 10)) * bell(height - 1050, 51)
    pinch = height - 1018 - .19 * abs(lateral) - 3 * side
    roll = 3 * bell(pinch - 8, 12) - 4 * bell(pinch + 5, 10)
    seam = .9 * bell(abs(lateral) - 3, 2.1) - 1.1 * bell(lateral, 1.7)
    spread = 7 * bell(height - 1032, 17) * back
    return points + np.column_stack((
        side * (pleat + spread - 3 * back * bell(height - 1074, 34)),
        back * (.68 * drape + roll + seam * fade((1151 - height) / 24)),
        back * bell(height - 1026, 34) * (3 * side - 6 * bell(lateral, 24)),
    ))


def shape_nape(points):
    lateral, depth, height = points.T
    rise = np.repeat(np.linspace(0, 1, 65), 192)
    rear = fade((depth - 48) / 52) * fade((rise - .05) / .23)
    middle = bell(rise - .44, .2)
    upper = bell(rise - .78, .17)
    pinch = bell(lateral - 35 + 33 * (rise - .5), 23)
    pull = bell(lateral + 44 - 20 * rise, 26)
    seam = 1.6 * bell(abs(lateral) - 3, 2) - 1.9 * bell(lateral, 1.6)
    lift = 8 * pinch * middle - 6 * pull * middle - 9 * upper * bell(lateral, 35)
    lift += 5 * np.tanh(lateral / 36) * np.sin(np.pi * rise)
    tuck = 6 * middle * pull - 8 * upper * pinch - 7 * upper * bell(lateral, 29)
    return points + np.column_stack((np.zeros_like(rear), rear * (tuck + seam), rear * lift))


def intersects(obj):
    bpy.context.view_layer.update()
    graph = bpy.context.evaluated_depsgraph_get()
    tree = BVHTree.FromObject(obj, graph)
    faces = obj.evaluated_get(graph).data.polygons
    hits = [first for first, second in tree.overlap(tree)
            if first < second and set(faces[first].vertices).isdisjoint(faces[second].vertices)]
    if hits:
        centers = np.array([faces[index].center for index in hits]) * 1000
        print(len(hits), centers.min(0).round(), centers.max(0).round(), flush=True)
    return bool(hits)


def fit(hood, mantle):
    smooth = hood.modifiers.new('Drape resolution', 'SUBSURF')
    hood.modifiers.move(len(hood.modifiers) - 1, 0)
    bpy.context.view_layer.objects.active = hood
    bpy.ops.object.modifier_apply(modifier=smooth.name)
    hood.modifiers[0].thickness_clamp = .85
    hood.modifiers[0].use_thickness_angle_clamp = True
    lining = hood.vertex_groups.new(name='Crown taper')
    for vertex in hood.data.vertices:
        lining.add([vertex.index], float(fade((1.154 - vertex.co.z) / .016)), 'REPLACE')
    hood.modifiers[0].vertex_group = lining.name
    hood.modifiers[0].thickness_vertex_group = .14
    hood.data.materials[0] = bpy.data.materials['Cape | Oxblood wool']
    hood.data.polygons.foreach_set('use_smooth', np.ones(len(hood.data.polygons), bool))
    for obj, deform in [(hood, shape_hood), (mantle, shape_nape)]:
        points = np.array([vertex.co[:] for vertex in obj.data.vertices]) * 1000
        shaped = deform(points)
        assert np.allclose(shaped[points[:, 1] < -81], points[points[:, 1] < -81])
        anchor = points.copy()
        if obj == hood:
            crown = np.maximum(0, (points[:, 2] - 1080) / 79)
            peak = 81 * crown**2.12 * fade((points[:, 1] + 81) / 68)
            anchor[:, 1] += peak
            shaped[:, 1] += peak
        for factor in (1, .9, .8, .7, .6, .5, .4):
            result = anchor + factor * (shaped - anchor)
            obj.data.vertices.foreach_set('co', (.001 * result).astype('f').ravel())
            obj.data.update()
            if not intersects(obj):
                print(obj.name, 'fold strength', factor, flush=True)
                break
        else:
            raise ValueError(f'Self intersection in {obj.name}')
        obj['evidence'] = [*obj.get('evidence', []), 'cloth_v3/cape/back/76a8a1e3e12fe57ea930',
                           'cloth_v3/cape/left/d042bd3a30e14591387b', 'cloth_v3/cape/front/1bcc3c8b1408e84f9982',
                           'hero1_helmet_v1/GLB-sections', 'hero1_helmet_v1/V5-crops',
                           'hero1_helmet_v1/Anchors', '20261218-001753-hero1-hood-nape/v1',
                           '20261218-003433-hero1-hood-profile/v1']
