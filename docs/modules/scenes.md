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

The cloth probe reads the frozen fitting in `production/.local/hero1/cloth/v3/` and the run probe reads `production/models/hero1/parts/run/model.glb`. Preserve both. Inside `./tools/with-temp.ps1` set the child process environment variable `SLIME_CLOTH_CAPTURE` to the absolute scratch directory and set `GODOT` to the executable. Use `python tools/capture.py --fixed-fps 60 --resolution 480x800 --script res://tools/probe_hero1_cloth.gd` for walking, braking, turning and wind. Append `-- --still-air` for the control. For running use `--resolution 1280x720 --script res://tools/probe_hero1_run.gd`. Both require GPU rendering.

Run `python tools/hero1_cloth_review.py <baseline-frame-directory>` inside the same block with Pillow, NumPy and imageio-ffmpeg. The baseline needs the full matched sequence. Save requested review evidence before leaving the block. Historical scripts beside the original run files still assume the old directory layout.

## Verification

Run `./verify.ps1 presets island_playground` to check property types, preset graphs and both roots. Only the preset test enumerates Godot property lists. `python tools/generate_entries.py --check` detects extra, missing or stale scenes without writing files.
