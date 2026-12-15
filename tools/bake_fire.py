"""Blender background job. Run with --factory-startup --python-exit-code 1."""
import sys
from pathlib import Path

import bpy
import numpy as np


def build(folder, resolution, frames):
    if not bpy.app.background:
        raise RuntimeError("Use a separate background Blender process")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.frame_end = frames
    scene.render.fps = 30
    # A shallow radiator with lobes creates separate tongues that merge as they rise.
    for x, y, radius in [(0, 0, .34), (-.3, .08, .19), (.27, -.06, .22)]:
        bpy.ops.mesh.primitive_uv_sphere_add(radius=radius, location=(x, y, .24))
        emitter = bpy.context.object
        emitter.scale.z = .32
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        flow = emitter.modifiers.new("Fuel", "FLUID")
        flow.fluid_type = 'FLOW'
        bpy.context.view_layer.update()
        f = flow.flow_settings
        f.flow_type = 'FIRE'
        f.flow_behavior = 'INFLOW'
        f.fuel_amount = 1.1
        f.surface_distance = 1.0
        f.use_initial_velocity = True
        f.velocity_coord = (0, 0, .55)
    bpy.ops.mesh.primitive_cube_add(location=(0, 0, 1.25))
    box = bpy.context.object
    box.dimensions = (2, 1.5, 2.5)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    mod = box.modifiers.new("Fire", "FLUID")
    mod.fluid_type = 'DOMAIN'
    bpy.context.view_layer.update()
    domain = mod.domain_settings
    domain.domain_type = 'GAS'
    domain.resolution_max = resolution
    domain.cache_directory = str(folder / "cache")
    domain.cache_type = 'REPLAY'
    domain.cache_frame_end = frames
    domain.vorticity = .55
    domain.flame_vorticity = 1.1
    domain.burning_rate = .82
    domain.time_scale = 1.0
    domain.use_collision_border_top = False
    for frame in range(1, frames + 1):
        scene.frame_set(frame)
        evaluated = box.evaluated_get(bpy.context.evaluated_depsgraph_get())
        ds = evaluated.modifiers["Fire"].domain_settings
        size = tuple(reversed(ds.domain_resolution))
        flame = np.asarray(ds.flame_grid[:], dtype=np.float32)
        if flame.size and flame.max() > 0:
            grid = flame.reshape(size)
            np.save(folder / f"flame_{frame:03}.npy", (grid * 255).clip(0, 255).astype(np.uint8))
        if frame % 8 == 0 or frame <= 3:
            print("FIRE", frame, size, flame.size, flame.max(initial=0), flush=True)
        if frame == 8 and not list(folder.glob("*.npy")):
            raise RuntimeError("No simulated fire grid")
    print("Baked", folder, flush=True)


if __name__ == "__main__":
    label, res, count = sys.argv[sys.argv.index("--") + 1:]
    if not label.isidentifier():
        raise ValueError("Use a new cache label")
    path = Path(__file__).resolve().parents[1] / "screenshots" / "fire_bake" / label
    path.mkdir(parents=True, exist_ok=False)
    build(path, int(res), int(count))
