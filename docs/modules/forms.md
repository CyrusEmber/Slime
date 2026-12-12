---
owner_files:
  - scripts/phase_one_main.gd
  - scripts/gen/phase_one.gd
  - scripts/slime_forms/player.gd
  - scripts/slime_forms/profile.gd
  - scripts/slime_forms/water.gd
  - scripts/slime_forms/stone.gd
  - scripts/slime_forms/stone_armor.gd
  - scripts/slime_forms/stone_core.gd
  - scripts/slime_forms/rock_surface.gd
  - data/phase_one.json
---

# Forms and courses

`player.gd` checks available space before switching forms or resizing. It transfers velocity and load to the new body, then emits `form_changed`. Camera, [inventory](inventory.md) and energy displays bind to that signal. Form profiles validate physics, control and camera settings before spawning.

Launch the Phase 1 course with `./run-slime.ps1 -Phase1`. Press F to cycle
through water, armored stone, and solid rock. In water form, hold Ctrl to
squeeze on land or dive below the lake surface. Release Ctrl to let buoyancy
take over. Visit the surface as water and the lakebed as either stone form
in either order. The exit displays any remaining objectives.
Form settings live under `data/slime_forms/`. Geometry and
encounters read `data/phase_one.json`, and item loads and health values read
`data/slime_resources.json`. Run `python tests/run.py phase_one_water phase_one_stone
phase_one_camera phase_one_mobility phase_one_slot phase_one_lake phase_one_route
phase_one_resources phase_one_stone_core phase_one_stone_visual phase_one_rock` for focused
coverage. The stone form generates armor plates and an inset gel core from
`stone.json`'s `visual` section. The rigid body's strongest contact drives
gel-only recoil, and a volume rebuild carries forward the animation.
Solid rock instantiates `data/slime_forms/rock.json#visual.solid.model` and reads
`data/slime_forms/rock.json#visual.solid.material` for rock tint and roughness.
A zero `data/slime_forms/rock.json#control.jump_speed_mps` disables takeoff.
