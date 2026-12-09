---
owner_files:
  - scripts/slime_controller.gd
  - scripts/slime_interaction.gd
  - scripts/camera_follow.gd
---

# Slime (physics, impulse, jump, poke, camera)

## 1. One-line role

Soft-body character: movement impulse, jump, poke deformation, landing absorption, follow camera.

## 2. Entry and interface

- `scripts/slime_controller.gd` — physics loop, exposes `body_center() -> Vector3`.
- `scripts/slime_interaction.gd` — mouse poke via raycast.
- `scripts/camera_follow.gd` — follows `body_center()`, not node position.

## 3. Invariants

- The `SoftBody3D` node position stays at `(0,0,0)` for the entire simulation. Follow `body_center()` (vertex average), never the node transform.
- Impulse is multiplied by `total_mass`; changing mass does not alter behaviour.
- Horizontal impulse only; vertical component always zero during movement.
- No free acceleration in mid-air; gravity and solver own vertical motion.
- Poke impulse scaled by per-vertex mass (`total_mass / point_count`). Skipping this throws vertices ~153 m.
- Landing absorption is a controller impulse, not solver damping; squash depth on ordinary landings is unaffected.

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

Mesh: Ico Sphere subdiv 5 → 2562 vertices (`assets/models/make_slime.py`).

## 5. How to verify

```
python tests/run.py bounce movement landing poke push camera
```

Expected: `SUMMARY 6/6`. Key measured values: displacement > 0.3 m, cruise 1.5–4.0 m/s, jump rise > 0.15 m, poke recovery < 2 s, bounce drift < 0.15 m over 12 launches.

## 6. Known traps

- Input device must be `−1` (any device). A concrete device number passes headless tests but breaks real keyboards.
- Camera `physics_process` not `process` — visual jitter results from updating in render frame.
- `body_center()` reads vertex positions; the slime must be in the scene tree before calling it.
- `simulation_precision` × vertex count drives frame cost superlinearly; dropping subdivision is the cheapest perf lever.
