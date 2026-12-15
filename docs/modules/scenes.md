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
---

# Entries and presets

`data/entries.json` defines the [two generated scene roots](../../openspec/specs/scene-layout/spec.md). Regenerate with `python tools/generate_entries.py`.
F6 on `pcg_test` inspects the [island](islet-environment.md) without a player. F5, F6 on `play_test` and `./run-slime.ps1` start [survival gameplay](inventory.md#island-survival) directly on the PCG island. Neither scene accepts mode-selection arguments. Automated tests instantiate the shore, crawl and [phase](forms.md) fixtures independently.

Use ordered rows in `data/presets/`. Declare a resource before its references and a parent before its children. Use one root and unique sibling names. A node uses a Godot type or a nested preset. Properties can use `asset`, `ref` or `variant` descriptors. Each build owns its resources. Script, shader and mesh properties load before dependent fields.

Run `./verify.ps1 presets island_playground` to check property types, preset graphs and both roots. Only the preset test enumerates Godot property lists. `python tools/generate_entries.py --check` detects extra, missing or stale scenes without writing files.
