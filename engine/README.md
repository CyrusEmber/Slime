# Native XPBD player and contact experiments

## Play the game

On Windows, install Godot 4.7.2 Mono and the MSVC C++ toolchain. Set `GODOT` to the installed editor if it is outside the usual locations. Build the player once and after native changes. The editor and game share the custom module.

```powershell
./engine/build.ps1
./run-slime.bat
./verify.ps1 xpbd_player slot_crease phase_one_water phase_one_slot water_folds
```

Double-click `run-slime.bat` to open this project in the XPBD editor. Press F5 to play. The default build uses `optimize=speed_trace`, suffix `.player.mono` and Vulkan. `-Stock` on the path helper resolves the installed editor for its GodotSharp files. A stock editor lacks the player type. The build cache stays local. No export templates are produced.

### Native simulation checks

The [simulation kernels](modules/slime_jolt/slime_simulation.cpp) extend `SlimeActivityQuery`. The [script adapter](../scripts/activity/physics_batch.gd) enables them together when all five methods are present. Set `SLIME_NATIVE_SIMULATION=0` before launch for the reference paths, leaving existing activity and collision queries enabled. Rebuild after C++ changes and restart the editor.

Weather filters settled receivers using the live socket and the last roof sample. Keep the deposit constants and the dry state index aligned with `weather_surfaces.gd`. Animal steering returns a proposal before the original terrain and collision checks. Leg solving uses the original anchors and applies three bone transforms in order. Detailed pickup forces require all probe registrations to match the owner before the first write. Keep new registrations, pending readbacks and centre support on the script path.

Run `./verify.ps1 weather_surfaces meadow_motion quadruped floater_batch floater_sleep`. Set `SLIME_REQUIRE_ACTIVITY_NATIVE=1` with the normal backend to assert availability. See [timings and parity checks](../openspec/changes/native-simulation-kernels/measurements.md).

Forward+ uses [adaptive PCSS](sun_shadows/pcss.glsl.inc) for directional soft shadows. Low, Balanced and High start with 8, 12 and 24 comparisons and refine mixed coverage to 24, 36 and 72. The radius follows the light's angular diameter, blur and world-space blocker distance. Local lights keep their existing filters.

The [sheltered sun overlay](sun_shadows/shelter.py) reserves camera bit 20 (zero-based) and bits 21–27 for direct exposure from 0 to 127. Bits 28–31 must be zero. Only a directional light with shadow caster mask `0xfffff` participates. Zero exposure excludes its cascades and direct lighting, leaving sky collection intact. Validate with `python tools/capture.py --resolution 1280x720 --fixed-fps 60 --script res://tools/check_sheltered_sun.gd`.

Laboratory point lights opt into [static cube depth reuse](local_shadows/pass.cpp.inc) with the exact 20-layer shadow caster mask `0x000fffff`. The default `0xffffffff` selects native rendering for comparison. Forward+ retains up to four on-demand six-face depth arrays (at most 1024² per face, 96 MiB total). Each face restores static depth before drawing live geometry, including custom-bounds meshes such as GelSkin. Animated materials, skinned meshes and particles stay live. Instance revisions, membership, light transforms, projections, light versions, LOD settings and face size invalidate cached depth. Slots used this frame cannot be evicted by a second view. Excess lamps and conflicting face sizes use native rendering. Set `SLIME_ROOM_STATS=1` to log the lamp RID, side length, reused faces and faces containing live casters. For new GPU-deformed meshes, supply custom bounds or keep the lamp on the native path. Rebuild after editing `local_shadows/`. Run `python -B engine/local_shadows/test_patch.py` and `python tools/capture.py --resolution 1280x720 --fixed-fps 60 --script res://tools/check_local_shadows.gd`.

F3 → 日影降噪 stores `graphics/SunDenoise` in the graphics profile. It defaults to off and works independently of viewport TAA. While active, two packed buffers cost 8 bytes per internal pixel. The first directional light uses camera reprojection with depth, normal and visibility checks, including on transparent gel. Fast deformation can still soften edges because this pass has no per-vertex velocity. Rebuild after changes to `sun_shadows/`. Run `./verify.ps1 game_graphics` and `python -B engine/sun_shadows/test_patch.py` against the prepared engine.

The Forward+ pipeline key records whether this view has current sun history buffers. Specialized pipelines can remove the atomic write when history is disabled. Shaded colour passes that preserve coverage and depth can reject hidden fragments before running the filter. Materials using discard, alpha clipping, alpha-to-coverage, a depth export or stencil retain normal fragment ordering. The fallback shader keeps its face discard. Recheck the bit layout and these conditions when updating Godot.

The custom build releases pending audio playbacks after the drivers stop. To check shutdown, play `assets/audio/wind.ogg`, stop the player and quit in the same frame. Check the exit log for leaked instances and resources even when the process returns zero.

At shutdown the GDScript language drains its script list from the head. Dropping the last reference to a derived script may free its base, including the next list entry. [The exit check](script_exit.gd) creates eight such pairs in the disposable project built by `check.py`. Script errors, leaked resources and abnormal exits all fail the check.

The [player preset](../data/presets/player_cage.json) uses `SlimeCage3D`. Select `set_drive(side, width, height, shear = 0, belly_compression = 0, rear_strain = 0, belly_start = 0, ground_normal = Vector3.ZERO, belly_up = Vector3.ZERO, rest_height = 1)` before entering the physics space. The player loads [a baked tetrahedral mesh](../data/player_tets.json) via `set_tetrahedra`. The 642 surface vertices retain all 1,280 OBJ triangles. A body-centered cubic lattice contributes 283 interior particles. Regenerate with `python engine/generate_player_tets.py` using NumPy and SciPy. The generator optimizes interior positions after Delaunay subdivision and checks the boundary and signed volumes.

The raw ground normal determines uphill grip. A separate smoothed `belly_up` defines the active hemisphere, normal compression, tangential expansion and shear. Omitting it retains vertical compression and ground-projected shear. The optional slope rest pose scales the compliant target along `belly_up` by `rest_height` and both tangent axes by its inverse square root. Jump and squeeze strain stay upright.

On static inclines, an uphill stroke or a compressed rest pose also corrects the predicted tangential displacement by the slip velocity removed by friction times the substep duration. The same Coulomb limit applies to both corrections. Zero friction allows free sliding. After rebuilding, run `./verify.ps1 slime_forces` to check rollback, rest, intentional descent and the frictionless control.

The [player controller](../scripts/xpbd_controller.gd) uses the walking muscles below a cutoff when swimming. `belly_start` measures depth from the equator as a fraction of the resting radius. Zero keeps the original gait and jump, and one disables belly travel. For a submerged stroke, the middle of the active region moves opposite the tip to limit motion above water. A short backward sweep catches water, followed by a slow forward recovery. The controller computes the reaction from submerged point velocities relative to the Crest current. Buoyancy brings the body up between strokes. The [straight swimming replay](../tools/probe_slime_swim.gd) checks belly travel against a level run, sweep speeds, upper-body deformation, repeated bobbing, forward travel and coasting.

The [FEM solver](native/fem.inc) adapts PositionBasedDynamics 10a70bc's XPBD tetrahedral energy (see [license](PBD-LICENSE.txt)). Two opposite sweeps per substep share one multiplier per cell. The reference inverse matrices follow the player's active shape. The gait slides and compresses the lower half by the square of normalized depth below the equator. Each horizontal slice spreads to compensate for vertical compression. The controller removes the mean target offset before recovery. Global width and height use longitudinal scale `1 / (width * height)` for squeezing and charged jumps. Linear stiffness maps to Young's modulus in Pa by multiplication by 2,400, with Poisson ratio 0.36. An element below 20% rest volume uses a unilateral signed-volume correction. This guard cannot guarantee inversion recovery. The existing pressure input remains active. For driven explicit volumes, FEM replaces Jolt's edge and volume projections. Target edge lengths remain available for measurements. Passive probe cages still use Jolt constraints.

Each player builds four-lane FEM batches once from Jolt's optimized cell order. A reverse pass computes the longest remaining chain through each particle. Cells with longer chains go first, keeping Jolt order within a tie. Every cell goes into an available batch strictly after every previous use of its four particles. This keeps the order of all shared-particle corrections in both sweeps. A partial batch duplicates its first lane and scatters absolute positions, so repeated writes have the same value. `get_metrics().fem_cells` excludes padding and `fem_batches` counts the batches. The player mesh uses 870 batches for 3,478 cells (two unused lanes, down from 286) in the Windows test.

Each batch caches particle indices, rest volumes and collapse thresholds. Active shape changes refresh the shape gradients by forming four inverse rest matrices side by side in the solver's lane order. Each substep gathers positions and inverse masses after integration. The forward sweep initializes the multipliers, including skipped and collapsed lanes. The reverse sweep consumes them in reverse batch order. The solver writes positions back before shape recovery. The `fem_forward` timer includes the gather and `fem_reverse` includes writeback.

A damped shape constraint in the center frame runs after internal projections and before collision response. `get_metrics()` publishes completed-step work on fixed supports in joules, time-averaged surface contact fraction and mean absolute radial strain rate. The [controller and mixer](../docs/modules/slime.md) consume each step once.

The disposable build cache is `engine/.build`. Godot 4.7.2-stable source archive SHA256 E954996374CBD1CB5D72E0E3781CC537408E6CE73B010B12C6C2F308A820690A includes Jolt 5.5.0 at 23dadd0e603f1b321142d4c74df07fce85064989. The initial host used Windows x64, MSVC 14.52, .NET 8, Python 3.14 and SCons 4.10.1. The [current evaluation](measurements.md) records its own toolchain, fixtures and review links. The probe checks Godot's runtime version and the version macros from Jolt's compiled adapter.

## Player slot comparison, 2026-12-20

Run `./verify.ps1 slot_crease` to reproduce the passive push. After 60 settling ticks, hold forward without Ctrl for 240 ticks. From tick 60 through 239, measure the largest inward radial offset from the one-ring average on the leading surface (relative z below −0.25 m, y above −0.12 m). The table reports the time mean and peak of those maxima. This metric is independent of triangle flips. The Forward+ videos use the 40 cm fixture, 60 Hz simulation and 20 fps sampling. The second segment holds Ctrl for 45 ticks before moving forward for 480 ticks. The comparison uses fixed timing, so the bodies can reach different positions.

| Player | Mean dent (mm) | Peak (mm) | Minimum total volume ratio during passive run |
|---|---:|---:|---:|
| [Single center](../screenshots/review/20261220-155428-slime-fem-slot/v1/motion.mp4) | 16.14 | 21.74 | 0.866 |
| [Explicit mesh with existing edge and volume projections](../screenshots/review/20261220-155950-slime-tets-slot/v2/motion.mp4) | 1.74 | 1.90 | 0.971 |
| [FEM XPBD with independent skin](../screenshots/review/20261220-155428-slime-fem-slot/v2/motion.mp4) | 1.00 | 1.67 | 0.963 |

The intermediate cage also changes compliance. The comparison cannot attribute the entire gain to topology. The new body stops farther back under passive pressure. Confirm the feel of wedging, withdrawal and spring-back in play. [Closer FEM view](../screenshots/review/20261220-160002-slime-fem-slot/v2/motion.mp4) and [skin comparison](../screenshots/review/20261220-160410-slime-fem-skin/v2/motion.mp4) are available in the board.

## Probe protocol

Use deterministic geometric fixtures, 60 Hz, five soft substeps, no gravity or drag. Run with one and four workers, 120 s per invocation. Compare positions within 0.005 m and velocities within 0.02 m/s between runs. Allow 2% of initial scalar momentum for isolated exchange. Require positive signed volume per cell. Baseline stock soft bodies do not support reciprocal contacts. Require no crossing for enabled head-on pairs and crossing for the masked control. Record longitudinal ordering, initial and final momentum, maximum compression of each body and block motion. These are probe checks only. Retain the existing game thresholds in water_folds, phase_one_slot, tunnel_camera, phase_three_loop and tunnel_side.

Measure after warmup. Use matched initial positions and impulses. In the original 120-step capture the requested 960 × 540 produced a 1920 × 1080 viewport. The orthographic camera samples one image every two steps (30 fps). See the [latest measurements and review record](measurements.md) for the current run.

For both head-on registration orders require 1 mm of compression on each body. After the last candidate pair disappears, require at least ten consecutive ungrouped ticks without new contact corrections or friction work, including in the glancing case. For the mid-contact skin change, compare every surface point against the unchanged-skin run with the same position and inferred velocity tolerances.

For dynamic box probes, compare every write with the sum of contact impulses and the sum of their moments about the box COM. Allow 0.0001 m/s and 0.0001 rad/s per write, 2% of launch momentum for the final linear balance and 0.02 rad/s for spin between worker runs. Use unit-mass cages and a 3 kg box with unrestricted axes and no mass scaling. Require at least 1 mm of axial deformation on each impacting body and at least 0.01 rad/s of spin in the single off-center impact. Reject non-finite samples. Compare shared and separated pushes against their own one-worker references.

For active cycles, require a sleeping cage to wake on command. After three cycles, each reference edge must recover to within 0.000001 m and compliance to within 0.00000001. Check center-of-mass velocity within 0.02 m/s at every tick, passive vertex drift within 0.005 m, mass within 0.00001 kg and recovered free height within 0.01 m. Use a shared input mesh and compare with a native SoftBody3D in the same space.

Check unloaded pole drift within 1° after each hold. In a separate positive control, apply a 0.01 N·s impulse couple and a 0.2 N·s central impulse. Preserve angular momentum within 2% of the applied moment throughout the active compression.

The fixed passage uses the slot test's <900 tick limit, ≤0.06 m penetration and >0.15 m recovery along the compressed axis, plus the tunnel's 85% volume floor. Hold the released target between two fixed frictionless plates for 240 ticks with height below 0.71 m. Limit residual center speed to 0.02 m/s after the first second at the stop. Require clearance on withdrawal and recovery within 0.02 m of the free diameter after 120 more ticks. Thin-wall and moving-support checks sample every exterior particle. Allow 1 mm of contact slop there.

Sample rendered skins at `process_frame`, after Jolt steps. The [Forward+ runner](check-gpu.ps1) requests `verify_draw` to compare the submitted boundary points with the current body at `frame_pre_draw`. Require 93 updates per water skin and 120 per explicit skin with persistent render meshes. The [draw measurements](measurements.md#drawing-the-completed-step) cover the phase correction. The timing harness omits this extra readback of the host buffer.

## Reproduce on Windows

Run in PowerShell from the Slime root with the pinned MSVC toolchain and the stock Godot 4.7.2 Mono installation available to tools/godot-path.ps1. Import the project first so the water mesh is available. The checks use the project's Windows runner and pywin32 to close the entire process tree on timeout. For the timing comparison also build the unmodified control.

```powershell
./engine/build.ps1 -Probe
./engine/build.ps1 -Control
./tools/with-temp.ps1 {
    param($scratch)
    python -B engine/check.py $scratch
    if ($LASTEXITCODE) { throw 'Slime contact check failed' }
}
./tools/with-temp.ps1 {
    param($scratch)
    python -B engine/benchmark.py $scratch
    if ($LASTEXITCODE) { throw 'Slime timing comparison failed' }
}
./engine/check-gpu.ps1
```

The probe and control builds use the editor target with optimization disabled, Vulkan and the installed GodotSharp files. The experimental API is exercised by GDScript only. Custom C# bindings and export templates are outside this build. AccessKit and ANGLE were unavailable. Use `python engine/patch.py --reverse` to remove the hooks from the extracted tree, then rebuild to change the binary. The stock editor is untouched.

The [patcher](patch.py) applies its ordered hooks to the pinned adapter, space, soft-body declarations and simulation jobs before switching edge access and the signed volume residual. Reapplying is a no-op. On the current checkout, reverse application left a clean diff in `modules/jolt_physics` and `thirdparty/jolt_physics`. Reapplication and rebuilding succeeded. The control uses a separate unpatched source tree. Use the installed editor to roll back immediately.

## Rigid reactions on 2026-12-19

The [rigid probe](rigid_probe.gd) sums world-space impulses and moments from the contact points. It uses the box's world inverse inertia and observes the velocity change across each cage's own native writeback. Jolt remains the only writer. The one- and four-worker runs agreed on tick, contributor, hit count, impulse, moment and motion. The worst linear and angular velocity errors across all five fixtures were below 0.0000001 in their respective units.

| Fixture | Ticks with both contributions | Of those, ticks with soft corrections | Final box Z velocity (m/s) | Final box Y spin (rad/s) |
|---|---:|---:|---:|---:|
| Earlier mutual impact (`shared`) | 3 | 0 | −0.7461 | −0.0028 |
| Simultaneous impact (`coupled`) | 3 | 2 | −0.7429 | −0.0046 |
| Separate groups | 3 | 0 | −0.7559 | −0.0012 |
| Off-center, one contributor | 0 | 0 | −0.4258 | −0.4449 |
| Wall-backed | 4 | 0 | ≈0 | ≈0 |

The coupled pair compressed by 28.8 and 28.9 mm along the push axis. The wall-backed box moved 10 mm. The wall provides an external impulse, so the free-system balance check applies only to the other four fixtures.

## Soft group scheduling on 2026-12-19

Set `SLIME_PROBE_TIMING=1` before launching the editor to collect timings, schedules and rigid reactions. The check and benchmark runners enable this for the cases that need it. With diagnostics off, `schedule` and `reactions` are empty and `ns` is absent. Contact, step and volume counters remain available.

The group leader's `get_metrics().ns.internal` includes `iteration` (StartNextIteration), `fem` or `process_group`, `drive` or `balance`, and loop and trace overhead across all members and substeps. The first FEM sweep includes setup. The second includes the return from the solver. Their durations `fem_forward` and `fem_reverse` sum to `fem`. All durations are in nanoseconds. Run `./verify.ps1 xpbd_player` with the probe enabled and disabled to check both paths.

For driven players, `ns.targets` measures preparation before Jolt's `ns.update`. It sums `shape` (target positions), `batching` (initial packing), `gradients` (active rest matrices) and `edges` (rest lengths). Unchanged commands report zero preparation. The per-body counters `fem_collapsed` and `fem_visits` count signed-volume interventions and total cell visits across both sweeps, excluding padding. A cell can contribute more than once per physics tick.

Without timing, `xpbd_player` sets `SLIME_VERIFY_FEM=1` during cage creation. The [native checks](native/fem_check.inc) validate each particle's complete cell sequence and exercise a mixed batch containing padding. Every 50 substeps they replay both sweeps in scalar order from the integrated positions and compare every particle and inverse mass. A failure persists in `fem_checks` until the body is rebuilt. Leave this option off for performance measurements.

The prepare job wakes filtered partners before Jolt sorts active IDs. It computes one swept box per active cage for pair collection and stores each candidate on the lower ID. A transitive group shares the maximum requested substep count. Only direct candidates run both projection directions.

A single active cage collects its shape list directly in Jolt's prepare job and releases the simulation handles together. Multiple bodies use Jolt's ordinary collide jobs. The simulate and finalize barriers stay in place. The existing simulation workers share collision plane searches for cages larger than one native batch (64 particles). At more than four workers the claim size is 32, otherwise 64. Unit-scale triangle meshes skip the identity BVH bounds scaling. Each range visits the full original shape list and writes to disjoint vertices. A per-cage completion count publishes the ranges to the last worker. A second count hands the whole component to the worker that finishes its last large cage. This owner evaluates any smaller cages and all sensors, runs the original substeps in order and holds the only dispatch claim. Groups containing only small cages keep their original job assignments. Finalize waits for all workers, then clears partner indices. The reported query interval is elapsed time, including broad phase and sensors. It never sums overlapping worker durations.

The [triangle replay](plane_query.gd) drops two pairs on a corrugated triangle surface. The first pair has two large cages with partial final batches. The other pairs a large cage with one of exactly 64 particles. [The native checks](check.py) compare every boundary point, step count, pair contact count and support flag over 117 frames byte for byte between worker settings. For an in-game check run [profile_valley](../tools/profile_valley.gd) with `--fixed-fps 60`, `-- --replay` and `SLIME_PROBE_TIMING=1`. The separate real-time visit uses `-- --chia` without fixed timing or tracing. Add `--player` after the scratch path in `engine/check.py` to test the optimized play executable at 1, 4 and 8 workers. Without it the suite uses the separate probe binary.

`get_metrics().schedule` reports the last step copied at the next active pre-step. A sleeping body can therefore retain its last sample. The header contains body ID, leader ID, simulation job index, member count, outgoing pair count and higher peer IDs. Each substep records its zero-based index and group-local sequence numbers for internal completion, projection start and end, velocity completion and friction completion. The final value counts dispatch claims (one on the leader, zero elsewhere). Job indices identify writers within one simulation pass, not OS threads.

The first 20 cases in `engine/check.py` passed with one and four workers on Godot ed1daf0bf, MSVC 14.51 and Python 3.12. The six-cage schedule fixture checked 12 ticks with a three-member chain (7 substeps), an independent pair (6) and a masked singleton (2). In the wake case, the target slept, woke on approach and separated. Both bodies slept again with damping 2.0 applied only after the undamped momentum measurement. The position, inferred velocity and spin traces agreed across worker counts. The rigid reaction table above covers shared writeback.

## Explicit tetrahedra and GPU skinning on 2026-12-19

The following sections preserve earlier runs. Their comparison files are local to the workspaces that produced them. The [current comparison set](measurements.md#local-forward-comparisons) has its own baselines.

Call `SlimeCage3D.set_tetrahedra(points, cells)` before entering the tree. Supply unique local-space points and a packed zero-based index array with four indices per cell. Check the boolean result. The node builds its boundary mesh. Do not replace that mesh after configuring the volume. The original surface-only path still constructs a convex fan.

The [topology builder](modules/slime_jolt/topology.inc) corrects cell winding, rejects out-of-range indices, degenerate cells, unused points, duplicate cells and locally non-manifold boundaries. Input must be a conforming volume without overlapping cells. There is no global tetrahedron intersection test or automatic tetrahedralizer. The [Jolt adapter](native/cage.inc) adds interior particles and one distance constraint per unique edge. Explicit cages use the closest exterior triangle in reference space for a sample inside a deformed tet. Only boundary vertices make soft contact queries. Jolt's rigid collision path still sees the full particle set.

Before tree attachment, cages using `use_project_point_radius()` can reuse the last validated CPU geometry in the process. Both local point coordinates and the original ordered cell indices must match. A miss rebuilds the boundary in first-seen face order. Each cage owns a fresh dynamic mesh and upload. The geometry holds no scene or physics references. A failed validation leaves the previous mesh and reusable geometry intact. Run `./verify.ps1 spawn_surface` to check replacement, resizing and point trajectories.

During [particle contact](native/particle_tet.inc), a solver group owns temporary candidate storage. For large surface queries against a driven tetrahedral cage, each directed pair and substep bounds the source in the receiver's local frame. Reject a cell only if all four corners are beyond the same expanded plane. Preserve solver order and refresh candidates when a corrected receiver vertex loses a separating plane. For exterior triangles, distance to the enclosing box bounds the closest possible hit. Near ties still use the original triangle test. No contact geometry survives the substep.

The probe uses a single render surface. For a general surface call `bind_surface(body, rest_boundary_points, render_mesh)` on an in-tree [GPU skin](gpu_skin.gd), then `upload()` after physics. Capture boundary rest positions before simulation. Use the compact Godot mesh order, also reported as original indices by `get_metrics().surface` on explicit meshes. Both meshes must share a local frame. The water fixture supplies its precomputed spherical attachments directly. The [vertex shader](skin.gdshader) interpolates positions, normals, tangents and normal offsets. Triangle supports, weights, offsets and adjacency stay on the GPU. One RGBA32F row of boundary positions is updated per body. The shader uses a test material. UVs are retained. The current texture layout assumes boundary count fits the device texture width.

Run `./engine/check-gpu.ps1` for the hidden Vulkan Forward+ checks. The CPU path remains the reference in headless runs and when passing `cpu_skin`. The GPU checks retain a single render mesh RID and require all 93 updates after the resolution switch. Two 729-vertex skins over 18 exterior points each uploaded 288 bytes per body per update. On an RTX 3060 Ti, host time for both skins across 85 warm samples was 25.675/29.210 ms (median/P95) for CPU reconstruction and 0.097/0.190 ms for GPU submission. This comparison excludes GPU execution, initial binding and physics.

The headless suite passed 19 cases with one worker and four workers each. The 72-cell cage had two interior particles and 64 exterior faces. The concave 18-cell cage had 28 exterior faces. Both recorded 123 contact corrections and their minimum signed volume ratios were 0.955 and 0.986. Board discovery, paired frame inspection, decoding, playback and seeking to 1.25 s with the board's video handlers in headless Chrome passed.

| Board comparison | v1 | v2 |
|---|---|---|
| 20261219-005201-tet-gpu | [CPU water skin](../screenshots/review/20261219-005201-tet-gpu/v1/motion.mp4) | [GPU water skin](../screenshots/review/20261219-005201-tet-gpu/v2/motion.mp4) |
| 20261219-010120-tet-boundary-gpu | [Native boundary](../screenshots/review/20261219-010120-tet-boundary-gpu/v1/motion.mp4) | [GPU boundary](../screenshots/review/20261219-010120-tet-boundary-gpu/v2/motion.mp4) |

## PBD contact and skin results on 2026-12-18

The current checks require the imported `assets/models/slime_soft.obj`. Run after a normal project import. Each worker configuration runs 18 cases. All 36 passed. The head-on case limits lateral deviation to 3 cm. The position and inferred velocity traces plus the box spin traces (0.02 rad/s tolerance) agreed across the two worker settings. The dense eight-body run gave median/P95 intervals of 1.187/1.685 ms with one worker and 0.635/1.562 ms with four. These unoptimized fixture measurements include scheduling. The change costs more than the first native probe. The new contact response also changes the trajectories and number of contacts.

Reference implementation [InteractiveComputerGraphics/PositionBasedDynamics, 10a70bc](https://github.com/InteractiveComputerGraphics/PositionBasedDynamics/tree/10a70bc146a97873dc3c8fef372f5217e010542e) is MIT licensed. Retain [PBD-LICENSE.txt](PBD-LICENSE.txt) with distributions containing these adaptations.

- `Simulation/DistanceFieldCollisionDetection.cpp` supplies the reference-space mapping algorithm. [particle_tet.inc](native/particle_tet.inc) locates a deformed cell and evaluates the convex reference surface using cached planes in optimized cell order. The closest face can belong to a different tet. For co-spherical vertices the analytic sphere gradient passes through the inverse transpose. Surface support stays on the physical triangle so its central weight is zero.
- `PositionBasedDynamics/PositionBasedDynamics.cpp` supplies particle–tet effective mass, reciprocal corrections and limited friction. Project only penetration, then divide the position multiplier by substep time for the velocity impulse bound. Use the updated relative velocity after Jolt reconstructs particle velocities. Glancing contact must dissipate slip energy without reversing it. Validate non-spherical and actively compressed pairs separately.
- Only opted-in cages use signed volume and the squared sleep speed threshold for Jolt 5.5's squared velocity test. Signed volume addresses the orientation error in the absolute-value constraint. This is not a full FEM inversion recovery method.
- `Simulation/TetModel.cpp` supplies the visual attachment model. [probe_skin.gd](probe_skin.gd) uses a radial rest ray on the spherical fixture, stores triangle coordinates and normal offsets, and switches to the existing 729-vertex, 1,280-triangle water mesh during impact. All 87 duplicate positions coincided. The CPU reference regenerates shading and mesh data each step. It uses test colors and does not replace the playable material.

Board entries under 自定义对比 each contain six matching views and a 60-frame video per version. Both pairs were decoded together and sought to 1 s. Browser controls remain unverified.

| Change | Before | After |
|---|---|---|
| 20261218-191859-pbd-contact | [Radial contact](../screenshots/review/20261218-191859-pbd-contact/v1/motion.mp4) | [Reference contact](../screenshots/review/20261218-191859-pbd-contact/v2/motion.mp4) |
| 20261218-192650-pbd-skin | [Midpoint skin](../screenshots/review/20261218-192650-pbd-skin/v1/motion.mp4) | [Water skin](../screenshots/review/20261218-192650-pbd-skin/v2/motion.mp4) |

## First native probe on 2026-12-18

All 16 probe cases passed at both worker counts. The three-cycle world teardown check destroys the viewport and repeats the contact run. Both stock and custom builds loaded the two generated scene resources. The stock water_folds, phase_one_slot, tunnel_camera, phase_three_loop and tunnel_side tests passed. The prototype runs in synthetic fixtures and has no full movement controller.

| Headless fixture | 1 worker median / P95 (ms) | 4 workers median / P95 (ms) |
|---|---|---|
| Eight isolated bodies | 0.919 / 1.048 | 0.380 / 0.479 |
| Eight bodies in a chain | 1.068 / 1.394 | 0.571 / 1.361 |

These intervals between physics signals include scene processing and scheduling. The run used 12 warmup ticks then 180 samples. The chain produced 1,142 participant contact counts in both configurations. A point outside the current local bounding box skips tetrahedral tests. Before that filter the same four-worker chain measured 7.048 ms P95. No comparison with the production player's frame budget follows from these fixtures.

The squeeze probe reached 0.584 m, remained within a 0.700 m opening, then recovered to 0.898 m after the plates were removed. The smallest cell retained 97.6% of its reference volume. The stock head-on fixture crossed over. The experimental bodies kept a minimum center gap of 0.862 m. The skin probe changes the boundary triangle count from 32 to 128 using CPU midpoint bindings. It checks trajectory and seams.

See [stock](../screenshots/review/20261218-185750-jolt-contact/v1/motion.mp4) and [experimental](../screenshots/review/20261218-185750-jolt-contact/v2/motion.mp4) under 自定义对比. Both use Vulkan Forward+. The board scanner found both movies. Decoding paired frames and seeking at 1 s succeeded. Browser controls still need interactive review.

## Prototype boundaries

Only SlimeCage3D opts in. The reference surface must be closed. Edge-only impacts, deep penetration, arbitrary overlapping input and self-contact remain open. The explicit path scans cells and boundary faces during narrow phase, so large cages need profiling.

The existing Jolt job fan-out assigns one writer per connected set. Isolated groups can run in parallel. Members of the same group run serially, with direct phase ordering and native rigid writeback. The counters check integration counts and minimum signed volumes. Timing and trajectory agreement cannot rule out all data races. See [measurements and acceptance](measurements.md) for the limits of the current fixtures and the separate playtest decision.
