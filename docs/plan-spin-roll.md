# Plan: Scripted Spin Roll (Option 1)

> Status: proposed. No code written for this plan yet.
> Related: `DESIGN.md` §4, `docs/implementation.md` §2.
> Prerequisite: `landing_restitution` and tunable mesh density are already in the controller.

## 1. Why this plan

The slime needs rolling, and `SoftBody3D` cannot store angular momentum: no torque API, no angular velocity readout, node transform ignored. Before paying for a custom solver, prove whether fed spin reads as rolling. This plan answers that with one controller feature and one playground scene.

## 2. Goal

- Hold a roll key: the body rotates and converts spin into ground travel through friction.
- Roll downhill and accumulate speed without extra input.
- Keep squash, dent, bounce and push behavior unchanged when not rolling.

## 3. Non-goals

- No conservation of angular momentum (no spin in mid-air, no spin state after landing).
- No rigid/soft state swap.
- No custom solver. That is the fallback in §9.
- No true center-of-mass shift. Lean is visual, produced by the impulse distribution.

## 4. Model

Rolling is a per-point **velocity target**:

```
axis    = UP × move_dir            (horizontal, perpendicular to travel)
tangent = axis × (p − center)      (linear speed direction for a point at p)
target  = tangent * roll_speed     (m/s at the surface)
```

Each physics frame, for every vertex `i`:

1. `p = get_point_transform(i)`, `vel_i = (p − prev_p[i]) / delta`.
2. `dv_i = (target_i − vel_i)`, clamped to `roll_accel * delta`.
3. `apply_impulse(i, dv_i * point_mass)`.

Ground friction then converts the surface velocity into translation, which is the physical reason a ball rolls. Because the body keeps spinning only while fed, `roll_speed` is a target, not stored momentum.

Stability rules:

- Shrink `target_i` for points inside the contact band (`p.y < lowest + contact_band`) by `roll_grip`, so contact points are not driven into the floor.
- Never let per-point `dv_i` exceed the clamp; a fat impulse on a 0.0004 kg point is an explosion.
- Store `prev_p` once per frame; reuse it for the center computation instead of iterating twice.

## 5. Implementation steps

| # | Step | File | Done when |
| --- | --- | --- | --- |
| 1 | Add `roll` input action, physical keycode 4194325 (Shift), device −1 | `project.godot` | Headless `Input.action_press("roll")` and real Shift both work |
| 2 | Add exports: `roll_speed` (rim surface speed, m/s, start 6.0), `roll_accel` (start 40.0), `roll_grip` (0–1, start 0.4), `contact_band` (start 0.05) | `scripts/slime_controller.gd` | Inspector shows all four, defaults playable |
| 3 | Cache per-point positions, reuse for `_point_center()` | `scripts/slime_controller.gd` | Existing movement/poke/push tests still pass |
| 4 | Implement `_handle_roll(delta)`: build axis from `move_dir`, per-point velocity target, clamp, impulse | `scripts/slime_controller.gd` | Pressing roll while moving spins the body and does not launch it |
| 5 | Blend with ground movement: while rolling, scale `target_speed` by `roll_target_scale` (start 0.3) so friction, not impulse, produces travel | `scripts/slime_controller.gd` | Rolled travel is faster than unrolled travel on slope, similar on flat |
| 6 | Reset spin when roll key released or airborne for > 0.15 s | `scripts/slime_controller.gd` | No spin with no input; no spin while falling |
| 7 | Reset key `R` reloads the playground | `scripts/playground.gd` | One keypress returns the slime to the start pad |
| 8 | Debug label: speed, height, on_ground, rolling flag | `scripts/debug_hud.gd` | Values readable while playing |

## 6. Playground

New `scenes/playground.tscn`, ground 80 × 40 m, sun, same camera rig. `test_room.tscn` stays untouched because the eight headless tests depend on its exact layout.

| # | Station | x | Geometry | Experiment |
| --- | --- | --- | --- | --- |
| 1 | Start pad | 0 | Flat 6 × 6 | Baseline speed, no spin at rest |
| 2 | Drop ledge | 8 | 3 m platform with stairs | Impact absorption, bounce count, settle time |
| 3 | Low wall | 16 | 0.4 m wall, 4 m wide | Bounce over it with jump + elastic release |
| 4 | Squeeze slot | 24 | Two blocks, 0.55 m gap | Squash to pass; recover on exit |
| 5 | Crawl tunnel | 32 | 0.45 m ceiling, 5 m long | Stretch/flatten, crawl speed |
| 6 | Roll slope | 42 | 15° ramp, 12 m, ending in a basin | Roll downhill from rest, read top speed |
| 7 | Step | 54 | 0.25 m step | Momentum climb with and without roll |
| 8 | Ramp repeat | 62 | 8° ramp | Compare roll vs squirm uphill cost |

Manual acceptance per station:

- Drop: no more than two rebounds, settle under 1.5 s, penetration unseen.
- Wall: clears at 0.4 m with jump; no bounce-through.
- Slot: passes without mesh error or launch on exit.
- Tunnel: passes at crawl speed, no popping.
- Slope: accelerates from rest to ≥ 4 m/s within 4 s; visible rotation consistent with travel.
- Step: climbs at speed ≥ 1.8 m/s.
- Ramp: roll climbs farther than squirm for the same run-up.

## 7. Automated verification

`tests/test_roll.gd` (headless, flat ground via `test_room.tscn`):

- Rolling with no direction input produces no translation (< 0.05 m in 60 frames).
- Rolling with direction reaches cruise ≥ 2.0 m/s and travel ≥ 0.3 m.
- Tangential vertex speed around the center exceeds 0.5 m/s while rolling, and decays to < 0.1 m/s within 20 frames after release.
- Max vertex radius stays within 1.5 m of the center (no explosion).
- Worst penetration < 0.05 m.

`tests/test_roll_slope.gd` (headless, ground rotated 15° built in code):

- From rest with roll held, speed ≥ 4 m/s within 4 s.
- Without roll, speed stays below the roll case by at least 1 m/s.
- No penetration above 0.05 m.

## 8. Order of work

1. Steps 1–4, then `test_roll.gd` on flat ground. Tune `roll_speed`, `roll_accel`.
2. Steps 5–6, re-run existing movement/push/bounce tests.
3. Playground (steps 7–8) and slope test.
4. Manual pass through all eight stations, record numbers in `docs/implementation.md`.

## 9. Stop conditions

Abandon this path and go to the fallback if, after two tuning rounds:

- Rotation reads as wobble or slide rather than rolling at any `roll_speed`;
- Slope acceleration needs `roll_speed` high enough to shear vertices (radius drift > 1.5 m);
- Rolled travel cannot exceed squirm travel on a 15° slope.

## 10. Fallback: Option 3, one line

If the spin field fails, replace `SoftBody3D` with a custom XPBD solver using shape matching with rotation extraction (plus vertex friction and self-collision), and port the controller to it — only after writing reproducible failure cases and acceptance criteria, per `DESIGN.md` §5.
