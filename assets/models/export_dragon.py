"""Run on the optimized flight and sleeping Blender drafts. Output is for bake_dragon.gd."""
import struct
import sys
from pathlib import Path

import bpy
import numpy as np

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from mesh_budget import check_triangles

scene = bpy.context.scene
folder = Path(sys.argv[sys.argv.index("--")+1])
sleep = Path(bpy.data.filepath).stem == "rest"
groups = {"sleep":[]} if sleep else {"body":[], "wake":[]}
for obj in scene.objects:
    if obj.type == "MESH":
        groups["sleep" if sleep else "wake" if obj.data.shape_keys else "body"].append(obj)


def vertices(obj, deps):
    mesh = obj.evaluated_get(deps).data
    points = np.empty(len(mesh.vertices)*3, dtype="f")
    mesh.vertices.foreach_get("co",points)
    return points.reshape(-1,3)[:,[0,2,1]] * [1,1,-1]


def export(name, objects):
    indices, attrs = [], []
    for obj in objects:
        mesh = obj.data
        mat = mesh.materials[0].name
        offset = len(attrs)
        for tri in mesh.loop_triangles:
            indices.extend(offset+i for i in reversed(tri.vertices))
        if name == "wake":
            uv = np.zeros((len(mesh.vertices),2))
            for loop in mesh.loops:
                uv[loop.vertex_index] = mesh.uv_layers.active.data[loop.index].uv
            attrs.extend(uv)
        else:
            wing = mat in ("Crimson","Membrane","Scalloped rim")
            kind = 1 if wing else 2 if mat == "Eye" else 3 if mat == "Wing leading edge" else 0
            rim = mesh.attributes.get("rim_distance")
            for v in mesh.vertices:
                attrs.append((kind, rim.data[v.index].value if rim else 20))
    stride = 6 if sleep else 2
    frames = []
    for f in range(1,145,stride):
        scene.frame_set(f)
        deps = bpy.context.evaluated_depsgraph_get()
        frames.append(np.concatenate([vertices(o,deps) for o in objects]))
    points = np.array(frames)
    assert np.isfinite(points).all() and points.shape[1] == len(attrs)
    limit = {"body":6760,"wake":2880,"sleep":7120}[name]
    check_triangles({name:len(indices)//3},{name:(limit,limit)})
    with (folder/(name+".bin")).open("wb") as file:
        file.write(struct.pack("<III",len(attrs),len(indices),len(frames)))
        file.write(np.array(indices,dtype="<i4").tobytes())
        file.write(np.array(attrs,dtype="<f4").tobytes())
        file.write(points[0].astype("<f4").tobytes())
        file.write(points.astype("<f2").tobytes())


for name, parts in groups.items():
    export(name,parts)
