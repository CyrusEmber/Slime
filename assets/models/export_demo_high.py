"""Read the original Blender studies without building any LODs. Run tools/bake_demo_high.gd next."""
import json
import sys
from pathlib import Path

import bpy
import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from make_harvest_lods import godot, pack
import shore_sculpt as stone

OUT = HERE.parents[1] / "screenshots" / "harvest" / "demo_high"


def harvest():
    counts = {"plant_berry_bush": 7, "plant_wheat": 0, "plant_chia": 0, "plant_fungi": 3}
    with bpy.data.libraries.load(str(HERE.parents[1] / "production/models/harvest/model.blend")) as (_, data):
        data.collections = list(counts)
    plants = {}
    for group in data.collections:
        objects = [o for o in group.objects if o.type == "MESH"]
        items = [o for o in objects if o.data.name in ("item_berry", "item_mushroom")]
        base = [o for o in objects if o not in items]
        assert len(items) == counts[group.name] and len({o.data for o in items}) <= 1
        assert all(not o.modifiers for o in objects)
        assert all(o.matrix_basis.is_identity for o in base), group.name
        anchors = []
        for obj in items:
            x, y, z = obj.matrix_basis.to_3x3().col
            anchors.append(sum([godot(v) for v in (x, z, -y, obj.location)], []))
        mesh = pack(base)
        item = pack(items[:1]) if items else {}
        total = (len(mesh["indices"]) + len(items) * len(item.get("indices", ()))) // 3
        print(group.name, total, "triangles", len(items), "anchors")
        plants[group.name] = dict(anchors=anchors, levels=[dict(base=mesh, item=item)])
    (OUT / "plants.json").write_text(json.dumps(plants, separators=(",", ":")))


def beach():
    with bpy.data.libraries.load(str(HERE.parents[1] / "production/models/beach/model.blend")) as (source, data):
        data.objects = source.objects
    parts = json.loads((HERE / "beach_parts.json").read_text())
    for obj in data.objects:
        if obj.get("master"):
            master = obj.data
            continue
        # Full plant and shell templates are already in the recipe library.
        mesh = obj.data
        mesh.calc_loop_triangles()
        template = parts[obj.name.split(".")[0]]
        assert [i for tri in mesh.loop_triangles for i in reversed(tri.vertices)] == template["indices"]
        assert np.allclose([godot(v.co) for v in mesh.vertices], template["points"], atol=1e-6)
    master.calc_loop_triangles()
    n = 128
    assert len(master.loop_triangles) == 12*n*n
    # Unwrap the welded sculpt by UV chart. Keep the original faces and winding.
    loops = np.empty(len(master.loops), np.int32)
    master.loops.foreach_get("vertex_index", loops)
    uv = np.empty((len(loops), 2), np.float32)
    master.uv_layers["Charts"].data.foreach_get("uv", uv.ravel())
    tile = uv * [3, 2]
    col, row = np.floor(tile).astype(int).T
    margin = (stone.PAD + .5) / stone.TILE
    x, y = np.rint((tile % 1 - margin) * n / (1 - 2*margin)).astype(int).T
    ids = ((3*row + col)*(n+1) + y)*(n+1) + x
    assert np.array_equal(np.unique(ids), np.arange(6*(n+1)**2))
    points = np.empty((len(master.vertices), 3), np.float32)
    master.vertices.foreach_get("co", points.ravel())
    corners = np.empty((len(master.loop_triangles), 3), np.int32)
    master.loop_triangles.foreach_get("loops", corners.ravel())
    _, first = np.unique(ids, return_index=True)
    assert np.array_equal(loops[first][ids], loops)
    xyz = points[loops[first]][:, [0, 2, 1]] * [1, 1, -1]
    coords = uv[first].copy()
    coords[:, 1] = 1 - coords[:, 1]
    # Recover the pre-chip radius so each recipe can apply its own chip depth once.
    grid = np.linspace(-1, 1, n+1, dtype=np.float32)
    depth = 1 - np.linalg.norm(xyz, axis=1) / np.linalg.norm(np.concatenate([
        stone.sculpt(stone.chart(face, grid), True, chipped=False)[0].reshape(-1, 3)
        for face in range(6)]), axis=1)
    depth = np.clip(depth, 0, 0.99)
    with (OUT / "rock.bin").open("wb") as file:
        for array, dtype in [(xyz/(1-depth[:, None]), "<f4"), (coords, "<f4"),
                             (depth, "<f4"), (ids[corners[:, ::-1]], "<i4")]:
            raw = np.asarray(array, dtype=dtype).tobytes()
            file.write(len(raw).to_bytes(4, "little"))
            file.write(raw)
    print("Shore master", len(corners), "triangles")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    harvest()
    beach()
