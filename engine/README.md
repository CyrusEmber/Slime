# Native slime contact experiment

The disposable build cache is engine/.build. Godot 4.7.2-stable source archive SHA256 E954996374CBD1CB5D72E0E3781CC537408E6CE73B010B12C6C2F308A820690A includes Jolt 5.5.0 at 23dadd0e603f1b321142d4c74df07fce85064989. Windows x64, MSVC 14.52, .NET 8, Python 3.14 and SCons 4.10.1.

## Probe protocol

Use deterministic geometric fixtures, 60 Hz, five soft substeps, no gravity or drag. Run with one and four workers, 120 s per invocation. Compare positions within 0.005 m and velocities within 0.02 m/s between runs. Allow 2% of initial scalar momentum for isolated exchange. Require positive signed volume per cell. Baseline stock soft bodies do not support reciprocal contacts. Require no crossing for enabled head-on pairs and crossing for the masked control. Record longitudinal ordering, initial and final momentum, maximum compression of each body and block motion. These are probe checks only. Retain the existing game thresholds in water_folds, phase_one_slot, tunnel_camera, phase_three_loop and tunnel_side.

Measure after warmup. Use matched initial positions and impulses. The capture requested 960 x 540. The project's internal viewport produced 1920 x 1080 in both builds. The orthographic camera records 120 physics steps at 60 Hz and one image every two steps (30 fps).

## Reproduce on Windows

Run in PowerShell from the Slime root with the pinned MSVC toolchain and the stock Godot 4.7.2 Mono installation available to tools/godot-path.ps1.

```powershell
./engine/build.ps1
./tools/with-temp.ps1 {
    param($scratch)
    python -B engine/check.py $scratch
    if ($LASTEXITCODE) { throw 'Slime contact check failed' }
}
```

The build uses the editor target with optimization disabled, Vulkan and the installed GodotSharp files. The experimental API is exercised by GDScript only. Custom C# bindings and export templates are outside this build. AccessKit and ANGLE were unavailable. Use `python engine/patch.py --reverse` to remove the hooks from the extracted tree, then rebuild to change the binary. The stock editor is untouched.

## Explicit tetrahedra and GPU skinning on 2026-12-19

Call `SlimeCage3D.set_tetrahedra(points, cells)` before entering the tree. Supply unique local-space points and a packed zero-based index array with four indices per cell. Check the boolean result. The node builds its boundary mesh. Do not replace that mesh after configuring the volume. The original surface-only path still constructs a convex fan.

The [topology builder](modules/slime_jolt/topology.inc) corrects cell winding, rejects out-of-range indices, degenerate cells, unused points, duplicate cells and locally non-manifold boundaries. Input must be a conforming volume without overlapping cells. There is no global tetrahedron intersection test or automatic tetrahedralizer. The [Jolt adapter](native/cage.inc) adds interior particles and one distance constraint per unique edge. Explicit cages use the closest exterior triangle in reference space for a sample inside a deformed tet. Only boundary vertices make soft contact queries. Jolt's rigid collision path still sees the full particle set.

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

The existing Jolt job fan-out assigns one writer per connected set. Isolated groups can run in parallel. Members of the same group run serially, with direct phase ordering and native rigid writeback. The counters check integration counts and minimum signed volumes. Timing and trajectory agreement cannot rule out all data races. Angular impulse balance, full writer traces, per-stage profiling, arbitrary dense skins, sustained confinement and owner playtesting remain outstanding.
