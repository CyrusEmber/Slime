---
owner_files:
  - data/entries.json
  - tools/generate_entries.py
  - scripts/gen/preset.gd
  - scripts/playground.gd
  - scripts/main.gd
  - scripts/crawl_playground.gd
  - scripts/alpine_lake.gd
  - scripts/gen/gen_scene.gd
  - scripts/debug_hud.gd
  - scripts/slime_physics_menu.gd
  - scripts/slime_gm.gd
  - scripts/gm_theme.gd
  - scripts/hero1_cloth.gd
  - scripts/hero1_cape.gdshader
  - tools/probe_hero1_cloth.gd
  - tools/probe_hero1_run.gd
---

# Entries and presets

`data/entries.json` defines the [two generated scene roots](../../openspec/specs/scene-layout/spec.md). Regenerate with `python tools/generate_entries.py`.
F6 on `pcg_test` inspects the [island](islet-environment.md) without a player. F5, F6 on `play_test` and `./run-slime.ps1` start [survival gameplay](inventory.md#island-survival) directly on the PCG island. Neither scene accepts mode-selection arguments. Automated tests instantiate the shore, crawl and [phase](forms.md) fixtures independently.

Use ordered rows in `data/presets/`. Declare a resource before its references and a parent before its children. Use one root and unique sibling names. A node uses a Godot type or a nested preset. Properties can use `asset`, `ref` or `variant` descriptors. Each build owns its resources. Script, shader and mesh properties load before dependent fields.

## Hero1 clothing preview

`tools/probe_hero1_cloth.gd` loads the fitting assets directly, leaving both generated entries unchanged. `scripts/hero1_cloth.gd` pins a 17 × 25 GPU Cloth Sim proxy at the cape's top seam (0.952 m). `scripts/hero1_cape.gdshader` interpolates the displacement on the detailed cape. The rear hood and mantle sample the same shoulder motion over their skeletal animation, with the crown and face opening excluded. Their mask uses the cylindrical wool UVs from `tools/hero1_cloth.py`. The nape spring also receives the cape's wind and inertia. Particle readback is limited to the verification tools.

Rebuild `assets/models/production/hero1/work/hero1_cloth_v3/` with Blender, `tools/hero1_cloth.py`, `assets/models/source/Hero1-Cape.blend` and `assets/models/production/hero1/work/hero1_helmet_v1/Hero1-Helmet.blend`. With `GODOT` set, run `python tools/capture.py --fixed-fps 60 --resolution 480x800 --script res://tools/probe_hero1_cloth.gd` for walking, braking, turning and wind. Append `-- --still-air` for the control. Both require a rendering device. Run `python tools/hero1_cloth_review.py assets/models/production/hero1/work/hero1_cloth_v3/before_upper` with Pillow, NumPy and imageio-ffmpeg for matched comparisons with the pre-fix frames. Omitting the directory compares against `assets/models/production/hero1/work/hero1_cloth_v2/`.

Run `python tools/capture.py --fixed-fps 60 --resolution 1280x720 --script res://tools/probe_hero1_run.gd` for the running sequence. Use Blender with `--background --factory-startup --python-exit-code 1 --python assets/models/production/hero1/work/hero1_run/check.py` for upper cape motion and limb armor intersections. Encode with `python assets/models/production/hero1/work/hero1_run/encode.py`. After both captures, the review command with `before_upper` also compares the side silhouettes and produces `upper.gif`.

## Verification

Run `./verify.ps1 presets island_playground` to check property types, preset graphs and both roots. Only the preset test enumerates Godot property lists. `python tools/generate_entries.py --check` detects extra, missing or stale scenes without writing files.
