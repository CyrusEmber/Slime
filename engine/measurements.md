# XPBD prototype evaluation, 2026-12-19

This is the historical opt-in experiment from [add-xpbd-slime-prototype](../openspec/changes/add-xpbd-slime-prototype/design.md). The [protocol and reproduction commands](README.md#probe-protocol) specify acceptance thresholds for the probes. The game used stock Godot at the time of these measurements. See [the current player build](README.md#play-the-game) for the subsequent migration.

## Active shape and clearance

The [cycle probe](cycles.gd) supplies one source mesh to a driven cage, a passive cage and a native soft body. Godot creates its own deformable output per instance. The test checks isolation across those instances and does not require their Jolt settings pointers to be identical. Each of three cycles holds three pairs of height and compliance multipliers for 60 ticks each, in order (0.65, 1.7), (1.25, 0.6) and (1, 1).

The original third flattening stopped at 0.828 m. Peak pole tilt reached 47.18°. The correction now cancels translation and torque introduced by internal projections on an actuated free cage, before contact. It leaves pinned cages alone. The actuator derives its lengths from Jolt's optimized reference edges with the original shrink factor and releases the private copy at rest.

The [passage probe](withdraw.gd) flattens the cage, sends it into a 0.700 m opening, releases the target for 240 ticks, then backs it out. Both plates stay in place. Before limiting the actuator, peak residual speed was 0.725 m/s and held height reached 0.791 m. After two-sided contact, the actuator uses the available gap between opposing near-horizontal static planes. The limit expires when either plane disappears. This tests a particular stop, with frictionless plates and zero gravity. Slopes, rotating ceilings and long-term trapping in irregular geometry remain unverified.

The [signed-volume monitor](native/contact.inc) checks positions, velocities, individual signed volumes and total volume at substep completion. An invalid cell sets a persistent failure flag. The [negative control](tet_probe.gd) pins a tetrahedron and deliberately flips its apex to prove detection. Input validation separately rejects non-finite vertices, flat cells and same-side shared faces while retaining the last published mesh. A failure is diagnostic. There is no general recovery from arbitrary inversion.

| Headless check | Observed in both worker configurations |
|---|---|
| Free cycles | 0.5850–1.1250 m height, peak tilt 0.239°, recovery error 0.00000783 m |
| Isolation and wake | Woke on command, peak COM speed 0.0000605 m/s, worst passive or native point drift 0.00001693 m |
| Applied impulse couple | −0.009 kg·m²/s about Z, maximum vector error 0.00000525 kg·m²/s |
| Fixed passage | 0.7000 m held height, 0.000708 m/s peak residual speed after settling, maximum penetration below 0.000001 m |
| Withdrawal | Fully clear by tick 415, recovered to 0.899998 m 120 ticks later, minimum cell and total volume ratios 0.97586 and 0.98921 |
| 30 mm wall | Worst exterior point crossed the near face by less than 0.000001 m |
| Moving support | Center rose 0.397 m, five supported samples, no crossing, support cleared after the platform moved away |

## Contact and replacement

The [logic suite](check.py) passed 26 cases each with one and four workers. Both head-on orders maintained at least 0.861 m center separation. Peak axial compressions were 19.6 and 18.9 mm, exchanging sides on reverse registration. Once the pair separated, the final 86 samples in both head-on orders and 82 in the glancing case had no additional corrections or friction work. See the [rigid reactions](README.md#rigid-reactions-on-2026-12-19) for the five block cases.

On zero-based tick 27 the water skin replaced the coarse surface at a center distance of 0.882 m. The adapter reported six corrections for that step at the next pre-step. Across 120 ticks the 36 exterior points of the pair matched the unswapped trajectory, including inferred velocities, at the precision of the recorded samples. Each cage kept 19 particles, 32 cells and 67 edges.

### Drawing the completed step

In the native versus GPU boundary comparison, the two objects initially appeared about four pixels farther apart per side on the GPU path. Their offsets reversed after impact. Godot sends `physics_frame` before stepping Jolt. The native surface samples the completed step at `frame_pre_draw`. Reading points at the physics signal left the custom skin one step behind.

The rendered probes now update both custom skin paths at `process_frame`, after the simulation step. The physics trace still samples at the same phase as before. At `frame_pre_draw`, the [Forward+ checks](check-gpu.ps1) compare each position in the upload buffer with its current exterior point. They cover 120 uploads each for the 34- and 16-point explicit boundaries and 93 uploads each for the two 18-point water cages. The explicit meshes retain their RIDs throughout. These are host position checks. The paired views below cover rendered appearance.

The largest distance between a submitted point and its current position fell from 12.31 mm for the explicit meshes and 15.69 mm for the water skins to zero at the recorded precision. The native and corrected explicit silhouettes' centers agreed within 0.01 px on the nine views, measured separately for the two colors. A temporary copy using the old phase returned exit code 1 on both draw checks. Explicit GPU mode also rejects a headless run.

## Existing player, generated entries and failure handling

The release editor, the clean local build and the patched build all passed `water_folds`, `phase_one_slot`, `tunnel_camera`, `phase_three_loop` and `tunnel_side`. The slot took 10.200 s on all three. Width went from 1.110 m to 0.376 m and recovered to 1.076 m. Wall overlap was 0.002 m. These tests run the existing player on each engine. The experimental cage has no full traversal controller. Its fixed-plate check exercises the applicable time, overlap, recovery and volume criteria separately.

The [dual-entry check](../tests/test_island_playground.gd) instantiated both generated roots on the release editor and both local builds. Two missing local imports for Bow and Club were rebuilt from tracked sources before retesting. No defaults, model sources or scene nodes changed. After the fixes below, all three editors passed `island_playground`, `slime_cargo` and `island_cycle`.

The first local editor runs exposed a sampling issue. Comparing two render frames measured the two log drops after 11 and 10 physics steps on **both** local builds, giving 0.027 m difference at a 0.025 m limit. Two render frames also let the respawn fall to 0.691 m over 16 ticks, with the correct density of 0.35. The test now samples the drops and respawn at the same physics phase after two physics ticks. The log height difference fell below 0.000001 m and wake speed was 1.087 m/s on all three editors. The test kept the original 0.025 m, 0.6 m/s and 0.7 m thresholds. Only test timing changed.

The [shore cargo check](../tests/test_slime_cargo.gd) exposed a separate initialization error in [shore respawns](../scripts/gen/islet.gd). The first transition from local to world coordinates registered as roughly 1,640 m/s. The headless run sampled the character off the platform. Respawning now sets zero initial velocity before entering the tree, as for water form creation. The test checks the initial speed and requires ground contact before measuring acceleration. After the same 70 settling ticks, the empty and stone-loaded starts measured 1.249 and 0.616 m/s respectively. The existing inertia thresholds are unchanged.

An isolated copy of the probe deliberately required a positive volume for the pinned inversion and, separately, an incorrect Jolt version. Both checks returned exit code 1 and the runner rejected both.

### Checks outside the prototype

The release editor passed 64 of 66 gameplay cases in the first full run. The cargo fix above passed on retest. The other failure, [guard contact](../tests/test_guard_contact.gd), reproduced on the release editor and both local builds. The club used the bow's release frame to set its playback speed. It had already hit when the third whip arrived.

The first quick run passed document and scene checks. Of 64 Python tests, 56 passed and four were skipped. Four model review and evidence tests also failed on an isolated copy of the relevant files from `d29d917`. It lacked the local Ashen Dawn whole v1 Blender snapshot, one result lacked `source_sections` and six of eight expected context images were available.

On retest, the club's swing midpoint aligns with the 0.85 s windup. Bow release, contact geometry and damage are unchanged. In the local board pair `20261219-202935-guard-club-timing`, the test applies hits directly at ticks 2, 26 and 50. The player now retains full volume at tick 50 with the guard still attacking at one health point. The single volume drop to 90% first appears at tick 52, previously tick 49. Both 3 s clips show 90 physics ticks at half speed. All 12 paired views, synchronized playback, seeking and full decoding were checked.

The [model review checks](../tests/test_model_review.py) cover missing files separately from corrupted inputs. Missing projects produce a warning and skip assembly. Pinned renders remain available by ID. Missing profiles and surfaces produce warnings and omit the affected measurements. Only the [two profile hashes](../production/models/ashen_dawn/spatial/b_53252e04b5432a009dc7/sections.sha256.json) from `945856d` are retained for integrity checks.

The release editor passed all 66 gameplay cases on the full rerun. The clean and patched local builds also passed `guard_contact`. The final quick check ran 71 Python tests with no failures. The four skips were two Crest tests and two original-model subtests. All four passed separately with PyYAML and verified copies of the Hero1 and Ashen Dawn originals in a temporary directory.

## Local Forward+ comparisons

The board's **自定义对比** group contains all eight XPBD entries. At 60 Hz physics and 30 fps playback, seven pairs show one frame every two ticks at normal speed. The shore pair shows every tick at half speed, 45 ticks per load. Both sides of each pair have matching camera paths, inputs, frame names and image sizes. The 69 pairs of PNGs were inspected. The [board test](../tests/model_board_browser.py) decoded both views, started both videos together, checked playback within 0.12 s and sought to 65% within 0.05 s. Both timelines landed at 1.30 s in the 2 s clips, 5.85 s in the 9 s clips and 1.95 s in the shore pair.

All 16 H.264 clips decoded end to end, 1,860 frames total. The board reads these local files from the ignored `screenshots/review` directory. To repeat the playback check on this workspace, use a Python environment with Pillow, imageio-ffmpeg and websocket-client.

```powershell
./tools/with-temp.ps1 {
    param($scratch)
    $chrome = "C:\Program Files\Google\Chrome\Application\chrome.exe"
    $pairs = '20261219-164020-xpbd-solver', '20261219-165009-xpbd-cycles', '20261219-165728-xpbd-withdraw', '20261219-180941-xpbd-shore-spawn'
    $pairs += '20261219-182021-xpbd-boundary', '20261219-182050-xpbd-water-skin'
    $pairs += '20261219-182333-xpbd-boundary-draw', '20261219-182333-xpbd-water-draw'
    python -B tests/model_board_browser.py $chrome $scratch --real --pairs @pairs
    if ($LASTEXITCODE) { throw 'Comparison playback failed' }
}
```

| Board entry | v1 | v2 | Inspection |
|---|---|---|---|
| 20261219-164020-xpbd-solver | [PNG](../screenshots/review/20261219-164020-xpbd-solver/v1/014.png) · [Video](../screenshots/review/20261219-164020-xpbd-solver/v1/motion.mp4) | [PNG](../screenshots/review/20261219-164020-xpbd-solver/v2/014.png) · [Video](../screenshots/review/20261219-164020-xpbd-solver/v2/motion.mp4) | 3840 × 2160, 2 s. Contact and the coarse-to-water switch remain aligned. Both bodies partly leave the same fixed view at the end. |
| 20261219-165009-xpbd-cycles | [PNG](../screenshots/review/20261219-165009-xpbd-cycles/v1/209.png) · [Video](../screenshots/review/20261219-165009-xpbd-cycles/v1/motion.mp4) | [PNG](../screenshots/review/20261219-165009-xpbd-cycles/v2/209.png) · [Video](../screenshots/review/20261219-165009-xpbd-cycles/v2/motion.mp4) | 1280 × 720, 9 s. The third flattening is level in v2. In v1 the poles have turned diagonally. |
| 20261219-165728-xpbd-withdraw | [PNG](../screenshots/review/20261219-165728-xpbd-withdraw/v1/158.png) · [Video](../screenshots/review/20261219-165728-xpbd-withdraw/v1/motion.mp4) | [PNG](../screenshots/review/20261219-165728-xpbd-withdraw/v2/158.png) · [Video](../screenshots/review/20261219-165728-xpbd-withdraw/v2/motion.mp4) | 1280 × 720, 9 s. The cage stays level in the gap and recovers on the way out. The baseline rolls and loses its level hold. |
| 20261219-180941-xpbd-shore-spawn | [PNG](../screenshots/review/20261219-180941-xpbd-shore-spawn/v1/001.png) · [Video](../screenshots/review/20261219-180941-xpbd-shore-spawn/v1/motion.mp4) | [PNG](../screenshots/review/20261219-180941-xpbd-shore-spawn/v2/001.png) · [Video](../screenshots/review/20261219-180941-xpbd-shore-spawn/v2/motion.mp4) | 1280 × 720, 3 s. Both versions land on the platform in Forward+. The logged first velocity sample drops from about 1,640 m/s to zero for both loads. Only the headless run reproduced the fall. |
| 20261219-182021-xpbd-boundary | [PNG](../screenshots/review/20261219-182021-xpbd-boundary/v1/014.png) · [Video](../screenshots/review/20261219-182021-xpbd-boundary/v1/motion.mp4) | [PNG](../screenshots/review/20261219-182021-xpbd-boundary/v2/014.png) · [Video](../screenshots/review/20261219-182021-xpbd-boundary/v2/motion.mp4) | 1280 × 720, 2 s. Native surface and GPU surface before the timing fix. The concave cutout remains visible, with a small position offset on approach. |
| 20261219-182050-xpbd-water-skin | [PNG](../screenshots/review/20261219-182050-xpbd-water-skin/v1/014.png) · [Video](../screenshots/review/20261219-182050-xpbd-water-skin/v1/motion.mp4) | [PNG](../screenshots/review/20261219-182050-xpbd-water-skin/v2/014.png) · [Video](../screenshots/review/20261219-182050-xpbd-water-skin/v2/motion.mp4) | 1280 × 720, 2 s. CPU and GPU water skin before the timing fix. Both switch resolution on contact and separate without a visible split. |
| 20261219-182333-xpbd-boundary-draw | [PNG](../screenshots/review/20261219-182333-xpbd-boundary-draw/v1/014.png) · [Video](../screenshots/review/20261219-182333-xpbd-boundary-draw/v1/motion.mp4) | [PNG](../screenshots/review/20261219-182333-xpbd-boundary-draw/v2/014.png) · [Video](../screenshots/review/20261219-182333-xpbd-boundary-draw/v2/motion.mp4) | 1280 × 720, 2 s. GPU boundary before and after changing the upload phase. The corrected pose lines up with the native surface in the earlier comparison. |
| 20261219-182333-xpbd-water-draw | [PNG](../screenshots/review/20261219-182333-xpbd-water-draw/v1/014.png) · [Video](../screenshots/review/20261219-182333-xpbd-water-draw/v1/motion.mp4) | [PNG](../screenshots/review/20261219-182333-xpbd-water-draw/v2/014.png) · [Video](../screenshots/review/20261219-182333-xpbd-water-draw/v2/motion.mp4) | 1280 × 720, 2 s. GPU water skin before and after changing the upload phase. The position stream now follows the completed step. |

The last four pairs use the same four-worker build. The first two of these compare render paths. The last two compare upload timing with each path held fixed. Disposable copies used orthographic sizes of 2.1 m for the explicit pair and 2.7 m for the water pair to keep both objects in view through separation.

The first v1 is the starting experimental solver in this workspace. The cycle v1 precedes torque balancing. The passage v1 includes torque balancing and precedes the gap limit. The latter two baselines failed their new physical checks as expected. Their footage is retained. These are different controlled rounds. The first clip is a regression comparison of two experimental builds. It does not demonstrate stock soft–soft contact. The passage camera follows a commanded path, so a different body position after release is an observed outcome. Headless measurements are the reference for exact tick data. The render callback can expose the next position before the script samples the exit coordinate.

## Owner decisions

| Decision | State |
|---|---|
| Feel of mutual contact and shared block pushes | Awaiting owner playtest |
| Active shape, low-roof release and recovery | Awaiting owner playtest |
| Skin appearance during contact and timing trade-offs | Awaiting owner review |
| Change default play, publish or archive | No approval recorded. Keep the experiment opt-in and the change active. |

No player locomotion, buoyancy, inventory, camera or gameplay scene has been migrated. The probes cover prescribed impulses and synthetic terrain. Further claims about playable traversal, high-speed crossings, edge-only collisions, arbitrary nonconforming meshes or target frame budgets need separate evidence.

## Timing protocol

The [benchmark](benchmark.py) runs on Windows x64, Core i9-13900KF, RTX 5070. Both local editors use Godot 4.7.2 Mono at [ed1daf0bf](https://github.com/godotengine/godot/tree/ed1daf0bf001b61586d9930840f2f1394092c079), bundled Jolt 5.5.0, MSVC 14.51, Windows SDK 10.0.26100.0, Python 3.12 and SCons 4.10.1. The local clean control and patched trees came from the same tag with LF checkouts. The [build flags](build.ps1) match, including `optimize=none`. Only the experimental build includes the patch series and custom module. The installed release editor is a separate gameplay control.

The [fixture](benchmark.gd) uses a 60 Hz fixed step, five soft iterations, 1 kg, 0.45 m radius, stiffness 0.6, zero gravity, zero damping, no input and no water forces. The native control uses an 18-point shell. The player control uses the water mesh (729 vertices including UV duplicates) and the existing controller with fold resistance enabled. The experimental cage uses 18 exterior particles plus one center, 32 cells and 67 edges. These are different workloads. Native and player controls lack reciprocal soft contacts and active rest-length control. Only the experimental build exposes stage counters.

Jolt 5.5 checks its per-body flag when deciding whether a native soft body can sleep. Each timed body has sleep explicitly disabled. The harness rejects a sleeping participant on any measured tick. This matters for the six initially stationary members of the eight-body cases. Pilot runs using just the world-level switch are excluded from the timing tables.

| Fixture | Initial conditions |
|---|---|
| Single | One body launched at 1.2 m/s |
| Isolated | Eight bodies spaced 4.95 m apart, outer bodies launched inward at 1.2 m/s |
| Pairs | Four independent head-on pairs in parallel lanes, 2 m initial separation, ±1.2 m/s |
| Dense | Eight bodies spaced 0.92 m apart, same outer launches as isolated |
| Coupled | Two bodies pushing the same free 3 kg block at 1.2 m/s forward and 0.264 m/s inward |
| Active | One cage commanded to 0.65, 1.25 and 1.0 at 60-tick intervals |

Each headless cell pools three fresh processes, 30 warmup ticks then 180 measured ticks each. The two editor builds alternate order between repeats. The harness compares each body's first surface point with its own one-worker control and checks the event counts across runs. Times below are **median / nearest-rank P95 in microseconds**. The whole interval runs from just before awaiting the physics signal to resumption. It includes Godot processing and scheduling. Reading trace samples and the separate skin test are outside this interval.

The Jolt interval brackets `PhysicsSystem::Update` in the space. Target refresh runs earlier in the adapter. Pair collection covers grouping by swept bounds. Query includes rigid shape gathering and plane determination. Internal covers prediction, constraints and actuation balancing. Contact covers both projection directions and friction. Response includes velocity reconstruction and rigid collision. Wait is the longest member's combined elapsed time from query completion to group dispatch and from group completion to serial finalization. It can include useful work on other groups. Writeback includes the reaction observer. Work across bodies is summed once per contributor or group. Jolt and wait are maxima across bodies. Overlap, tracing, volume checks and uninstrumented work prevent adding these columns into a wall-clock total.

### Reading the results

The clean head-on control crossed to a signed center gap of −2.800 m on both worker counts. The cage maintained positive separation. With four workers, the eight isolated native shells cost 147 µs at the median in both builds. Eight isolated cages cost 345 µs and dense contact raised this to 517 µs. Four workers improved the dense cage median from 971.5 µs, with a smaller change in P95 from 1,239 to 1,116 µs. Disconnected groups can overlap while a connected component still has one serial writer.

The earlier exploratory four-worker dense player timings included a patched P95 of 41.262 ms and a clean repeat at 41.819 ms. Those runs had variable scheduling and used only the world sleep setting. In the final matched runs the dense player measured 18.711 ms P95 on the clean build and 18.748 ms on the patched build. These observations do not establish a release performance budget or isolate a cause for the earlier spikes. Neither the water controller nor skin work is included in the bare cage column.

### Whole interval in µs

| Workers / fixture | Clean native | Patched native | Clean player | Patched player | Cage |
| --- | ---: | ---: | ---: | ---: | ---: |
| 1 / single | 72/100 | 73/106 | 1503/1737 | 1516/1713 | 146/179 |
| 1 / isolated | 254/305 | 250/305 | 11571/12215 | 11706/12192 | 844/932 |
| 1 / pairs | 249/292 | 253/295 | 11748.5/26940 | 11821.5/27026 | 840/985 |
| 1 / dense | 253/312 | 254/302 | 19190/23254 | 19247.5/23465 | 971.5/1239 |
| 1 / coupled | 104/146 | 105/142 | 4486/8896 | 4557/8900 | 253/322 |
| 1 / active | — | — | — | — | 197/229 |
| 4 / single | 101/135 | 101/137 | 1272/1452 | 1288/1444 | 182/221 |
| 4 / isolated | 147/192 | 147/210 | 7229.5/7589 | 7303/7652 | 345/418 |
| 4 / pairs | 150/195 | 147/192 | 7291/22463 | 7387.5/22448 | 349/512 |
| 4 / dense | 150/205 | 150/203 | 14799/18711 | 14889.5/18748 | 517/1116 |
| 4 / coupled | 112/156 | 114/150 | 3553.5/7791 | 3618/7883 | 207/317 |
| 4 / active | — | — | — | — | 225/265 |

### Stage costs for the cage in µs

| Workers / fixture | Jolt | Targets | Pairs | Query | Internal | Contact | Response | Wait | Writeback |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 / single | 121.1/138.4 | 0/0 | 0.4/0.7 | 2.3/3.3 | 48.3/51.8 | 0.3/0.5 | 1.8/2 | 3.4/5.6 | 0.1/0.2 |
| 1 / isolated | 792.35/870.4 | 0/0 | 4.1/5 | 21.8/23.5 | 387.35/413.2 | 1.7/2.4 | 14.6/15.8 | 627.9/691.4 | 0.5/0.7 |
| 1 / pairs | 788.5/909.5 | 0/0 | 4.2/5.1 | 21.1/22.8 | 386.45/418.7 | 1.7/2.7 | 14.5/16 | 626.6/734.5 | 0.5/0.7 |
| 1 / dense | 917.8/1182.5 | 0/0 | 4.3/5.3 | 23.4/25.9 | 384.35/409.3 | 132.35/336.5 | 14.1/15 | 745.4/925.2 | 0.5/0.8 |
| 1 / coupled | 219.4/277.2 | 0/0 | 0.8/1.5 | 4.3/6.6 | 95.9/108.1 | 0.5/21 | 3.6/4.2 | 91.6/107.4 | 0.2/0.3 |
| 1 / active | 168.7/187.7 | 0/2.4 | 0.4/0.7 | 2.4/3.5 | 93.8/95.8 | 0.3/0.5 | 1.8/2 | 3.7/5.7 | 0.1/0.2 |
| 4 / single | 149.65/174.5 | 0/0 | 0.4/0.7 | 2.8/4.4 | 48.1/51.9 | 0.3/0.5 | 1.8/2 | 7.1/11.9 | 0.1/0.3 |
| 4 / isolated | 295.45/355.8 | 0/0 | 4/4.8 | 25.35/30.1 | 390.2/420.4 | 2/2.7 | 14.8/15.8 | 113.1/156.3 | 0.7/1 |
| 4 / pairs | 296.5/452 | 0/0 | 4.3/5.1 | 24.9/31.1 | 387/432.4 | 2/3.2 | 14.9/16.1 | 113/228.9 | 0.7/1 |
| 4 / dense | 464/1063.2 | 0/0 | 4.5/5.2 | 27.5/34.7 | 389.5/432.2 | 133.2/338.3 | 14.7/16.2 | 272.6/660.3 | 0.7/0.9 |
| 4 / coupled | 164.2/272.1 | 0/0 | 1/1.5 | 5.6/8.4 | 96.9/102.5 | 0.5/21.1 | 3.6/4 | 10.5/22.6 | 0.2/0.4 |
| 4 / active | 192.6/219.2 | 0/2.5 | 0.4/0.7 | 3/5.1 | 93.7/96.9 | 0.2/0.5 | 1.8/2 | 7.1/11.4 | 0.1/0.3 |

### Events per 180 ticks and costs on event ticks in µs

Each correction counts a sample and its supporting cell once. Writes count per-cage native rigid contributions. A group contains at least two candidates, even on a tick with no correction. Counts repeated exactly. The last three columns select ticks with actual soft corrections, rigid contributions and timed target updates respectively. A dash indicates the event or capability is absent.

| Workers / fixture | Corrections | Writes | Grouped ticks | Peak groups | Correction ticks | Contact | Writeback | Targets |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 / single | 0 | 0 | 0 | 0 | 0 | — | — | — |
| 1 / isolated | 0 | 0 | 0 | 0 | 0 | — | — | — |
| 1 / pairs | 144 | 0 | 6 | 4 | 4 | 378.6/410.6 | — | — |
| 1 / dense | 1023 | 0 | 180 | 2 | 60 | 218.05/465.4 | — | — |
| 1 / coupled | 32 | 6 | 10 | 1 | 4 | 80.85/104.2 | 4.8/7 | — |
| 1 / active | 0 | 0 | 0 | 0 | 0 | — | — | 2.2/2.6 |
| 4 / single | 0 | 0 | 0 | 0 | 0 | — | — | — |
| 4 / isolated | 0 | 0 | 0 | 0 | 0 | — | — | — |
| 4 / pairs | 144 | 0 | 6 | 4 | 4 | 383.7/446.7 | — | — |
| 4 / dense | 1023 | 0 | 180 | 2 | 60 | 220.35/448.3 | — | — |
| 4 / coupled | 32 | 6 | 10 | 1 | 4 | 81.65/104.1 | 5.1/7.3 | — |
| 4 / active | 0 | 0 | 0 | 0 | 0 | — | — | 2.1/2.6 |

### Separate Forward+ skin comparison in µs

One hidden 1280 × 720 Vulkan run per configuration after correcting the upload phase, VSync disabled. The skin columns measure work on the host for both bodies over 85 samples after the switch. The interval includes waiting for the physics and process signals, sampling probe positions and updating both skins. Each GPU skin keeps its render mesh and uploads 288 bytes per update for 93 updates. Submission time excludes GPU execution, initial binding and the separate draw assertions.

| Workers | CPU reconstruction | Interval with CPU skin | GPU submission | Interval with GPU skin |
| --- | ---: | ---: | ---: | ---: |
| 1 | 17346/17500 | 18195/18772 | 40/61 | 632/1321 |
| 4 | 17538/17944 | 18351/19109 | 46/66 | 629/896 |

### Run-to-run variation in µs

Per-run whole intervals for the three cage contact cases and the dense water player are included to expose variability.

| Workers / body / fixture | Trial 1 | Trial 2 | Trial 3 |
| --- | ---: | ---: | ---: |
| 1 / stock player / dense | 19177/23140 | 19252.5/23254 | 19134.5/23306 |
| 1 / patched player / dense | 19175.5/23154 | 19316/23466 | 19286/23562 |
| 1 / cage / pairs | 829/985 | 843.5/931 | 849.5/959 |
| 1 / cage / dense | 966.5/1237 | 976/1200 | 969.5/1254 |
| 1 / cage / coupled | 251/304 | 252/316 | 257/335 |
| 4 / stock player / dense | 14826.5/18773 | 14814.5/18794 | 14722.5/18498 |
| 4 / patched player / dense | 14925/18748 | 14905.5/18722 | 14844.5/18774 |
| 4 / cage / pairs | 344/485 | 351/487 | 350/521 |
| 4 / cage / dense | 511/1081 | 517/1116 | 529/1128 |
| 4 / cage / coupled | 208/297 | 208/318 | 204.5/320 |
