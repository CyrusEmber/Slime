---
owner_files:
  - scripts/gen/phase_one.gd
  - scripts/slime_forms/player.gd
  - scripts/slime_forms/profile.gd
  - scripts/slime_forms/water.gd
  - scripts/slime_forms/water_combat.gd
  - scripts/slime_forms/water_attack_view.gd
  - scripts/slime_forms/practice_cap.gd
  - scripts/slime_forms/resonance.gd
  - scripts/slime_forms/stone.gd
  - scripts/slime_forms/stone_armor.gd
  - scripts/slime_forms/stone_core.gd
  - scripts/slime_forms/rock_surface.gd
  - data/phase_one.json
---

# Forms and courses

`player.gd` checks available space before switching forms or resizing. It transfers velocity and load to the new body, then emits `form_changed`. Camera, [inventory](inventory.md) and energy displays bind to that signal. Form profiles validate physics, control and camera settings before spawning.

The Phase 1 tests instantiate the course directly. Press F to cycle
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

## Island water attacks

On the survival course, water attacks also affect residents inside the gate. Stagger one and use J near the campfire to learn resonance. At the den J consumes one clay and unlocks Resonance in the Tab GM panel. J beside the sealed pod collects one sunberry in that form. If all clay was used, learning the plans or attempting to craft without clay restores one at the shore. Clay in the storage sac still counts. A pod berry carries delivery credit into pulp and mash, cleared once when brought home. Run `./verify.ps1 phase_three_loop outpost` for the route and boundary checks.

Press F5 and face the spotted practice caps to the left of the gap. While in water form, turn the camera horizontally and click LMB to sweep or RMB to send a water marble. Only this course disables the water body's poke input. The inventory pauses play and a split preview blocks new attacks.

`water_combat.gd` samples the attack path against the world and practice caps. The whip counts each cap once per swing. Marbles travel independently until contact or range expiry. `water_attack_view.gd` draws the water effects and projected aim ring. Tune the row and timing under `data/phase_three.json#water_combat`. Run `./verify.ps1 water_combat phase_three island_cycle poke`.
