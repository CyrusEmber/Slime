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
---

# Entries and presets

`data/entries.json` defines the two scene roots. Regenerate with `python tools/generate_entries.py`.
`pcg_test` inspects the [island](islet-environment.md). `play_test` starts the playable island or chooses the crawl and alpine presets from the user arguments. The legacy meadow uses a generator. The [phase courses](forms.md) use a SceneTree script.

Use ordered rows in `data/presets/`. Declare a resource before its references and a parent before its children. Use one root and unique sibling names. A node uses a Godot type or a nested preset. Properties can use `asset`, `ref` or `variant` descriptors. Each build owns its resources. Script, shader and mesh properties load before dependent fields.

Run `./verify.ps1 presets island_playground` to check property types, preset graphs and both roots. Only the preset test enumerates Godot property lists. `python tools/generate_entries.py --check` detects extra, missing or stale scenes without writing files.
