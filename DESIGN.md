# Slime Soft-Body Game — Design Document

> Version: v0.4
> Status: M1–M3 reached; rolling under evaluation
> Project path: `E:\Slime`

---

## 0. One-line goal

Build a **slime character game that feels good**: it squashes, bounces, dents when poked, and pushes objects. Physical realism serves feel; this is not a general-purpose soft-body engine.

---

## 1. Core principles

Order is fixed: **game feel → technical approach → own low-level solver**. Do not advance a level until the previous one passes.

| Principle | Practice |
| --- | --- |
| Prototype first | No complete game up front, only a playable scene |
| Prefer existing tech | Godot `SoftBody3D` + Jolt Physics |
| No over-engineering | No XPBD, FEM or volume constraints ahead of need |
| Physics first | Validate that real soft-body deformation holds up |
| Feel first | Make the slime fun before chasing precision |
| Small iterations | One core feature at a time, commit when done |
| Stay replaceable | Decouple simulation from character control so either can be swapped |

**Anti-patterns (explicitly forbidden)**:

- Designing a perfect architecture, plugin framework or event bus up front.
- Writing a custom soft-body solver up front.
- Final art, shaders or audio mixing up front.
- Reserving abstraction layers for "might be useful later".

---

## 2. Tech stack

### 2.1 Phase-one selection

| Item | Choice | Note |
| --- | --- | --- |
| Engine | Godot 4.6 stable | Lock to the installed minor version |
| Renderer | Forward+ | Needs soft body and quality materials; not Compatibility |
| Language | GDScript | No C# or GDExtension yet |
| Physics | Jolt Physics | `physics/3d/physics_engine = "Jolt Physics"` |
| Soft body | `SoftBody3D` | Built-in option |
| Modeling | Blender | Sphere only, subdivision as the main knob |
| Version control | Git | Small commits |
| AI assistance | Codex / ChatGPT | API lookup and boilerplate |

### 2.2 Deliberately excluded

- Custom XPBD solver
- C++ GDExtension
- ONNX / reinforcement learning
- Complex shaders (basic translucency only)
- Multiplayer
- Heavy frameworks (state-machine framework, DI, ECS)

**Admission rule**: a technology enters only when the decision table in section 5 points at it, and only with the specific validated failure it solves attached.

---

## 3. Phase two: physics validation (top priority)

### 3.1 Scene contents

`scenes/test_room.tscn`, four things only:

```
TestRoom (Node3D)
├── WorldEnvironment      # basic ambient so the body is readable
├── DirectionalLight3D
├── Camera3D              # fixed rig, orthographic or 45° oblique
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

**Control/physics separation**: `slime_controller.gd` only expresses *desired motion* and acts on `SoftBody3D` through displacement or forces; it never rewrites vertices. That way, swapping the physics implementation later does not require rewriting control logic.

### 4.1 Measured record for game features (2026-12-08)

Input: WASD / arrow keys to move, Space to jump, left mouse button to poke. Control is **velocity-target impulse** (force-driven control is locked by ground static friction, see 3.6).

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
| Roll | Shift the center of mass and rotate the body, gaining speed downhill | Not implemented; see `docs/plan-spin-roll.md` |

Rolling is the only capability the built-in solver structurally cannot express: `SoftBody3D` has no torque, no angular velocity, and ignores the node transform. Before paying for a custom solver, validate a scripted spin field. The full plan, the playground layout and the fallback criteria live in `docs/plan-spin-roll.md`; the one-line fallback is a custom XPBD solver with shape matching and rotation extraction, entered only under the conditions in section 5.

---

## 5. Phase four: when to write your own XPBD

**Default answer: don't.** Locate the symptom, then follow the table.

| Symptom | Order of handling |
| --- | --- |
| Deformation not obvious enough | Tune `linear_stiffness`, mesh subdivision, precision |
| Body collapses easily | Tune `pressure_coefficient`, precision, mesh quality |
| Local poke looks wrong | Try custom local constraints / local displacement first, then custom constraints |
| Volume cannot be retained | Study a volume constraint (an approximation in GDScript is acceptable first) |
| Collision unstable | Improve collision shape, margin, solver parameters, timestep |
| Built-in system hits a fundamental limit | Only then evaluate a custom XPBD |

**Admission criteria for a custom solver (all must hold)**:

1. A clear, reproducible failure case exists, and every remedy above has been exhausted.
2. That failure directly affects a feature already accepted in section 4.
3. Acceptance criteria for the custom approach can be written (otherwise there is no way to judge whether it is worth it).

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

Split into modules only once real complexity appears (animation, UI, saves, multiple levels each becoming its own thing). **No shared module before there is a second consumer.**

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

## 7. Open questions

- Final mesh subdivision (decide after measuring frame rate; the generator now takes it as an argument).
- How `SoftBody3D` and Jolt actually behave together in the current version (must be measured, not assumed).
- Whether a scripted spin field reads as rolling, or a rigid proxy is required (see `docs/plan-spin-roll.md`).
- How the camera should handle collisions.
- Whether per-point pinning (`set_point_pinned`) is usable for crawl anchors in 4.7.

---

## 8. Change log

| Date | Version | Change |
| --- | --- | --- |
| — | v0.1 | Project kickoff; principles, tech stack, validation order |
| 2026-12-08 | v0.2 | Skeleton, Blender mesh, M1 six physics tests done; measured parameters and conclusions recorded (3.6) |
| 2026-12-08 | v0.3 | Section 4 items 1–7 done: movement, jump, camera, poke, box push, material, audio (4.1); M2 and M3 reached |
| 2026-12-08 | v0.4 | English rewrite. Movement model section (4.2). Landing restitution parameter. Tunable mesh subdivision. Rolling plan and custom-solver criteria documented |
