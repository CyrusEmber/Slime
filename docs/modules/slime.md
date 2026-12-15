---
owner_files:
  - scripts/slime_controller.gd
  - scripts/slime_anchor_crawl.gd
  - scripts/slime_appearance.gd
  - scripts/slime_interaction.gd
  - scripts/slime_cargo.gd
  - scripts/slime_cargo_motion.gd
  - scripts/camera_follow.gd
  - assets/shaders/slime_jelly.gdshader
  - assets/shaders/slime_jelly.gdshaderinc
  - assets/shaders/slime_jelly_water.gdshader
---

# Slime (physics, impulse, jump, poke, camera)

## 1. One-line role

Soft-body character: movement impulse, jump, poke deformation, landing absorption, follow camera.

## 2. Entry and interface

- `scripts/slime_controller.gd` — physics loop, exposes `body_center() -> Vector3`.
- `scripts/slime_interaction.gd` — mouse poke via raycast.
- `scripts/camera_follow.gd` — follows `body_center()`, not node position.
- The island camera ignores the transparent tunnel roof for visibility only. Solid obstacles shorten the camera distance immediately. After clearing an edge, the camera recovers up to 12 m/s. Check the box-to-tunnel approach with `./verify.ps1 tunnel_camera`.
- `scripts/gen/islet.gd::create_player_slime()` — creates the blue slime for the shore fixture and physics probes. Gameplay uses `scripts/slime_forms/water.gd` with `data/slime_forms/water.json#body.pressure`.

## 3. Invariants

- The `SoftBody3D` node position stays at `(0,0,0)` for the entire simulation. Follow `body_center()` (vertex average), never the node transform.
- The empty body's movement impulse scales with its solver mass. A swallowed ball adds solver mass while the movement impulse keeps using the unloaded mass, so cargo changes acceleration.
- Directional movement uses horizontal impulses. Phase 1 adds a downward force while the water form dives.
- Control is a velocity-target impulse, never a continuous force: fixed forces below 6 N are locked by ground static friction, above 6 N they over-penetrate.
- The controller applies movement impulses. On the graphical island [Crest skin contact](../../scripts/environment/crest_skin.gd) clips the deformed mesh against an incident plane fitted from the centre and waterline. It distributes lift through the buoyancy centre, applies drag on the wet skin and measures dive input separately. Headless and comparison fixtures retain their existing force paths.
- In Forward+ a returning wake can lift and shear the visible floating gel through the per-instance `wake_plane` shader parameter. The measured soft-body points, camera target and movement impulses stay independent of this effect. See [Water](water.md#ripples-and-motion).
- No free acceleration in mid-air; gravity and solver own vertical motion.
- Poke impulse scaled by per-vertex mass (`total_mass / point_count`). Skipping this throws vertices ~153 m.
- Landing absorption is a controller impulse, not solver damping; squash depth on ordinary landings is unaffected.
- `get_point_transform(i)` returns **world** space. `body_center()` averages it and falls back to `global_position` only when the mesh has no points.
- The playable water form uses `assets/models/slime_soft.obj`, one subdivision below the original ball (642 positions, 729 render vertices, 1,280 triangles). The shore and test-room presets keep the original ball. During simulation, count the cached surface weights including UV seams. Reading the whole deforming mesh each tick can stall the physics loop.
- The playable water profile starts at pressure 7.5. Each of the 1,920 welded edges resists inward bends beyond 20 degrees. This impulse remains active in narrow passages. During Ctrl squeeze the lateral width controls pressure and crawl smoothing. Between 100% and 75% of resting diameter the pressure cap falls to 3.25 and smoothing returns to its original strength. Releasing Ctrl restores the configured pressure. Check `./verify.ps1 water_folds phase_one_slot tunnel_camera phase_three_loop` after tuning. Repeat the tunnel run in Forward+ because the exact fold counts can differ from headless.
- Under a low static roof, Ctrl keeps crawl speed while the added compression fades. Steering into a static side wall slows the approach and spreads the contact side along the wall. Releasing input lets the shell round out. Run `./verify.ps1 tunnel_side` to check contact span, lateral travel, reversal and volume retention.
- Jolt uses a project-wide soft body point radius of 0.029 m. On Godot 4.7.2 the water form reattaches to its space once before its first step to apply that radius. Recheck this workaround on engine upgrades with `phase_one_water` (3 cm floor seam and jump) and `phase_one_slot` (intentional squeeze).
- The shore fixture spawns the blue slime from `data/presets/tunable_slime.json`. Its opaque water-facing shader shares the face, bubbles and gel highlights with the lakeshore shader. The water pass reads the blue slime from the opaque scene buffer and applies its own tint and refraction below the waterline.
- `water_surface_crossed(at, velocity)` uses the lowest sampled mesh point. Entry latches at 6.5 cm below the sampled water level and exit at 2.5 cm below it. The event carries the contact XZ and signed body velocity for crossings faster than 0.8 m/s.

## 4. Tunables (project physics settings + scene parameters)

| Parameter | Current value | Role |
|---|---|---|
| `simulation_precision` | 5 | Solver iterations; main stability/cost knob |
| `total_mass` | 1.0 kg | Scales all impulse calculations |
| `linear_stiffness` | 0.5 | Shape recovery |
| `pressure_coefficient` | 4.0 | Volume retention (1.0 → pancake at rest height 0.363 m) |
| `damping_coefficient` | 0.05 | Jitter suppression |
| `accel` | 30 m/s² | Per-frame velocity cap = `accel × delta` |
| `target_speed` | 2.2 m/s | Cruise speed |
| `jump_impulse` | 4.0 N·s | Gives ~0.93 m rise |
| `landing_restitution` | 0.15 | 0 = dead stop, 1 = solver unchanged |
| Island ground reach | 0.65 m | Shorter → false airborne on deform |
| `poke_target_speed` | 2.0 m/s | Dent depth ~9.2 cm, recovers in ~1.5 s |
| `ground_friction` | 0.3 | Lower → skating; higher → box stuck |

Water interaction (`data/environment.json` → `water`):

| Key | Current value | Role |
|---|---|---|
| `level` | 0.0 | Surface height; the slime floats at it |
| `density` | 0.62 | Default slime density relative to water. Each slime can set its own `relative_density`. A value of zero on the node uses the default. |
| `buoyancy_gain` | 1.0 | Legacy multiplier on the Archimedes force |
| `drag` | 1.8 | Linear drag, applied per unit of submerged volume |
| `pressure` | 4.0 | Forced onto `pressure_coefficient` in `_ready()`; must stay at the scene value or poke/push regress |

The graphical island uses the signed volume and first moment of clipped triangles. A uniform vertical load with a linear correction preserves the roll and pitch moments without applying normal pressure to the gel. Full immersion retains lift and drag with no waterline. Cargo adds its volume times the measured wet fraction. The solver mass already includes its mass. Flat courses and the analytic fallback retain equivalent-radius immersion. The headless density check compares independently configured slimes at the same solver mass.

The island cargo prototype uses one equivalent displaced volume for the loaded body. The ball's mass and volume each contribute once while it is carried. After release, the ball's own rigid-body water forces resume. Elastic cargo raises the first-impact rebound allowance.

After the entry animation, the carried ball has its own world-space velocity. Gravity and gel drag move it until it contacts the current soft-body triangles. The contact response uses the wall's local velocity, so a moving or deforming patch can push the ball and make it bounce. An impact also pushes the surrounding soft-body points outward. The strongest impact each tick drives that response, scaled by cargo mass and capped per point. When a squeeze leaves insufficient room, the shader draws a smaller ball until there is room again.

Measured: `submerged_fraction=0.6059`, centre y `−0.109`, residual speed `0.026 m/s` after 5 s. Identical float height at 60 Hz and 120 Hz.

Mesh: Ico Sphere subdiv 5 → 2562 vertices (`assets/models/make_slime.py`). Volume 0.52247 m³, surface area 3.13782 m², both derived from `surface_get_arrays(0)`.

## 5. How to verify

See [Forms and courses](forms.md) for switching, diving and stone behavior. See [Inventory](inventory.md) for the backpack, energy and kiln.

In `play_test`, Tab opens the right-hand GM panel in any form without pausing movement or jumps. Choose an unlocked form directly. Pressure and damping preview live, and Reset restores the profile pressure. Save Settings persists the body values. Changing precision, stiffness or base mass also rebuilds the water body. Jump has its own save button. The base mass excludes volume and cargo. Water overrides persist in the `water_slime` section of `user://slime_physics.cfg` across form changes and restarts. Engine and tick rate remain project-wide. Run `./verify.ps1 water_menu` to check the menu with a temporary save file.

The shore fixture exercises the cargo prototype. E swallows the nearest reachable ball. Turn or land to see it shift inside the gel and press against the shell. Compare the stone and wood balls. Q releases the ball in the horizontal look direction with a slight upward lift. 8 repeats the same dry drop with the current cargo. `python tests/run.py slime_cargo` checks the shore fixture, two-way impacts inside the deforming shell, inertia, underwater release and repeatable drops.

The lakeshore demo and crawl playground use the tunable slime. Hold Space
to compress the body, then release to jump. The default charge takes 0.65 s
and targets 2.0 m/s for a tap or 4.2 m/s at full charge. Tab opens the physics
panel. Its Jump page applies adjustments immediately and can save them for
the next launch. On the obstacle course, movement uses dual-anchor crawling
by default, Ctrl squeezes the body, and Shift switches to rolling while held.

The shore fixture uses its own stiffness and damping, an immediate jump and the water physics described above. See [Forms](forms.md) for the playable island.

```
python tests/run.py bounce movement landing poke push camera buoyancy splash
```

The landing test uses the island slime on the test-room floor. Key measured values include displacement > 0.3 m, cruise 1.5–4.0 m/s, tap jump rise > 0.15 m, poke recovery < 2 s, bounce drift < 0.15 m over 12 launches, and submerged fraction 0.62 ± 10%.

Frame-rate check: `SLIME_DOUBLE_TICKS=1` doubles `physics_ticks_per_second` inside `tests/test_buoyancy.gd`.

## 6. Known traps

- Input device must be `−1` (any device). A concrete device number passes headless tests but breaks real keyboards.
- Camera `physics_process` not `process` — visual jitter results from updating in render frame.
- `body_center()` reads vertex positions; the slime must be in the scene tree before calling it.
- `simulation_precision` × vertex count drives frame cost superlinearly; dropping subdivision is the cheapest perf lever.
- Per-point hydrostatic buoyancy (`-ρ g A_i h_i n_i`) stretches this soft body to 1.86× its rest height. The stretch feeds back into the displaced-volume integral, so the body never floats: it descends at 0.54 m/s with `V_sub/V = 1.85`. Use `apply_central_impulse` for movement, jumping and handoff velocity. For sustained buoyancy use an equivalent-sphere integral spread evenly over every point, which translates without deforming.
- `pressure_coefficient` below 4.0 lets the body flatten; 12.0 stiffens it enough that poke recovery and push damping fail their tests.
