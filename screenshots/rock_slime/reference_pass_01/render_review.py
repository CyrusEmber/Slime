"""Render the rock slime from the review cameras in the existing Blender file."""
import json
import math
from pathlib import Path
import runpy
import sys

import bpy

source = Path(r"D:\Slime\assets\models\make_rock_slime.py")
recipe = runpy.run_path(str(source))
output = Path(sys.argv[sys.argv.index("--") + 1])
output.mkdir(parents=True, exist_ok=True)

scene = bpy.context.scene
stone = bpy.data.objects["StoneBody"]
moss = bpy.data.objects["MossTufts"]
camera = scene.camera

try:
    prefs = bpy.context.preferences.addons["cycles"].preferences
    prefs.compute_device_type = "OPTIX"
    prefs.refresh_devices()
    for device in prefs.devices:
        device.use = device.type == "OPTIX"
    scene.cycles.device = "GPU" if any(device.use for device in prefs.devices) else "CPU"
except (AttributeError, TypeError, ValueError):
    scene.cycles.device = "CPU"
print("REVIEW_DEVICE", scene.cycles.device, flush=True)

metrics = {
    "resolution": [scene.render.resolution_x, scene.render.resolution_y],
    "camera_ortho_scale": camera.data.ortho_scale,
    "stone_vertices": len(stone.data.vertices),
    "moss_vertices": len(moss.data.vertices),
}
for name, degrees in (("front", 0), ("side", 58), ("back", 180)):
    turn = math.radians(degrees)
    camera.location = (math.sin(turn) * 5.5, -math.cos(turn) * 5.5, 0.97)
    recipe["aim"](camera, (0, 0, 0.03))
    metrics[name] = recipe["measure_silhouette"](scene, camera, stone)
    scene.render.filepath = str(output / (name + ".png"))
    bpy.ops.render.render(write_still=True)
(output / "metrics.json").write_text(json.dumps(metrics, indent=2), encoding="utf-8")
