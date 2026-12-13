"""Read pickups.blend without saving it. Run tools/bake_pickups.gd afterwards."""
import sys
import struct
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from make_pickups import ITEMS, OUT, TARGET, Z, camera_at, positions, triangles
from make_harvest_lods import SURFACES

# Append to harvest.gdshader's existing surface palette.
PALETTE = (*SURFACES, "Wheat", "Chia", "Humus", "Mycelium")


def write_mesh(stream, obj):
    mesh = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
    faces = triangles(mesh)
    normals = np.empty((len(mesh.vertices), 3), np.float32)
    mesh.vertices.foreach_get("normal", normals.ravel())
    colors = np.empty((len(mesh.vertices), 4), np.float32)
    mesh.color_attributes["Pigment"].data.foreach_get("color", colors.ravel())
    # Distinct material grids have no shared vertices in these source meshes.
    slots = np.array([PALETTE.index(m.name.split(" / ")[-1]) for m in mesh.materials])
    pigment = np.repeat([slots[f.material_index] for f in mesh.polygons],
                        [len(f.vertices) for f in mesh.polygons])
    corners = np.empty(len(mesh.loops), np.int32)
    mesh.loops.foreach_get("vertex_index", corners)
    ids = np.full(len(mesh.vertices), -1)
    ids[corners] = pigment
    assert ids.min() >= 0 and np.array_equal(ids[corners], pigment)
    colors[:, 3] = ids/255

    # Bake the local object transform, never the presentation row or the lights.
    assert obj.scale.x == obj.scale.y == obj.scale.z
    axis = np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]])
    xyz = positions(mesh) @ np.array(obj.matrix_basis.to_3x3()).T + np.array(obj.location)
    normals = normals @ np.array(obj.rotation_euler.to_matrix()).T
    stream.write(struct.pack("<f", 1/obj.scale.x))
    for array, dtype in [(xyz @ axis.T, "<f4"), (normals @ axis.T, "<f4"),
                         (colors, "<f4"), (faces[:, ::-1], "<i4")]:
        data = np.asarray(array, dtype=dtype).tobytes()
        stream.write(struct.pack("<I", len(data)))
        stream.write(data)


def export():
    assert bpy.app.background
    bpy.ops.wm.open_mainfile(filepath=str(TARGET))
    OUT.mkdir(parents=True, exist_ok=True)
    scene = bpy.context.scene
    with (OUT/"pickups.bin").open("wb") as stream:
        stream.write(b"PK01")
        for i, name in enumerate(ITEMS):
            root = scene.objects[name]
            obj, = root.children
            stream.write(name.encode("ascii")+b"\n")
            write_mesh(stream, obj)
            # Center each silhouette in its own cell for the opaque gel shader.
            root.scale = (2/max(obj.dimensions),)*3
            root.location = ((i-(len(ITEMS)-1)/2)*2.5, 0, 0)
    for obj in bpy.data.collections["Harvest • lighting"].objects:
        if obj.type == "MESH":
            obj.hide_render = True
    camera_at(scene, Z*0, 2.5*len(ITEMS), .42)
    scene.render.film_transparent = True
    scene.render.resolution_x, scene.render.resolution_y = 256*len(ITEMS), 256
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.filepath = str(OUT/"cargo.png")
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    export()
