---
owner_files:
  - data/entries.json
  - tools/generate_entries.py
  - scripts/gen/preset.gd
  - scripts/entry/playground.gd
  - scripts/entry/main.gd
  - scripts/entry/crawl_playground.gd
  - scripts/entry/alpine_lake.gd
  - scripts/gen/gen_scene.gd
  - scripts/ui/debug_hud.gd
  - scripts/core/collision_bounds.gd
  - scripts/debug/slime_physics_menu.gd
  - scripts/core/language.gd
  - scripts/ui/localized_text.gd
  - localization/zh_CN.po
  - localization/en.po
  - tools/check_localization.py
  - scripts/debug/slime_gm.gd
  - scripts/ui/gm_theme.gd
---

# Entries and presets

`data/entries.json` defines the [two generated scene roots](../../openspec/specs/scene-layout/spec.md). Regenerate with `python tools/generate_entries.py`.
Open the [custom Godot editor](../../engine/README.md#play-the-game) with `run-slime.bat` after building it with `./engine/build.ps1`. F5 runs `play_test`. New [survival](inventory.md#island-survival) games start and initially respawn in the broken laboratory vessel on the mainland. Continue restores the saved position and checkpoint.

F6 on `pcg_test` starts in the same vessel. Follow the overland roads to the valley or take the long sea bridge north to the capital island. F7 opens the editor for the whole world. Loading a valley draft here retains the mainland. Press F7 again to play the edited layout. PCG region selection affects the editor view only.

Neither entry accepts mode-selection arguments. Tests instantiate shore, crawl and [phase](forms.md) fixtures independently.

Use ordered rows in `data/presets/`. Declare a resource before its references and a parent before its children. Use one root and unique sibling names. A node uses a Godot type or a nested preset. Properties can use `asset`, `ref` or `variant` descriptors. Each build owns its resources. Script, shader and mesh properties load before dependent fields.

## Hero1 on the island and in the clothing preview

角色导出、运行时装配、晚祷、衣物和重建命令见 [Hero1 技术指南](hero1.md)。世界加载顺序见[生存入口](../design/world/loading.md#当前生存入口)。

## Language

Use F10 or 中文 / EN in Build, inventory or F3. See the [localization guide](../design/localization.md) for text binding, PO updates and checks.

## Verification

Run `./verify.ps1 presets island_playground` to check property types, preset graphs and both roots. Only the preset test enumerates Godot property lists. `python tools/generate_entries.py --check` detects extra, missing or stale scenes without writing files.
