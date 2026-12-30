# ECS 3.0 implementation

> Historical 3.0 record. [4.0 design](design.md) and [4.0 tasks](tasks.md) supersede the rollout and version dependencies below. Prior measurements keep their original scope.

## Parallel work with 2.0

The previous plan allowed isolated work. Follow the [2.0 rollout](v2-tasks.md) for shared files. A handoff fixes the current behavior and integration point for one module. A verified fallback is sufficient if a candidate remains off. Unrelated terrain work and the full G2 release run do not block 3.0.

| 3.0 can do now in separate files or worktrees | 2.0 keeps ownership until handoff | 3.0 integration after handoff |
| --- | --- | --- |
| Draft grouped field descriptors and permission fixtures against a fixed layout. | Native store, query and binding changes in `slime_ecs.*`, `slime_activity_steps.cpp` and `runtime.gd`. Coordinate callers touched by M1f/g, M2b, M3, M4 and G1b.2. | B changes the shared API once. Retest affected callers before switching defaults. |
| Map koi and swan fields and prepare recorded mixed reads. | M2c and G1b.3 own lake membership, target filtering and pose checks. Keep koi fixed for their comparisons. | B migrates koi first and fixes that result before swans. |
| Extract input conversion in isolation, feed recorded companion goals to the same sample and build the crowd fixture. | G1b.2 owns binding lifetime. M3 owns companion decisions and actor scheduling. M1f/g own clock delivery in ActorLOD. | C connects the live driver. E and F consume existing activity decisions. |
| Try checked movement on frozen terrain and neighbor inputs. Prepare spatial and item transfer cases from existing rules. | M2b owns sleep and wake behavior. M3 owns production orders. M4 owns flight and crop cycle comparisons. | D, E and G integrate only after the corresponding consumers are stable. |

Use separate builds for exploratory work. Run performance comparisons one at a time on an idle machine. Discard results if another workload interferes or the baseline changes.

## A. Establish the handoff

- **Transferred to V3-A1** Record the revision, flags, seed, active writer and fallback for each touched module as it becomes available. Reuse [2.0 execution rules](specs/entity-execution/spec.md) and existing fixtures throughout.

Parallel checks used the working tree based on `ed11cf2` with local 2.0 edits, the existing Godot 4.7.2 build and default ECS flags. Repeat comparisons on the handed-off build. Run `./verify.ps1 lake_fields slime_drivers slime_claims slime_crowd` for these isolated cases. They do not close the integrated demonstrations.

## B. Separate membership and fields

- **Recorded** B0 Map all 14 values and [replay mixed lake reads](../../../tests/test_lake_fields.gd). Use the current scalar kernel as the reference, including a query with speed access denied a position write.
- **Transferred to V3-B1** After the store handoff, separate [IDs, columns and permissions](v3-design.md#storage-and-query-boundary). Check a field beyond bit 63 alongside legacy cases in [native_ecs](../../../tests/test_native_ecs.gd).
- **Transferred to V3-B2** After B1 and the lake handoff, migrate [koi then swans](v3-design.md#proof-of-reuse). Reuse [biome_lake](../../../tests/test_biome_lake.gd) for mixed reads and events.

## C. Share one body between drivers

- **Recorded** C0 Extract [motion input](../../../scripts/slime/motion_input.gd) for XPBD and stone. [Drive two cages](../../../tests/test_slime_drivers.gd) independently, swap and return sources, drop stale goals and cancel uncommitted charges. Device input remains the game default.
- **Recorded** C0a Use the G1b.2 view lifetime rules for [control transfer](../../../scripts/slime_forms/control_transfer.gd). Exercise the real player key, a logical companion, a rebound view, a foreign world and a rebuilt stone form in the isolated driver test. Retire the previous goal input and wait for held actions to release.
- **Transferred to V3-C1** After M3, connect [live companion decisions](v3-design.md#ownership-and-interface), camera, HUD and authorized interactions to the controlled handle. Preserve current save ownership.

## D. Connect world state

- **Recorded** D0 Capture [competing claims](../../../tests/test_slime_claims.gd) through the current pickup grid, outing and inventory owners in the play entry. Cover both action orders and rejected transfers.
- **Transferred to V3-D1** Reuse [domain queries and item transfers](v3-design.md#world-simulation) for food, occupancy and ownership. Keep action order and failure behavior.
- **Transferred to V3-D2** After B1 and D1, group only shared life updates with matching timing. Keep meals and maturity single-writer.

## E. Move lightweight groups

- **Recorded** E0 Exercise the [ground sweep](../../../scripts/slime/ground_motion.gd) on fixed terrain with ordered occupancy. Replay [approach and retreat](../../../tests/test_slime_crowd.gd) at seed 301 and spacing 1.15 with equal-volume actors.
- **Recorded** E0a Compare straight motion and local avoidance with identical starts, goals and action order. Check side passing, stride limits and occupied landings. Keep the sweep and final clearance check on the selected step.
- **Recorded** E0b Size the equal-volume occupancy grid by body diameter and reuse an already checked flat steering segment. Keep the initial overlap test, terrain sweep and final 3D check after any height change or forced motion.
- **Transferred to V3-E0c** Exercise different volumes in the same group. Check pair clearance, terrain, measured player size and transfer of mass, motion and cargo.
- **Transferred to V3-E0d** Batch lightweight ground movement on the fixed replay. Compare ordered positions and cost with individual moves, including cell changes and different sizes.
- **Transferred to V3-E1** After B1, C1 and D1, drive checked movement and avoidance from shared goals and committed neighbors. Reuse existing landing checks where applicable.

The isolated replay uses 60 approach steps and 60 return steps. Each pair below shows straight motion followed by avoidance. Approach sums the reduction in distance to the target across all actors. All actors returned home in both runs. These are behavior and query counts. Full-body cost and mixed LOD timing remain open.

| Actors | Blocked moves | Approach (m) | Shape sweeps |
| --- | --- | --- | --- |
| 1 | 0 → 0 | 2.000 → 2.000 | 56 → 56 |
| 48 | 2,294 → 2,181 | 19.917 → 21.171 | 3,354 → 1,198 |
| 200 | 8,306 → 7,476 | 152.899 → 162.870 | 15,206 → 8,027 |
| 500 | 18,444 → 16,823 | 560.865 → 567.701 | 42,561 → 25,679 |

**E0b replay.** Count all handles returned by the broad phase, including the mover, and calls to the segment clearance check. The same 120-step avoidance runs yielded the counts below. Straight and avoidance replays matched their respective pre-change position hashes across every tick, movement counts, sweep counts and returns.

| Actors | Candidate handles before → after | Clearance checks before → after |
| --- | --- | --- |
| 48 | 49,949 → 25,904 | 13,933 → 12,316 |
| 200 | 267,584 → 133,965 | 58,174 → 48,134 |
| 500 | 763,232 → 372,830 | 149,236 → 117,716 |

## F. Budget full bodies

- **Recorded** F0 Run the opt-in [physics budget](../../../scripts/slime_forms/physics_lod.gd) against real world handles, XPBD bodies and checked ground motion. Use [slime_physics_lod](../../../tests/test_slime_physics_lod.gd) for admission, takeover, release, protected overruns and failed preparation.
- **Recorded** F0a Reuse the [Jolt rest template](../../../engine/native/cage_template.h) for matching cages, flush placement before the first launch impulse and compare activation intervals. Check stiffness changes, independent motion and actual lift after promotion.
- **Recorded** F0b Reuse [validated topology](../../../engine/modules/slime_jolt/topology.inc) for repeated shapes. Use contiguous face storage and direct point indices on a miss. Check rejected replacements, independent meshes and resized trajectories with [spawn_surface](../../../tests/test_spawn_surface.gd).
- **Recorded** F0c Reuse [welded surface data](v3-design.md#slime-physics-lod) across player and AI cages. Compare weights, volume, diameter and all 642 vertex trajectories against the script fallback through resizing. Check per-body bending impulses separately.
- **Recorded** F0d Batch the active shape gradients and [filter contact candidates](../../../engine/README.md#explicit-tetrahedra-and-gpu-skinning-on-2026-12-19) within each directed pair. Replay continuous movement and reciprocal contact with the same bodies, solver precision and action order.
- **Transferred to V3-F0e** Exercise short-lived contact forecasts for optional preparation. Check misses, simultaneous approaches, blocked landings, capacity and takeover priority.
- **Transferred to V3-F1** After E1, wire [physical LOD](v3-design.md#slime-physics-lod) into the live colony. Feed existing goals and contact predictions, move transient member data to B1 fields and handle mixed sizes and water boundaries. Check player precision, transitions and total cost in the generated world before enabling defaults.

The isolated test uses 200 AI plus the original player. With a limit of three, two AI receive cages and the others continue on the ground. A full-budget takeover frees one slot and prepares the target on the next step. A blocked landing retains the old driver. Two simultaneous exact contacts with a limit of two produce one reported overrun. The test also checks that the released cage is freed and a new binding resumes solving on the same logical entity.

For the smaller cost comparison, run the test script headless at `--fixed-fps 60` with `-- full` or `-- mixed` in ABBA then BAAB order. Each fresh process runs the same eight AI goals and one player. Measure 120 wall-clock intervals between physics frames after 45 setup steps. The last column is the worst setup interval containing a switch. Values below are milliseconds on the local build based on `ed11cf2`.

| Solving cages | P95 by run | P99 by run | Activation peak |
| --- | --- | --- | --- |
| 9 full | 4.197, 4.476, 4.440, 3.973 | 4.496, 4.557, 4.800, 4.225 | 12.506 |
| 3 full + 6 lightweight | 2.372, 2.244, 2.337, 2.373 | 2.680, 2.777, 2.772, 2.667 | 12.607 |

**F0a repeated creation.** The player fills one template before the same 45 setup steps. In each population alternate `SLIME_CAGE_TEMPLATE` as `0 1 1 0 1 0 0 1` in fresh processes with the same local engine build. Zero disables reuse. Another Godot workload was active during this series. Compare within this series only. Each peak covers a whole promotion interval in milliseconds. Steady P95 and P99 are medians of the four runs.

| Cages | Reuse | Activation peaks | Median peak | Steady P95 / P99 |
| --- | --- | --- | --- | --- |
| 3 full + 6 lightweight | Off | 14.145, 13.253, 13.000, 12.504 | 13.127 | 2.477 / 2.856 |
| 3 full + 6 lightweight | On | 5.114, 5.546, 5.239, 5.314 | 5.277 | 2.398 / 2.728 |
| 9 full | Off | 14.344, 13.565, 13.916, 14.210 | 14.063 | 4.288 / 4.613 |
| 9 full | On | 5.501, 6.382, 5.929, 5.710 | 5.820 | 4.193 / 4.808 |

The final motion and surface hash matched across all eight runs of each population. Median promotion peaks fell by 60% and 59% respectively. Steady P99 rose slightly for nine cages. This flat fixture excludes the first player build, alternating shapes and rendering. It cannot establish a 200-actor frame rate or a shipping budget.

**F0b topology.** Run the same LOD script with `-- topology` to isolate volume setup before Jolt attachment. Warm up once per case, then create 64 private meshes at radius 0.5 m or alternate 0.5 m and 0.4 m to force rebuilds. The timed call includes scaling, validation or reuse, and mesh creation. Read back vertices, normals, indices and the boundary mapping outside the timed call. The pre-change and updated builds produced matching geometry hashes in both cases and matching final state hashes in the full and mixed fixtures.

The idle rerun compared the pre-change `.lod` and updated `.tet` builds in ABBA then BAAB order for each of `topology`, `mixed` and `full`. Both ran the same scripts with F0a and F0c enabled. Values are medians across four fresh processes per build, in milliseconds. Each activation sample is the largest whole physics-frame interval containing a promotion in that run.

| F0b measurement | Before | After | Reduction |
| --- | ---: | ---: | ---: |
| Repeated shape, volume setup P50 | 1.149 | 0.027 | 97.7% |
| Alternating shapes, volume setup P50 | 1.148 | 0.475 | 58.6% |
| 3 full + 6 lightweight, activation peak | 4.119 | 2.513 | 39.0% |
| 9 full, activation peak | 4.926 | 3.764 | 23.6% |

Steady P95/P99 moved from 2.095/2.283 to 2.119/2.380 ms in mixed mode and from 4.488/5.131 to 3.936/4.338 ms in full mode. The improvement is consistent during promotion. Steady results vary by population.

**F0c surface setup.** Run `test_spawn_surface.gd` headless with `--fixed-fps 60` and `-- --profile`. The four `REST` rows time 300 controller initializations each, with reuse off, on, on and off on the same welded rest mesh. This isolates surface setup from topology construction and Jolt attachment. The ordinary check compares 110 steps at each volume ratio (1, 0.8, 0.25, 0.08 and 1) and verifies that the same read-only neighbor and hinge arrays survive resizing.

All 353,100 sampled positions per path matched byte for byte. The full and mixed state hashes stayed at 3374085490 and 3590805413 respectively. Both topology hashes also matched F0b. The idle run measured 670.23, 4.56, 6.72 and 664.90 microseconds per call in order. Reuse reduced mean surface setup from 667.57 to 5.64 microseconds. The F0b whole-frame comparison already includes surface reuse on both sides.

**F0d sustained motion.** Run [slime_physics_lod](../../../tests/test_slime_physics_lod.gd) headless at `--fixed-fps 60` with `-- crowd` and `-- contact`. One player, eight full AI and 192 lightweight AI run for 60 approach and 60 return steps after setup. The first mode retains the production collision masks. The second explicitly enables mutual contact for four opposing pairs in the fixture. Both keep nine solving cages without transitions. Set `SLIME_PROBE_TIMING=1` separately for accumulated solver phase times. Group totals may overlap across workers.

On the local `ed11cf2` working tree with current 2.0 bindings, the `.steady` baseline and `.solve` build agreed on the rolling position, surface, velocity and contact hashes (160498518 for ordinary movement and 2500167932 for contact). All 200 AI moved. Summed cage contact counters were 0 and 22,938 respectively, counting both endpoints. The native physics suite passed 28 cases each with 1, 4 and 8 workers. Live colony integration remains in F1.

For whole-frame timings use both executables with the same E0b script, `SLIME_PROBE_TIMING=0` and ABBA order per mode. The initial run overlapped another Godot workload and was discarded. An idle comparison of P95/P99 is still pending. The E0b counts measure work avoided, not elapsed time.

## G. Connect heat and regrowth

- **Transferred to V3-G1** After D1, localize heat candidates and connect committed detachments to existing growth schedules. This can overlap E and F once transfer and position reads are stable.

## H. Verify and simplify

- **Transferred to V3-H1** Run the [two demonstrations](v3-proposal.md#core-acceptance) with the affected existing regressions. Remove superseded writers and redundant scans only after coverage is complete. Follow the [rollout rules](v3-design.md#compatibility-and-rollout) and run `openspec validate evolve-slime-ecs-v4 --strict`. Keep user acceptance separate.
