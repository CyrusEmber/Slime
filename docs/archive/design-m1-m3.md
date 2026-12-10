# Design record — M1 to M3

> Extracted from `DESIGN.md` v0.4 on 2026-12-10: sections 3, 4, 6 and 8 of the
> original document — the phase-two physics validation, the phase-three feature
> slate, the project-management plan and the change log.
>
> Kept for provenance. Dates, revisions and measured values are unchanged.
> Still-active constraints were moved to their owning pages before this move:
> the control/physics separation and the velocity-target rule live in
> `docs/modules/slime.md`; the single development loop lives in
> `docs/playbook.md`.

---

## 3. Phase two: physics validation (top priority)

> Reached. Acceptance values and measured numbers live in `docs/modules/slime.md`. This section records the original plan only.

### 3.1 Scene contents

`scenes/test_room.tscn`, four things only:

```
TestRoom (Node3D)
├── WorldEnvironment      # basic ambient so the body is readable
├── DirectionalLight3D
├── Camera3D              # third-person follow and mouse orbit
├── Ground (StaticBody3D + CollisionShape3D + MeshInstance3D)   # plane
├── Slime (SoftBody3D)    # sphere
└── Box (RigidBody3D)     # 1 m cube for interaction tests
```

### 3.2 Starting point for `SoftBody3D`

Mesh requirement: **even subdivision, no interior structure**. UV Sphere or Ico Sphere in Blender, roughly 1k–3k vertices. Too coarse cannot deform locally; too fine tanks the frame rate.

Starting values (tuning starts, not conclusions):

| Parameter | Start | Role |
| --- | --- | --- |
| `simulation_precision` | 5 | Solver iterations; main stability/cost knob |
| `total_mass` | 1.0 | Mass |
| `linear_stiffness` | 0.5 | Shape recovery strength |
| `pressure_coefficient` | start 1.0 (0–10+) | Main volume-retention knob |
| `damping_coefficient` | 0.01–0.1 | Jitter suppression |
| `drag` | 0 | Air resistance, off for now |
| `collision_layer/mask` | Collide with ground and box | Must be set explicitly |
| Collision margin | Slightly above default | Reduces penetration |

### 3.3 Six tests

| # | Test | Method | Watch for |
| --- | --- | --- | --- |
| 1 | Free fall | Drop from 2 m, no initial velocity | Stable fall, no self-jitter |
| 2 | Landing compression | Frame-by-frame at impact | Readable squash vs. hard as stone |
| 3 | Elastic recovery | Return to rest after compression | Overshoot, permanent deformation |
| 4 | Repeated collisions | Bounce 10+ times | Error accumulation, energy explosion or death |
| 5 | Volume retention | Rest, compressed, stretched | Collapse into a pancake, or swelling |
| 6 | Box interaction | Slime slams or pushes a `RigidBody3D` box | Force transfer sensible; box not launched, not immovable |

### 3.4 Acceptance

- Deformation **visible to the eye**: squash on landing, visible elastic recovery.
- Simulation **stable**: 30 s at rest with no jitter, drift or slow collapse.
- No obvious penetration: no interpenetration with ground or box.
- No anomalous collapse: volume stays within an acceptable range (exact conservation not required).
- Frame rate acceptable: one slime + simple scene runs steadily.

**No character control and no art until this passes.** If it fails, go to the decision table in section 5; at most two tuning rounds, then consider replacing the approach.

### 3.5 Known risks (stated up front so they are not mistaken for "wrong architecture")

- `SoftBody3D` is a simplified position-based implementation; **volume retention is inherently weak**, and `pressure_coefficient` only mitigates it.
- Soft-vs-soft and self-collision support is limited; do not count on slimes colliding with each other.
- High subdivision + high `simulation_precision` is the main performance trap.
- Jolt mainly improves rigid-body stability and speed; its benefit for the `SoftBody3D` solver is limited. Do not expect Jolt to fix soft-body deformation.

---

### 3.6 Measured record for the six tests (2026-12-08, Godot 4.7.2 / Jolt / 2562 vertices)

Parameters: `simulation_precision=5`, `total_mass=1.0`, `linear_stiffness=0.5`, `pressure_coefficient=4.0`, `damping_coefficient=0.05`, ground friction 0.3.

| # | Test | Result | Verdict |
| --- | --- | --- | --- |
| 1 | Free fall | 2 m descent continuous, no self-jitter | Pass |
| 2 | Landing compression | Height 1.00 → 0.66 (34% squash), clearly visible | Pass |
| 3 | Elastic recovery | Converges to rest within 12 s, no permanent deformation (hover height stable) | Pass |
| 4 | Repeated collisions | 12 impacts, vertex height 0.875–1.268; first four mean 1.118, last four 1.075, drift −0.044 | Pass |
| 5 | Volume retention | Rest height 0.66, no collapse, no swelling | Pass (flattening is a known limit) |
| 6 | Box interaction | Slam: box moves 0.08 m, peak 0.50 m/s. Push for 3.2 s: box moves 3.25 m, peak 0.87 m/s, penetration 3.2 cm | Pass |

Reproduction commands (repo root):

```
Godot_v4.7.2-stable_mono_win64_console.exe --headless --script res://tests/test_bounce.gd
Godot_v4.7.2-stable_mono_win64_console.exe --headless --script res://tests/test_box_interaction.gd
```

Findings that shaped the implementation:

- At `pressure_coefficient=1.0` the rest height is only 0.363 (a pancake); 4.0 is a usable starting point, and from 6.0 slight penetration and long-term oscillation appear.
- Ground restitution (`bounce=0.95`) produces no real rebound against the soft body; the impact is absorbed by deformation. Repeated collisions need an external driver to repeat.
- Raising `simulation_precision` from 5 to 10 only moved box-push penetration from 0.136 to 0.139, confirming the 3.5 warning: precision is not the fix for soft-body penetration.
- Force-driven movement is locked by static friction (5 N cannot move the 1 kg box or the slime itself); at 6 N penetration is 8 cm, at 8 N it is 13.6 cm. Character control must apply impulses toward a velocity target, not a continuous fixed force.

## 4. Phase three: game features (in order, one at a time)

| # | Feature | Acceptance | Files |
| --- | --- | --- | --- |
| 1 | Slime movement | Moves forward/back/left/right, body leans and trails while moving | `slime_controller.gd` |
| 2 | Jump | Charge → launch → land, with compression feedback on landing | `slime_controller.gd` |
| 3 | Camera | Smooth third-person follow, no wall clipping, no jitter | camera script |
| 4 | Local deformation | Mouse poke creates a local dent that springs back | `slime_interaction.gd` |
| 5 | Environment interaction | Pushes `RigidBody` objects | `slime_interaction.gd` |
| 6 | Visuals | Cute, translucent, jelly-like (basic material is enough) | `assets/materials/` |
| 7 | Audio feedback | Collision and bounce sounds | `assets/audio/` |

### 4.1 Measured record for game features (2026-12-08)

Use WASD or the arrow keys to move relative to the camera, Space to jump, mouse movement to orbit, and left-click to poke. Control is **velocity-target impulse** (force-driven control is locked by ground static friction, see 3.6).

| # | Feature | Measured | Verdict |
| --- | --- | --- | --- |
| 1 | Movement | 4.13 m in 2 s held, cruise 2.11 m/s, body trails while moving | Pass |
| 2 | Jump | 0.93 m rise, visible landing compression, no charge phase (simplified) | Pass |
| 3 | Camera | Follows at 5.8 m, slime stays in frame for the whole run, max per-frame camera move 0.072 m, no jitter | Pass |
| 4 | Local poke | 9.2 cm dent, recovered within 90 frames (2.4 cm error), no explosion | Pass |
| 5 | Environment interaction | Pushes the 1 kg box 4.96 m, peak 3.03 m/s, box neither launched nor lifted, 3.4 cm penetration | Pass |
| 6 | Visuals | Translucent green plus subsurface scattering, basic jelly look | Pass (basic) |
| 7 | Audio feedback | Python generates squish/jump WAVs; landing volume scaled by impact speed, jump triggers | Pass |

Reproduction command (repo root, all headless):

```
for %f in (test_movement test_camera test_poke test_push test_bounce test_box_interaction test_audio) do @(Godot_v4.7.2-stable_mono_win64_console.exe --headless --script res://tests/%f.gd)
```

Implementation notes that cost time:

- The camera cannot read `SoftBody3D.global_position` (node transform is always zero); it must follow the vertex center, exposed as `body_center()`.
- The impulse passed to `apply_impulse(point_index, ...)` must be scaled by per-vertex mass (`total_mass / point_count`); an unscaled 4 N·s per point throws vertices 150 m away.
- `InputEventKey.device` must be −1. Writing 16 makes real keyboards fail to match the action (headless tests using `Input.action_press` bypass the problem).

**M2 reached**: section 4 items 1–5 done; the fun points are squash-and-pop, poke-and-spring-back, and pushing the box. **M3 reached**: items 6–7 done.

### 4.2 Movement model

The slime should read as a creature without a skeleton, so motion comes from deformation rather than a rigid body's momentum.

| Mode | Physical basis | Status |
| --- | --- | --- |
| Crawl / squirm | Shift contact points, shape change carries the body forward | Base movement, done |
| Bounce | Compress and release stored elastic energy | Done (jump + landing squash) |
| Absorb | Spread impact over deformation instead of returning it | Done (`landing_restitution`) |

---

## 6. Project management

### 6.1 First-version layout (only these)

```
SlimeGame/
├── scenes/
│   ├── main.tscn
│   ├── slime.tscn
│   └── test_room.tscn
├── scripts/
│   ├── slime_controller.gd
│   └── slime_interaction.gd
├── assets/
│   ├── models/
│   ├── materials/
│   └── audio/
└── project.godot
```

Split into modules only once real complexity appears (animation, UI, saves, multiple levels each becoming its own thing).

### 6.2 Single development loop

1. State **one small goal** (one sentence, verifiable).
2. Implement the **minimum feature**.
3. Run the tests.
4. Inspect the physical result (keep a screenshot or recording).
5. `git commit` (one goal, one commit).
6. Start the next goal.

### 6.3 Suggested commit sequence

| # | Goal | Example message |
| --- | --- | --- |
| 1 | Empty project + directory skeleton | `chore: init godot project skeleton` |
| 2 | Test room + ground + camera | `feat: add test room with ground and camera` |
| 3 | SoftBody3D sphere lands | `feat: add softbody slime with basic params` |
| 4 | Tune the six physics tests | `tune: slime softbody stability pass` |
| 5 | Movement | `feat: slime movement` |
| 6 | Jump | `feat: slime jump` |
| … | … | … |

### 6.4 Milestones

- **M1 physics passes**: all six tests in 3.3 pass. Otherwise go back to the section 5 table; do not advance gameplay.
- **M2 feel works**: section 4 items 1–5 done, with at least one reproducible fun point (squash-and-pop, poke-and-spring-back, and so on).
- **M3 presentation done**: section 4 items 6–7 done.

---

## 8. Change log

| Date | Version | Change |
| --- | --- | --- |
| — | v0.1 | Project kickoff; principles, tech stack, validation order |
| 2026-12-08 | v0.2 | Skeleton, Blender mesh, M1 six physics tests done; measured parameters and conclusions recorded (3.6) |
| 2026-12-08 | v0.3 | Section 4 items 1–7 done: movement, jump, camera, poke, box push, material, audio (4.1); M2 and M3 reached |
| 2026-12-08 | v0.4 | English rewrite. Movement model section (4.2). Landing restitution parameter. Tunable mesh subdivision. Rolling plan and custom-solver criteria documented |
| 2026-12-10 | v0.4 → archive | Sections 3, 4, 6 and 8 moved here; `DESIGN.md` keeps goals, principles, stack, custom-solver criteria and open questions |
