"""Run in an empty background Blender. See docs/design/world/procedural-models.md."""
import json
import math
from pathlib import Path
import sys

import bpy
import bmesh
from mathutils import Vector

VERSION = 1
PALETTE = {
    "wood": "754930", "beam": "4e3027", "oak": "a07046", "wood_tint": "99513c",
    "metal": "3b3942", "brass": "ce9246", "stone": "a69987", "glass": "82b7c1",
    "masonry": "bdad90", "tile": "884c39", "plaster": "dec499",
}
parts = {}
materials = {}


class Part:
    """Build a watertight member or a rigid assembly of closed members."""
    def __init__(self, name):
        self.name = name
        self.verts = []
        self.faces = []
        self.tags = []

    def solid(self, verts, faces, finish, detail=False):
        base = len(self.verts)
        self.verts.extend((x, -z, y) for x, y, z in verts)
        for face in faces:
            self.faces.append([base + i for i in face])
            self.tags.append((finish, int(detail)))

    def prism(self, pts, z, depth, finish, detail=False):
        # CCW outline in the facade plane. Front is +Z in game space.
        n = len(pts)
        verts = [(x, y, z + sign * depth / 2) for sign in (-1, 1) for x, y in pts]
        faces = [list(reversed(range(n))), list(range(n, 2*n))]
        faces += [(i, (i+1) % n, n+(i+1) % n, n+i) for i in range(n)]
        self.solid(verts, faces, finish, detail)

    def board(self, x, y, z, w, h, d, finish, detail=False, angle=0):
        a, b = math.cos(angle), math.sin(angle)
        pts = [(x + i*w*a/2 - j*h*b/2, y + i*w*b/2 + j*h*a/2)
               for i, j in [(-1, -1), (1, -1), (1, 1), (-1, 1)]]
        self.prism(pts, z, d, finish, detail)

    def turned(self, profile, count, finish, detail=False, angles=None):
        angles = angles or [i*math.tau/count for i in range(count)]
        if len(angles) != count:
            raise ValueError(f"{self.name}: perimeter does not close")
        verts = [(r*math.cos(a), y, r*math.sin(a)) for y, r in profile for a in angles]
        end = len(verts) - count
        faces = [list(range(count)), list(reversed(range(end, end+count)))]
        for k in range(0, end, count):
            for i in range(count):
                a, b = k+i, k+(i+1) % count
                faces.append((a, a+count, b+count, b))
        self.solid(verts, faces, finish, detail)

    def export(self):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.verts, [], self.faces)
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.collection.objects.link(obj)
        obj.location = (3 * (len(parts) % 6), 3 * (len(parts) // 6), 0)
        for mat in materials.values():
            mesh.materials.append(mat)
        layer = mesh.uv_layers.new(name="MaterialMetres")
        for edge in mesh.edges:
            edge.use_seam = True
            edge.use_edge_sharp = True
        for poly, (finish, detail) in zip(mesh.polygons, self.tags, strict=True):
            poly.material_index = list(materials).index(finish)
            p = [mesh.vertices[i].co for i in poly.vertices]
            edges = [b-a for a, b in zip(p, p[1:]+p[:1])]
            u = max(edges, key=lambda e: e.length).normalized()
            v = poly.normal.cross(u).normalized()
            for index, point in zip(poly.loop_indices, p):
                delta = point - p[0]
                layer.data[index].uv = (delta.dot(u), delta.dot(v))
        lod = mesh.attributes.new("near_detail", "INT", "FACE")
        for i, (_, near) in enumerate(self.tags):
            lod.data[i].value = near
        parts[self.name] = encode(mesh)


def encode(mesh):
    """Use the same checks for a generated part and a saved Blender draft."""
    if mesh.validate() or not mesh.polygons:
        raise ValueError(f"{mesh.name}: invalid topology")
    bm = bmesh.new()
    try:
        bm.from_mesh(mesh)
        if not all(e.is_manifold and e.is_contiguous for e in bm.edges) or bm.calc_volume(signed=True) <= 0:
            raise ValueError(f"{mesh.name}: open or reversed solid")
    finally:
        bm.free()
    if not all(edge.use_seam and edge.use_edge_sharp for edge in mesh.edges):
        raise ValueError(f"{mesh.name}: missing hard-edge seam")
    layer = mesh.uv_layers["MaterialMetres"]
    lod = mesh.attributes["near_detail"]
    mesh.calc_loop_triangles()
    faces = [[] for _ in mesh.polygons]
    seen = set()
    for tri in mesh.loop_triangles:
        p = [mesh.vertices[i].co for i in tri.vertices]
        uv = [layer.data[i].uv for i in tri.loops]
        key = tuple(sorted(tuple(point) for point in p))
        if key in seen or not math.isfinite(tri.area) or tri.area <= 0:
            raise ValueError(f"{mesh.name}: duplicate or degenerate triangle {tri.index}")
        seen.add(key)
        area = (uv[1] - uv[0]).cross(uv[2] - uv[0])
        if not math.isfinite(area) or area <= 0:
            raise ValueError(f"{mesh.name}: UV orientation at triangle {tri.index}")
        for i in range(3):
            if abs((uv[i] - uv[i-1]).length / (p[i] - p[i-1]).length - 1) > .001:
                raise ValueError(f"{mesh.name}: UV density at triangle {tri.index}")
        # Godot fronts wind clockwise. Preserve local loop indices at UV seams.
        start = mesh.polygons[tri.polygon_index].loop_start
        faces[tri.polygon_index].extend(i - start for i in reversed(tri.loops))
    output = []
    for poly, indices in zip(mesh.polygons, faces, strict=True):
        finish = mesh.materials[poly.material_index].name
        near = lod.data[poly.index].value
        if finish not in PALETTE or near not in (0, 1):
            raise ValueError(f"{mesh.name}: invalid material or detail tag at face {poly.index}")
        points = []
        for loop in poly.loop_indices:
            x, y, z = mesh.vertices[mesh.loops[loop].vertex_index].co
            u, v = layer.data[loop].uv
            points.extend(round(k, 7) for k in (x, z, -y, u, v))
        output.append([finish, near, points, indices])
    return output


def frame(style):
    obj = Part(style + "_light")
    # Fits a 720 x 960 mm through opening in a 200 mm wall.
    for s in (-1, 1):
        obj.board(s*.329, 0, -.1, .062, .96, .2, "beam")
        obj.board(0, s*.45, -.1, .596, .06, .2, "beam")
        obj.board(s*.354, 0, .03, .086, 1, .06, "oak")
        obj.board(s*.32, 0, .063, .018, .9, .013, "brass", True)
    obj.board(0, -.497, .018, .88, .084, .242, "stone")
    obj.board(0, .491, .035, .82, .078, .102, "beam")
    obj.board(0, 0, -.11, .596, .84, .012, "glass")
    # Recess the pane between two finished faces. Keep the inside bead and
    # catch within the 20 mm lining allowance of the narrowest rooms.
    obj.board(0, -.46, -.185, .812, .068, .056, "oak")
    for s in (-1, 1):
        obj.board(s*.339, 0, -.197, .083, .918, .026, "wood", True)
    obj.board(0, .444, -.196, .765, .047, .026, "oak", True)
    obj.board(.252, -.354, -.146, .038, .089, .057, "metal", True)
    obj.board(.229, -.345, -.18, .082, .019, .021, "brass", True)
    if style != "clay":
        obj.board(0, 0, -.085, .03, .84, .038, "wood")
    rail = .235 if style in ("clay", "lodge", "iron") else .084
    obj.board(0, rail, -.084, .594, .031, .04, "wood")
    if style == "arched":
        # Curved archivolt and a leaded fan over the lower lights.
        for i in range(9):
            a, b = i*math.pi/9+.009, (i+1)*math.pi/9-.009
            obj.prism([(r*math.cos(t), .53+.62*r*math.sin(t))
                       for r, t in [(.32,a),(.408,a),(.408,b),(.32,b)]],
                      .044, .12, "stone" if i != 4 else "oak", True)
            obj.prism([(r*math.cos(t), .09+r*math.sin(t))
                       for r, t in [(.258,a),(.296,a),(.296,b),(.258,b)]],
                      -.067, .059, "oak")
        for s in (-1, 1):
            obj.board(s*.15, .25, -.059, .393, .018, .02, "brass", True, s*.81)
    elif style == "lodge":
        # Carved bargeboard with stepped tails and a pierced crest.
        for s in (-1, 1):
            obj.board(s*.216, .571, .07, .535, .07, .098, "wood_tint", angle=-s*.285)
            obj.board(s*.363, -.534, .062, .066, .162, .094, "wood_tint")
            obj.board(s*.208, .322, -.074, .225, .021, .032, "oak", True, s*.785)
            obj.board(s*.076, .322, -.074, .215, .021, .032, "oak", True, -s*.785)
        obj.board(0, .612, .131, .092, .092, .032, "brass", True, .785)
    elif style == "clay":
        # Shaded lintel, glazed lozenges and a clear lower casement.
        obj.board(0, .54, .079, .966, .074, .256, "tile")
        for s in (-1, 1):
            obj.board(s*.337, .448, .098, .096, .131, .169, "oak")
            obj.board(s*.222, .325, -.082, .024, .179, .031, "oak")
        for i in range(-1, 2):
            obj.board(i*.143, .324, -.081, .087, .087, .033, "tile", True, .785)
    elif style == "iron":
        for s in (-1, 1):
            obj.board(s*.202, 0, -.064, .021, .842, .026, "metal")
            obj.board(0, s*.308, .047, .872, .045, .039, "metal", True)
            for end in (-1, 1):
                obj.board(s*.366, end*.308, .08, .032, .032, .028, "brass", True, .785)
    else:
        for s in (-1, 1):
            obj.board(s*.15, -.16, -.066, .013, .48, .014, "metal", True)
    obj.export()


def lancet():
    """A pointed stone opening for narrow turret bays."""
    obj = Part("lancet_light")
    obj.prism([(-.265,-.386),(.265,-.386),(.265,.174),(0,.405),(-.265,.174)],
              -.11, .012, "glass")
    obj.board(0, -.433, -.1, .72, .094, .2, "stone")
    obj.board(0, -.44, .039, .833, .087, .148, "masonry")
    for sign in (-1, 1):
        obj.board(sign*.3125, .047, -.1, .095, .866, .2, "stone")
        points = [(0,.405), (sign*.265,.174), (sign*.265,.48), (0,.48)]
        obj.prism(points if sign == 1 else points[::-1], -.1, .2, "masonry")
        obj.board(sign*.144, .301, .044, .424, .059, .079, "stone", angle=-sign*.717)
        obj.board(sign*.28, -.103, .016, .045, .601, .104, "masonry", True)
    obj.board(0, .093, -.079, .53, .031, .049, "metal")
    obj.board(0, .199, -.048, .111, .111, .039, "brass", True, .785)
    obj.export()


def oculus():
    """Fit a round twelve-millimetre light inside a one metre square opening."""
    obj = Part("rose_light")
    count = 16
    def point(i, r):
        a = i * math.tau/count
        return (r*math.cos(a), r*math.sin(a))

    def outer(i):
        x, y = point(i, 1)
        k = .5/max(abs(x), abs(y))
        return (x*k, y*k)

    obj.prism([point(i, .407) for i in range(count)], -.11, .012, "glass")
    for i in range(count):
        obj.prism([point(i,.405), outer(i), outer(i+1), point(i+1,.405)], -.1, .2, "plaster")
        obj.prism([point(i,.393), point(i,.473), point(i+1,.473), point(i+1,.393)],
                  -.081, .293, "stone")
    for i in range(4):
        obj.board(0, 0, -.058, .803, .018, .049, "metal", angle=i*math.pi/4)
    obj.prism([point(i,.066) for i in range(8)], -.034, .141, "brass")
    obj.export()


def details():
    obj = Part("pew")
    for i in range(3):
        obj.board(0, .406, (i-1)*.158, 1.44, .099, .153, "oak")
    obj.board(0, .23, 0, 1.22, .114, .089, "beam")
    obj.board(0, .616, .203, 1.44, .107, .09, "wood")
    for s in (-1, 1):
        obj.board(s*.621, .339, 0, .116, .678, .472, "wood_tint")
        obj.board(s*.621, .67, 0, .146, .048, .491, "oak")
        for end in (-1, 1):
            obj.board(s*.621, .454, end*.244, .062, .062, .026, "brass", True, .785)
    obj.export()
    obj = Part("shutter")
    for i in range(3):
        obj.board((i-1)*.096, 0, 0, .092, .96, .043, "wood_tint")
    for s in (-1, 1):
        obj.board(0, s*.326, .03, .298, .075, .026, "beam", True)
        obj.board(s*.097, s*.326, .051, .025, .024, .016, "brass", True)
    obj.board(0, 0, .028, .615, .055, .022, "oak", True, 1.236)
    obj.export()
    obj = Part("folded_door")
    for i in range(4):
        obj.board((i-1.5)*.115, 0, 0, .112, 2.09, .057, "wood_tint")
    for s in (-1, 1):
        obj.board(0, .77*s, .04, .445, .073, .03, "metal")
        for x in (-.155, 0, .155):
            obj.board(x, .77*s, .063, .028, .028, .019, "brass", True, .785)
    obj.board(0, 0, .036, 1.46, .081, .02, "oak", True, 1.32)
    obj.board(.142, -.031, .069, .059, .094, .073, "brass", True)
    obj.export()
    obj = Part("gable_vent")
    obj.prism([(-.35,-.25),(.35,-.25),(.35,.14),(0,.39),(-.35,.14)], 0, .085, "beam")
    for i in range(6):
        obj.board(0, -.163+i*.075, .064, .56 if i < 5 else .37, .045, .071, "oak", True)
    for s in (-1, 1):
        obj.board(s*.184, .27, .052, .499, .059, .102, "wood", False, -s*.613)
    obj.export()
    obj = Part("flower_box")
    obj.board(0, 0, 0, .86, .172, .226, "wood")
    for s in (-1, 1):
        obj.board(0, s*.074, .012, .914, .04, .25, "oak")
        obj.board(s*.285, -.033, .113, .058, .229, .045, "metal", True)
    obj.export()
    for trade in ("merchant", "joiner", "baker"):
        obj = Part(trade + "_sign")
        obj.board(0, .36, 0, .94, .064, .072, "beam")
        for s in (-1,1):
            obj.board(s*.19, .229, 0, .027, .24, .03, "metal")
        obj.prism([(-.32,-.108),(0,-.24),(.32,-.108),(.32,.16),(-.32,.16)], 0, .08, "wood_tint")
        for s in (-1,1):
            if trade == "merchant":
                obj.board(0, -.014, s*.049, .18, .18, .025, "brass", True, .785)
            elif trade == "joiner":
                obj.board(-.04, -.028, s*.052, .034, .256, .026, "brass", True, -.65)
                obj.board(.023, .057, s*.056, .248, .083, .027, "brass", True, -.65)
            else:
                obj.prism([(-.232,-.063),(.232,-.063),(.19,.044),(.105,.097),
                           (-.105,.097),(-.19,.044)], s*.051, .032, "brass", True)
                for x in (-.09, 0, .09):
                    obj.board(x,.049,s*.073,.019,.083,.017,"wood",True,-.38)
        obj.export()
    obj = Part("chimney")
    obj.board(0, 0, 0, .47, 1.64, .54, "stone")
    for i in range(6):
        obj.board(0, .065+.13*i, 0, .484, .027, .555, "masonry", True)
    obj.board(0, .79, 0, .62, .15, .7, "beam")
    obj.turned([(.86,.166), (1.02,.138), (1.035,.176), (1.099,.176)], 12, "tile")
    obj.export()
    obj = Part("baluster")
    obj.turned([(-.38,.052),(-.31,.052),(-.286,.03),(-.05,.045),(.04,.057),
                (.09,.034),(.29,.028),(.316,.055),(.38,.055)], 8, "wood_tint")
    obj.export()


def profiles():
    for name, finish in [("panel","plaster"),("block","masonry"),("plank","wood_tint")]:
        obj = Part(name)
        obj.board(0, 0, 0, 1, 1, 1, finish)
        obj.export()
    obj = Part("gable")
    obj.prism([(-.5,-.5),(.5,-.5),(0,.5)], 0, 1, "plaster")
    obj.export()
    # A pair of these wedges closes a pitched gable around a real light.
    for side in (-1, 1):
        obj = Part("rake_left" if side < 0 else "rake_right")
        obj.prism([(-.5,-.5),(.5,-.5),(-side*.5,.5)], 0, 1, "plaster")
        obj.export()
    obj = Part("drum")
    obj.turned([(-.5,.5),(.5,.5)], 8, "wood_tint",
               angles=[i*math.pi/6 for i in range(12) if i % 3])
    obj.export()
    obj = Part("log")
    obj.turned([(-.5,.5),(.5,.5)], 10, "wood_tint")
    obj.export()
    obj = Part("beam")
    obj.prism([(-.5,-.4),(-.4,-.5),(.4,-.5),(.5,-.4),(.5,.4),(.4,.5),(-.4,.5),(-.5,.4)],
              0, 1, "wood_tint")
    obj.export()
    obj = Part("tile")
    obj.prism([(-.5,-.5),(.5,-.5),(.5,.16),(.34,.4),(0,.5),(-.34,.4),(-.5,.16)], 0, 1, "tile")
    obj.export()
    obj = Part("gutter")
    obj.prism([(-.5,.5),(-.5,0),(-.32,-.5),(.32,-.5),(.5,0),(.5,.5),
               (.38,.5),(.38,.03),(.24,-.33),(-.24,-.33),(-.38,.03),(-.38,.5)], 0, 1, "metal")
    obj.export()
    obj = Part("pipe")
    obj.turned([(-.5,.5),(.5,.5)], 8, "metal")
    obj.export()
    obj = Part("tread")
    obj.prism([(-.5,-.5),(.38,-.5),(.5,-.28),(.5,.28),(.38,.5),(-.5,.5)], 0, 1, "wood_tint")
    obj.export()


def build(draft, output):
    if draft.exists():
        raise FileExistsError(draft)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for key, value in PALETTE.items():
        mat = bpy.data.materials.new(key)
        mat.diffuse_color = [pow(int(value[i:i+2], 16) / 255, 2.2) for i in (0,2,4)] + [1]
        if key == "glass":
            mat.diffuse_color[3] = .105
            mat.roughness = .16
        materials[key] = mat
    profiles()
    for style in ("cross", "arched", "lodge", "clay", "iron"):
        frame(style)
    lancet()
    oculus()
    details()
    draft.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(draft))
    output.write_text(json.dumps(dict(version=VERSION, palette=PALETTE, parts=parts),
                                 separators=(",", ":")) + "\n", encoding="utf8")
    print("HOUSE_PARTS", len(parts), "faces", sum(map(len, parts.values())))


def check_draft(output):
    data = json.loads(output.read_text(encoding="utf8"))
    if data["version"] != VERSION or data["palette"] != PALETTE:
        raise ValueError("House kit format or palette mismatch")
    models = {obj.name: obj for obj in bpy.context.scene.objects if obj.type == "MESH"}
    if not bpy.data.filepath or not models or models.keys() != data["parts"].keys():
        raise ValueError("Open the matching .blend before checking the house kit")
    tris = charts = 0
    for name, obj in models.items():
        rows = encode(obj.data)
        if rows != data["parts"][name]:
            raise ValueError(f"{name}: saved Blender mesh differs from {output.name}")
        tris += len(obj.data.loop_triangles)
        charts += len(rows)
    print("HOUSE_DRAFT_OK", len(models), "parts", charts, "charts", tris, "triangles")


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:]
    output = Path(__file__).with_name("house_parts.json")
    if args == ["--check"]:
        check_draft(output)
    elif len(args) == 1 and Path(args[0]).suffix.lower() == ".blend":
        build(Path(args[0]).resolve(), output)
    else:
        raise ValueError("Expected a new .blend path or --check with a loaded draft")
