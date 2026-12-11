---
owner_files:
  - scripts/slime_controller.gd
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
- `scripts/gen/islet.gd::create_player_slime()` — creates the blue protagonist with the island physics profile for gameplay, probes and physics tests.

## 3. Invariants

- The `SoftBody3D` node position stays at `(0,0,0)` for the entire simulation. Follow `body_center()` (vertex average), never the node transform.
- The empty body's movement impulse scales with its solver mass. A swallowed ball adds solver mass while the movement impulse keeps using the unloaded mass, so cargo changes acceleration.
- Directional movement uses horizontal impulses. Phase 1 adds a downward force while the water form dives.
- Control is a velocity-target impulse, never a continuous force: fixed forces below 6 N are locked by ground static friction, above 6 N they over-penetrate.
- `slime_controller.gd` expresses desired motion as impulses only; it never writes vertex positions, so the solver stays replaceable.
- No free acceleration in mid-air; gravity and solver own vertical motion.
- Poke impulse scaled by per-vertex mass (`total_mass / point_count`). Skipping this throws vertices ~153 m.
- Landing absorption is a controller impulse, not solver damping; squash depth on ordinary landings is unaffected.
- `get_point_transform(i)` returns **world** space. `body_center()` averages it and falls back to `global_position` only when the mesh has no points.
- The island spawns the blue slime from `scenes/tunable_slime.tscn`. Its opaque water-facing shader shares the face, bubbles and gel highlights with the lakeshore shader. The water pass reads the blue slime from the opaque scene buffer and applies its own tint and refraction below the waterline.
- `water_surface_crossed(at, velocity)` uses the lowest sampled mesh point. Entry latches at 6.5 cm below mean water level and exit at 2.5 cm below it. The event carries the contact XZ and signed body velocity for crossings faster than 0.8 m/s.

## 4. Tunables (project physics settings + scene parameters)

| Parameter | Current value | Role |
|---|---|---|
| `simulation_precision` | 5 | Solver iterations; main stability/cost knob |
| `total_mass` | 1.0 kg | Scales all impulse calculations |
| `linear_stiffness` | 0.5 | Shape recovery |
| `pressure_coefficient` | 4.0 | Volume retention (1.0 → pancake at rest height 0.363 m) |
| `damping_coefficient` | 0.05 | Jitter suppression |
| `acceleration` | 30 m/s² | Per-frame velocity cap = `accel × delta` |
| `target_speed` | 2.2 m/s | Cruise speed |
| `jump_impulse` | 4.0 N·s | Gives ~0.93 m rise |
| `landing_restitution` | 0.15 | 0 = dead stop, 1 = solver unchanged |
| `ground_ray_length` | 0.65 m | Shorter → false airborne on deform |
| `poke_target_speed` | 2.0 m/s | Dent depth ~9.2 cm, recovers in ~1.5 s |
| `ground_friction` | 0.3 | Lower → skating; higher → box stuck |

Water interaction (`data/environment.json` → `water`):

| Key | Current value | Role |
|---|---|---|
| `level` | 0.0 | Surface height; the slime floats at it |
| `density` | 0.62 | Default slime density relative to water. Each slime can set its own `relative_density`. A value of zero on the node uses the default. |
| `buoyancy_gain` | 1.0 | Multiplier on the Archimedes force |
| `drag` | 1.8 | Linear drag, applied per unit of submerged volume |
| `pressure` | 4.0 | Forced onto `pressure_coefficient` in `_ready()`; must stay at the scene value or poke/push regress |

Buoyancy uses the density ratio independently of solver mass. At unit gain, a higher ratio gives a lower float height and ratios above 1.0 sink. The headless density check compares independently configured slimes at the same solver mass.

The island cargo prototype uses one equivalent displaced volume for the loaded body. The ball's mass and volume each contribute once while it is carried. After release, the ball's own rigid-body water forces resume. Elastic cargo raises the first-impact rebound allowance.

After the entry animation, the carried ball has its own world-space velocity. Gravity and gel drag move it until it contacts the current soft-body triangles. The contact response uses the wall's local velocity, so a moving or deforming patch can push the ball and make it bounce. An impact also pushes the surrounding soft-body points outward. The strongest impact each tick drives that response, scaled by cargo mass and capped per point. When a squeeze leaves insufficient room, the shader draws a smaller ball until there is room again.

Measured: `submerged_fraction=0.6059`, centre y `−0.109`, residual speed `0.026 m/s` after 5 s. Identical float height at 60 Hz and 120 Hz.

Mesh: Ico Sphere subdiv 5 → 2562 vertices (`assets/models/make_slime.py`). Volume 0.52247 m³, surface area 3.13782 m², both derived from `surface_get_arrays(0)`.

## 5. How to verify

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

Launch `./run-slime.ps1 -Phase2` to preview the backpack and Energy HUD on the same course.
Tab pauses the course and opens the inventory. Energy displays the current and maximum volume
as points. `python tests/run.py phase_two_inventory` exercises the preview.

Run the main island for the cargo prototype. E swallows the nearest reachable ball. Turn or land to see it shift inside the gel and press against the shell. Compare the stone and wood balls. Q releases the ball in the horizontal look direction with a slight upward lift. 8 repeats the same dry drop with the current cargo. `python tests/run.py slime_cargo` checks the playable entry, two-way impacts inside the deforming shell, inertia, underwater release and repeatable drops.

The lakeshore demo and crawl playground use the tunable slime. Hold Space
to compress the body, then release to jump. The default charge takes 0.65 s
and targets 2.0 m/s for a tap or 4.2 m/s at full charge. Tab opens the physics
panel. Its Jump page applies adjustments immediately and can save them for
the next launch. On the obstacle course, movement uses dual-anchor crawling
by default, Ctrl squeezes the body, and Shift switches to rolling while held.

The island uses its own stiffness and damping, an immediate jump and the water physics described above. The gameplay and water probe both spawn the character through the island generator.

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
- Per-point hydrostatic buoyancy (`-ρ g A_i h_i n_i`) stretches this soft body to 1.86× its rest height. The stretch feeds back into the displaced-volume integral, so the body never floats: it descends at 0.54 m/s with `V_sub/V = 1.85`. `apply_central_force` and `apply_central_impulse` on `SoftBody3D` produce no motion in this project. Buoyancy is therefore an equivalent-sphere integral spread evenly over every point, which translates without deforming.
- `pressure_coefficient` below 4.0 lets the body flatten; 12.0 stiffens it enough that poke recovery and push damping fail their tests.
