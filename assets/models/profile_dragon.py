"""Blender background benchmark on a saved dragon flight draft. Pass -- <output dir>."""
from collections import Counter
import json
from pathlib import Path
from statistics import median
import sys
from time import perf_counter

import bpy


def geometry():
    deps = bpy.context.evaluated_depsgraph_get()
    counts = Counter()
    meshes = [o for o in scene.objects if o.type == "MESH"]
    keys = 0
    for obj in meshes:
        data = obj.evaluated_get(deps).data
        counts[obj.data.materials[0].name] += len(data.loop_triangles)
        if obj.data.shape_keys:
            keys += len(obj.data.shape_keys.key_blocks)*len(obj.data.vertices)
    return dict(objects=len(meshes), triangles=sum(counts.values()), by_material=counts,
                shape_key_points=keys)


out = Path(sys.argv[sys.argv.index("--")+1]).resolve()
out.mkdir(parents=True, exist_ok=False)
scene = bpy.context.scene
stats = geometry()
stats["bytes"] = Path(bpy.data.filepath).stat().st_size
times = []
for cycle in range(4):
    start = perf_counter()
    for frame in range(1,145):
        scene.frame_set(frame)
    if cycle:
        times.append((perf_counter()-start)*1000/144)
stats["update_ms"] = times
stats["median_update_ms"] = median(times)
print("GEOMETRY", stats, flush=True)
scene.render.image_settings.media_type = "IMAGE"
scene.render.image_settings.file_format = "PNG"
stats["denoiser"] = scene.cycles.denoiser if scene.cycles.use_denoising else "OFF"
stats["samples"] = scene.cycles.samples
stats["render_s"] = []
for frame in (1,25,61,80,108,125,144):
    scene.frame_set(frame)
    scene.render.filepath = str(out/f"{frame}.png")
    start = perf_counter()
    bpy.ops.render.render(write_still=True)
    if frame != 1:
        stats["render_s"].append(perf_counter()-start)
stats["median_render_s"] = median(stats["render_s"])
(out/"profile.json").write_text(json.dumps(stats,indent=2),encoding="utf8")
print("PROFILE",stats)
