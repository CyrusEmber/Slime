# River valley verification

## Build and scope

The authored plan uses seed 2485. The 512 × 512 m rectangle includes the existing island, mainland, sound and estuary. It lives inside the wider ocean test area. The mainland samples a 416 m square at 0.5 m, with 833 × 833 shared vertices per field. The island mesh, 1024² Beach grid and 512² standalone River grid retain their existing sampling. The valley uses the tidal sea level, its own bed and currents, and the existing Crest renderer. Industries supply local scenes, motion, people and pickups. The project still uses its original inventory and survival systems.

Godot 4.7.2, Forward+, Jolt and the project's SlimeCage3D build were used on Windows. Headless traversal used 60 fixed steps per second. The normal F5 and F6 entries still start facing the gate. For this plan the player starts next to the waypost at local Z 12.26, 2.24 m nearer the gate. Turn around for the bridge. F7 opens the atlas. Select 07–12 and choose 在此试玩 for a short route to a specific place. R during that run returns to its road entrance.

## Generation and travel

- `test_valley_plan` checks half-open cell boundaries, seed separation, atomic format rejection, legacy drafts and weather shelter seams.
- `test_valley_geography` exercises the stock world and seeds 0, 3, 17, 76, 81, 2026, 13337, 987654, 704456219 and 2147483647. It checks the watershed, road graph, dry lots, berths, route continuity, reservations, replay and reversible edits. Seed 81 fits a standard pier after a finer survey. Seed 76 needs one extra span. A narrow exclusion moves the site without changing its roll. A protected coastline blocks it. Removing the mask restores the same site and spans. Seed 704456219 supplies the four-bridge case.
- `test_valley_editor` covers 1280 × 720, 1920 × 1080 and 3840 × 2160, pan and zoom, local refresh, locks, 0% and 100% placement, trial at the pottery, restart, F7 return, legacy load and restoration. The in-memory plan survives the trip. A separate temporary JSON save and reload checked the authored fields without replacing a player draft.
- `test_valley_play` checks contact geometry, physical crossings and passages. Use `-- --shoal` for the extended quay on seed 76. The GPU run additionally compares uploaded MultiMesh transforms and reads live water fields. The headless run has no GPU water simulation.
- `test_valley_travel` starts at the gate in the play entry. The short regression checks the drawbridge, causeway and first mainland bend. The extended `--tour` run uses the same body and camera from the gate to the spring jetty. It takes the pottery spur in both directions and returns via the longer loop. A near-parallel support direction uses the small-angle limit to avoid an underflowing rotation axis when moving from a slope onto a long flat.
- `tools/check_ocean_regions.gd` passed on the GPU. It visits the 30 offshore examples, the original river, beach and lake and checks helm movement and return. For valley plans, the demonstration fleet and river travel together 544 m to the north.

On the final terrain, the three continuous walks totalled 3,463.36 m using only movement input. Each kept its original character and camera and reached the end of the spring jetty. The measurements track horizontal travel at each physics tick. The minimum height is measured from the sea datum.

| Terrain seed | Roads visited | Bridges | Distance, m | Minimum body centre, m |
| --- | ---: | ---: | ---: | ---: |
| 2485 | 8 / 8 | 6 | 1,158.83 | 0.926 |
| 76 | 8 / 8 | 5 | 1,135.20 | 0.892 |
| 704456219 | 8 / 8 | 4 | 1,169.33 | 0.889 |

| Contact check | Default | Seed 76 | Seed 704456219 |
| --- | ---: | ---: | ---: |
| Individually placed tree and rock bodies | 2,286 | 2,360 | 2,380 |
| Stationary structural pieces checked against rendered geometry | 3,098 | 2,966 | 2,888 |
| Structural triangles | 48,172 | 46,588 | 45,652 |
| Local structural bodies | 1,337 | 1,303 | 1,288 |
| Pitch-matched solid deck sections, 0.18 m thick | 75 | 63 | 56 |
| Ground rays | 4,372 | 4,382 | 4,372 |
| Ground holes | 0 | 0 | 0 |
| Largest sampled contact height error | 0.0315 mm | 0.0309 mm | 0.0321 mm |
| Road clearance probes | 1,616 | 1,688 | 1,784 |
| Obstructions | 0 | 0 | 0 |
| Supplies collected | 12 / 12 | 12 / 12 | 12 / 12 |

Seed 704456219 uses the same shoal fixture with only the terrain seed and its expected value replaced in the temporary test script. These three maps cover six, five and four bridges respectively. The two alternative maps also passed with the live 4K Crest simulation and all five reflection finishes.

No sparse or overlapping compound warning was emitted by the debug collision auditor during the three play checks. At each site, the two collections of structural triangles matched, including winding and the number of repeated faces. The structural comparison uses the generator's load-bearing criteria and excludes moving parts, lamps, small ornament and the separately checked decks. The rays sample the surface and seams. They do not bound every possible contact.

The extended geography runs applied the same survey assertions to 1,024 distinct seeds. `test_valley_geography.gd -- --sweep` covers integers 1 through 512. `-- --spread` takes one deterministic sample from each of 512 equal intervals in the full F7 terrain seed range and includes both endpoints. Every survey produced six reachable sites and eight roads. After grading the lock entrance both runs passed again, including a dry, level check of all 6,144 arrival points. At all nine samples around each arrival, the terrain and water bed match the centre elevation. These runs check the generator and the route graph. The physical walks are separate.

| Geography mode | Four bridges | Five bridges | Six bridges |
| --- | ---: | ---: | ---: |
| Consecutive | 0 | 305 | 207 |
| Full range | 1 | 313 | 198 |

In the final 4K run on seed 2485 live GPU samples gave 4.200 m and 4.210 m depth at the lakes, 1.943 m in the main channel and zero at the mill approach. The channel flow was (−0.122, 0.443) m/s in XZ. On all three maps each lake and the channel had ten underwater weather observations, with no snow on the submerged player.

The standalone River fixture in `test_weather_wind` originally spawned a radius 0.5 m primitive with its centre 0.82 m above sea level over a 0.695 m bed. That starts 0.375 m inside the bed. Both the six-region control and the valley rebounded before a valid GPU observation. The original drop still runs for 45 frames. A second 45-frame drop places a half-volume primitive at the same elevation in a pool with verified collision clearance. This is where the test requires a positive number of submerged observations, no exposure and zero snow. No gameplay water or contact threshold was adjusted for this check.

On the rebuilt GPU player, the six-region control and the valley each gave 11 water contacts and no submerged centre during the original drop. The second drop gave 41 contacts and seven submerged observations in both scenes. Both passed the snow and exposure checks. The standalone current moved the body downstream for both wind directions.

## Visual evidence

All 16 linked reviews are available under 自定义对比 on the project board. They include 119 pairs of still views, counting the repeated world overview. Each pair includes matching PNG names and a 3840 × 2160 H.264 movie at 30 fps. The movie checks compare 180 presentation timestamps and seek both versions at 0.75, 2.25, 3.75 and 5.25 s. Review of evidence and player acceptance are separate.

- [Final world and F7](../../../screenshots/review/20261224-054943-valley-kingdom-512-final/) is the complete run on 9C3F5323F0 after the lock landing and editor changes. The 11 original stills and video are byte-identical to the original baseline. The [updated overview](../../../screenshots/review/20261224-054943-valley-kingdom-512-final/v2/04_mainland.png), [atlas](../../../screenshots/review/20261224-054943-valley-kingdom-512-final/v2/11_F7.png) and [flyover](../../../screenshots/review/20261224-054943-valley-kingdom-512-final/v2/motion.mp4) use the final game. All 11 pairs were inspected and both movies passed the timing and seek checks.
- [First full playable version](../../../screenshots/review/20261224-030833-valley-kingdom-512-playable/) uses the original working-tree capture for v1. Both versions use the same seed, review hour and scripted views. The opening player camera follows the changed spawn. The final editor view fits the new extent. The middle views use the same world coordinates.
- [F7 terrain control](../../../screenshots/review/20261224-025933-valley-terrain-seed/) shows the same map change from 2485 to 76 at the port. In v1 the existing loader reads a temporary draft. In v2 two key presses and Enter apply the seed directly. Both clips have the same map centre, views, zoom and frame sequence. The checks also type 1234 in the 1280 × 720 editor and verify that the four numbered camera shortcuts do not take over.
- [Local approaches](../../../screenshots/review/20261224-014050-valley-approaches/), [signs and spring](../../../screenshots/review/20261224-014707-valley-spring-road/), [causeway](../../../screenshots/review/20261224-020538-valley-causeway/) and [F7 trial controls](../../../screenshots/review/20261224-021812-valley-editor-trial/) cover the local refinements.
- [Shoal control and extended quay](../../../screenshots/review/20261224-024649-valley-quay-76-replay/) is a supplementary seed 76 replay. No original pre-fix footage exists for this randomly discovered case. The control replay uses the previous fixed-length coarse survey with the same terrain, weather, views and timing. It resolves five sites. The full survey resolves six. The matched views cover the new pier, mooring, boat, lighthouse and inland approach.

## Generation cost

The local terrain benchmark compared the serial builder to the 16-strip worker implementation on seeds 2485, 2026, 0, 3, 17, 13337 and 987654. Natural and finished heights, vegetation, river curves, lake centres and packed water beds matched on all seven. Elapsed field construction ranged from 1,852 to 2,046 ms in serial and 637 to 728 ms in parallel. For the default seed it fell from 1,902 to 637 ms. This isolates the field. It excludes rendering, loading the city and constructing the other scene nodes.

## Regression scope

The project Godot runner on the same 9C3F5323F0 executable for every case reported **81 of 95** passes. All five valley cases, region editing, the islet, the playground, the outpost, kingdom overview and stairs, collision audit, driftwood, vegetation contact and weather passed. No process crashed. This run preceded the final lock landing check. After grading, all five valley cases and `test_poi_regions` passed again, followed by the 4K editor and play checks.

The 14 failing cases are grouped by their first failure. The six-region controls use the same source tree without the mainland or the six new sites. They can isolate the contribution of the world plan, but do not isolate every change to local scripts or the engine.

| Cases | Failing check and comparison |
| --- | --- |
| `test_abbey`, `test_kingdom_depths`, `test_depths_encounters` | The timed walks (`tests/test_abbey.gd:5` and `tests/test_kingdom_depths.gd:83`) and cellar web (`tests/test_depths_encounters.gd:53`) failed on both maps. The underground return missed the street in the valley. The control missed the first turn. |
| `test_event_audio`, `test_water_menu` | The control also missed the swing and shot events at `tests/test_event_audio.gd:131` and the movement check at `tests/test_water_menu.gd:126`. |
| `test_homestead`, `test_water_combat`, `test_phase_three` | With the den checkpoint on both maps, grinding grain (`tests/test_homestead.gd:193`), hitting both targets (`tests/test_water_combat.gd:112`) and the kiln trip (`tests/test_phase_three.gd:90`) failed. |
| `test_phase_two_kiln`, `test_island_cycle` | The standalone kiln and island cycle at `tests/test_island_cycle.gd:27` each missed part of firing and collection at `tests/test_phase_two_kiln.gd:59`. Hauling clay and rejecting an empty kiln passed. |
| `test_audio`, `test_phase_one_rock`, `test_phase_one_route`, `test_slime_forces` | Independent fixtures missed jump audio at `tests/test_audio.gd:58`, the water exit at `tests/test_phase_one_rock.gd:76`, the route at `tests/test_phase_one_route.gd:46` and slope thresholds at `tests/test_slime_forces.gd:74,95`. The 30° case gave 0.1643 m rollback and 4.0538 m drift with and without the small-angle rotation guard. |

Temporary input diagnostics retained the original 0.16 m waypoint radius. Sprinting cleared the abbey in both directions. Sprinting for the first 32 ticks of the fire approach let the character burn the web and pass through. A sprint with slower turns on the clay trip missed the 820-tick street return at local Z 3.050. Continuing from that failure took another 19 ticks to enter the waypoint. The same character then reached the smithy and collected the fired shell. All three formal failures remain recorded.

Survival fixtures that require the den now select its existing checkpoint after loading the real gate start. The build menu, chia gel, foraging, phase-three loop and water evolution checks passed. The kiln fixture accounts for shells already on the pottery and lock shelves and checks that the item collected is the one the kiln produced. The start-street walk and jump checks in `test_islet.gd` measure clearance to an actual city surface on the raised lot. They reject missing city hits and retain the existing height, motion and framing limits. The separate natural-ground case still uses the height sampler.

The project's Python quick run had 26 failures, one error and four skips across 129 tests. These concerned model review data at `tests/test_model_evidence.py:168` and `tests/test_model_review.py:85,120,185`, including missing references and unexpected art paths. This work leaves that data alone.

## 4K performance

[`tools/profile_valley.gd`](../../../tools/profile_valley.gd) visits the six-region control, valley twice and the control again in a single process. It uses the play scene, seed 2485, weather seed 5821, 15.5 h, the same gate camera and a primitive spawned at the same shallow crossing in mist. Each visit warms 68 rendered frames then measures 192 with real elapsed time. The bank is a repeatable nearby view. The original 6 FPS screenshot has no replay, exact camera pose or matching engine snapshot.

Windows, RTX 5070, Vulkan Forward+, native 3840 × 2160, 4× MSAA, 60 Hz physics. The stored F3 profile was Low shadows with temporal sun denoising off. These settings were left in place for both maps and both engine builds. Build 5B312101E0 had the adaptive directional filter and a uniform branch around an atomic history update. A GPU profile put the gate's opaque pass near 28.6 ms. An isolated temporary build removing only the inactive atomic store reduced the full gate GPU time from about 42 to 9.16 ms.

The project overlay now uses one bit of the existing per-view pipeline specialization for available history. A material can request early fragment tests only when it preserves depth and coverage. The history resolve, tap counts and shadow footprint are unchanged. The rebuilt player was 80DA636E62.

| Map and view | Before, FPS | Rebuilt, FPS | Rebuilt frame p95, ms | Rebuilt GPU mean, ms |
| --- | ---: | ---: | ---: | ---: |
| Control gate | 22.2 / 22.4 | 91.8 / 93.7 | 16.53 / 16.40 | 9.25 / 9.03 |
| Valley gate | 22.4 / 22.5 | 94.0 / 93.5 | 16.32 / 16.39 | 9.05 / 9.17 |
| Control bank | 33.2 / 33.8 | 68.5 / 69.5 | 22.71 / 22.72 | 12.29 / 12.38 |
| Valley bank | 34.0 / 34.6 | 69.5 / 67.4 | 22.83 / 23.10 | 12.28 / 12.55 |
| Mill | 40.7 / 41.0 | 95.8 / 92.3 | 16.21 / 16.50 | 9.08 / 8.85 |
| Timber | 45.2 / 45.5 | 89.6 / 90.2 | 17.79 / 18.02 | 8.51 / 8.56 |
| Harbour | 58.0 / 58.8 | 101.7 / 102.2 | 15.55 / 15.49 | 7.83 / 7.80 |
| Lock | 42.6 / 43.2 | 86.0 / 87.8 | 17.77 / 17.38 | 9.06 / 8.97 |

The rebuilt scene took 7.89 and 8.96 s to attach for the control, 11.40 and 10.52 s for the valley. These timings cover `root.add_child(entry)`. Asset loading before attachment and warmup after attachment are excluded. The larger map costs more to initialize. Two short visits per view cannot establish a guaranteed minimum frame rate.

[Sun history comparison](../../../screenshots/review/20261224-032313-valley-sun-pipelines/) uses the same valley, a stationary player and a camera sweep in four segments. Gate and bank are captured with denoising off and on. The camera and player coordinates agree at all four stills. The companion's independent randomized glance can differ in the second gate shot. The static road, cart and wall retained the same details. At the gate with history on the mean absolute RGB channel difference was 0.017 on a 0–255 scale. The 99.9th percentile was 1. Both videos have 180 matching timestamps and all four seek checks passed.

### Quality presets

A separate in-memory check on the rebuilt engine exercised all three shadow settings at native 4K and 4× MSAA. Each cell lists FPS for history off, on and off again, with 68 warmup and 144 timed frames per setting. The scene continued running between changes. This exercise did not save a profile. The additional filtering is still a significant GPU cost when enabled.

| Shadows | Gate | Bank |
| --- | ---: | ---: |
| Low | 92.8 / 47.5 / 100.7 | 69.0 / 41.5 / 69.7 |
| Balanced (project default) | 97.7 / 43.6 / 96.7 | 66.8 / 37.8 / 67.7 |
| High | 82.8 / 38.2 / 87.8 | 58.4 / 32.4 / 58.9 |

The production overlay tests check the specialization layout, mask readiness, protected material paths, repeated application, clean reversal and the four directional cascade calls. The game graphics test exercises the independent TAA and history switches, shadow suspension and restoration using a temporary profile.

## Night shore and collision planes

The [shore comparison](../../../screenshots/review/20261224-034948-valley-chia-physics/) follows the naturally spawned wet chia seed at (−5.9, 0, 4.35). The player uses a 0.92 volume ratio and 100 water in mist at 22 h. These are reconstructed positions near the reported view. The original screenshot alone cannot reproduce the original 6 FPS. The comparison below isolates the CPU change **after** the sun pipeline fix. Both builds used the same complete valley, native 4K, 4× MSAA and the stored F3 options.

The island's SandPoint shape contains 43,968 triangles. Temporarily disabling only that shape in an isolated test reduced the median query from 8.55 and 9.20 ms to about 0.003 ms at the two slowest water positions. Both had zero ground support. The shipped change retains this mesh. It divides the 925 particles into disjoint native Jolt batches, each using the full shape list, with a single solver for contact response. The `contacts` counter measures soft-body pairs. Ground contact was checked independently with the support flag and contact fraction.

The fixed 60 Hz replay took 100 samples after 74 warmup frames at each position. Whole-update time includes the rest of the Jolt world. The recorded surface buffers had 642 positions per frame. The per-visit buffer checksums were identical on both players.

| X and Z, m | Supported steps | Query median before / after, ms | Jolt update median before / after, ms | Surface checksum |
| --- | ---: | ---: | ---: | ---: |
| −5.31, 2.81 | 0 | 8.579 / 1.250 | 10.873 / 3.772 | 261137290 |
| −5.01, 2.48 | 0 | 9.184 / 1.235 | 11.502 / 3.834 | 228288238 |
| −4.71, 2.09 | 0 | 6.218 / 0.870 | 8.553 / 3.498 | 1462859677 |
| −5.35, 4.14 | 100 | 2.473 / 0.430 | 4.829 / 3.108 | 2912030450 |
| −5.37, 3.32 | 9 | 6.094 / 0.923 | 8.382 / 3.527 | 2929677629 |

Real-time runs used 68 warmup frames followed by 192 elapsed-time samples per visit. The original CPU run visited the control and valley once each. The new [profile tool](../../../tools/profile_valley.gd) with `-- --chia` repeats the tests in reverse order. The fixed timing run uses `SLIME_PROBE_TIMING=1`, `--fixed-fps 60` and `-- --replay` and supplies no frame-rate results.

| View | Before FPS (80DA636E62) | After FPS (3DD9C70F46) | Frame p95 before / after, ms | Physics steps per frame before / after |
| --- | ---: | ---: | ---: | ---: |
| Valley −5.01, 2.48 | 22.8 | 48.6 / 48.8 | 50.79 / 28.09, 27.24 | 2.64 / 1.23, 1.23 |
| Valley −5.31, 2.81 | 26.2 | 47.9 / 48.5 | 49.04 / 28.71, 27.69 | 2.29 / 1.26, 1.23 |
| Valley −4.71, 2.09 | 40.4 | 48.3 / 48.8 | 31.96 / 27.88, 27.11 | 1.48 / 1.24, 1.23 |
| Six-region control −5.01, 2.48 | 27.6 | 56.5 / 56.8 | 48.64 / 23.25, 22.82 | 2.18 / 1.06, 1.06 |

The valley GPU used 18.06–18.34 ms at night versus about 15.4 ms for six regions. Diagnostic runs isolated most of the additional cost to visible mainland vegetation. A trial with terrain occluders added CPU work comparable to the GPU saving. Neither hiding content nor changing occlusion settings was retained. A separate verbose script profiler timed out printing full frame tables. The recorded real-time and fixed-step measurements above ran independently to completion.

The four paired 4K stills had matching player and camera poses. The first matched pixel for pixel. In the other three, 0.021%, 0.048% and 0.063% of colour channel samples differed. Both movies decoded, matched all 180 timestamps and passed four synchronized seeks. The continuous input tour on 3DD9C70F46 covered 1,158.936 m with the same final position and lowest centre height as on 80DA636E62.

[The F7 return comparison](../../../screenshots/review/20261224-040839-valley-F7-return/) selects harbour 11, starts a trial, restarts it and returns to the editor. Both versions spawn at the same harbour road. Previously the editor returned to region 01 and the 554 m overview. The revised editor restores region 11 at (−279.5, 365.25) with a 79 m span. The final camera difference demonstrates the change. The test also covers a return to a zoomed-out atlas after regular gate play.

The [shore visibility comparison](../../../screenshots/review/20261224-041228-valley-shore-visibility/) exercises the grass, beach props, palm and shore-side cameras over four distance sweeps. Eight PNG pairs and the 180-frame movie pair were byte-identical. The visible instance IDs, batch detail levels and shadow entry distances for 88 batches also matched at every sweep. Precomputing the plane terms for the two existing sunlight modes left all 324,000 synthetic clipping results unchanged. On the same microbenchmark the median for 1,800 boxes changed from 1.587 ms to 1.192 ms in the prototype and from 1.256 ms to 1.147 ms in the integrated check. This is a script measurement, separate from total frame time.

The [native replay](../../../engine/plane_query.gd) covers 125, 150, 125 and 64 particles. This includes both a pair with two partial final batches and a mixed pair in which a one-batch member stays with the solver. All four contacted the corrugated triangle surface and both pairs exchanged impulses. Across three repetitions each at 1, 4 and 12 workers all 525,096 bytes agreed. Each frame records the positions of the 366 exterior points, step and soft-contact counts, and support flags over 117 frames. The overlay also passed reapplication, clean reversal and reapplication in a disposable engine tree.

## F7 edits and water

The [lock trial comparison](../../../screenshots/review/20261224-052606-valley-F7-lock-landing/) records the same start at (−174, 1.329, 220) with no movement input. The first six seconds are continuous. Additional stills show the 15 s and 30 s positions and a second view of the shore. All six PNG pairs were inspected. Both videos had 180 matching timestamps and four successful paired seeks.

The ungraded end of the road had a 7.2% slope on the default seed and 13.2% on seed 76. After 30 s the default character had slid 3.11 m toward the lake. It now moves 0.003 m while settling. Its horizontal position remained stable from 3 to 30 s. The generator levels a 1 m square at the endpoint and blends the shoulder back to the same bank within the 2 m survey grid. The checkpoint, body, controls and physics settings are unchanged. Disabling the lock restores the natural bank and bed. Re-enabling it restores the landing.

An independent test cycled through all six trials from the play entry, waiting 180 ticks at each before returning to the editor. Every return preserved the same selection, extent, zoom and complete draft. The editor had 1,139 nodes and zero orphan nodes on each return. The early run exposed the lock drift. Repeating it after grading gave 3.06–3.24 mm displacement across the six sites. The normal editor regression also checked the lock after applying terrain seed 76. It gave 3.07 mm of displacement in both headless and 4K runs.

The [local road comparison](../../../screenshots/review/20261224-050031-valley-F7-roads/) alternates placement between 100%, 0% and 100% on zones 09 and 12. The four cameras look at the mill road, eastern detour, lake bank and both branches. On the old lock toggle, 20 tiles changed road coverage. Previously 15 still used their old meshes because the cached path, wear and paving channels shared the generator's mutable arrays. The new check reports zero stale tiles. A separate scan disabled and restored each of the six zones in turn, again with zero stale road samples.

Crest had accepted its static maps before the first F7 grading pass. Direct reads of the mainland slice failed 12 of 12 comparisons before the fix. The same four views, three slider positions each, now match the field byte for byte across all 11,102,224 bytes per read. Each version has twelve stills, matching video timestamps and four checked seeks. Gameplay keeps the same map resolution. Repainting a route only updates the mainland buffer if the actual bed changed.

A separate hidden GPU run compared each live edit to a fresh scene created from its serialized draft. Disabling 12, 09, 10 and 11 individually gave zero differing keys. Each pair included 167 meshes with positions, normals, colours, UVs and indices, 13,405–13,621 cover transforms, plus bridge, post, road, site, roof and bed data. This test reads buffers synchronously for comparison. It is excluded from the frame-rate measurements.

The draft check filled all 48 slots with both seeds, one ID and one revision set to 2147483647 before editing. Rerolling wrapped the revision, adding a region picked an unused ID and a save followed by a fresh read reproduced every authored field. The negative radius and duplicate ID cases were rejected without changing the file. All writes used a temporary path.

## Water reflections and supplies

The [reflection comparison](../../../screenshots/review/20261224-044053-valley-planar/) covers the upper lake, channel, old lock and submerged view. The two mirror modes share the same camera transforms in both versions. Registering five more finishes restores the missing bank, trees and structures. The disabled-mode PNG is byte-identical. The [single material binding check](../../../screenshots/review/20261224-045551-valley-planar-bind/) has nine identical PNG pairs and a byte-identical 180-frame movie after sharing the existing tint and joinery setup. Both pairs passed synchronized playback and seeking.

The lighting fixture expects 1280 × 720. A forced 4K invocation failed its size check. At its native test size both sides of the plane, Eco reuse, movement, crossing and toggle assertions passed. The 4K play check separately covers all five finishes, camera layers and weather profiles. The engine reports that SSR is unsupported on a transparent secondary viewport when enabling the mirror, in both versions. This does not change the main viewport settings.

On each map all twelve pickups entered the inventory via the ordinary collection input. The submerged stone settles on the lake bed without GPU waves. With Crest, it rides under the lock roof. Holding the dive input for the entire swim passes too deep. A second traversal releases dive after 1.2 m and collects the stone while rising. Both passes keep the existing movement, 1.1 m pickup range, line of sight, mass and capacity rules.

## Engine shutdown

Two of 95 game checks in the intermediate run on 3DD9C70F46 ended abnormally after their assertions. A diagnostic build identified a freed successor in `GDScriptLanguage::finish`. A minimal eight-pair fixture also exposed 15 leaked objects and seven retained resources despite a zero return code. The overlay now advances from the live list after releasing each script. Build 9C3F5323F0 passed 15 consecutive isolated shutdowns and 28 native cases per worker count at one and four workers. The three-worker-count plane replay still matched over nine runs. The 1,158.936 m tour on this build reproduced every recorded waypoint, total length, minimum centre height and final position from 3DD9C70F46.

## Final 4K measurements

The tests below use build 9C3F5323F0 with the graded lock landing and the stored F3 settings. No other Godot tests were running. Control, valley, valley and control were visited in that order. The two values in each cell are separate 192-frame visits after 68 warmup frames. No fixed frame rate was requested for the real-time samples.

### Night shallows

| View | Mean FPS | Frame p95, ms | GPU mean, ms | Physics steps per frame |
| --- | ---: | ---: | ---: | ---: |
| Control −5.01, 2.48 | 56.7 / 56.8 | 23.29 / 22.73 | 15.51 / 15.42 | 1.06 / 1.06 |
| Valley −5.01, 2.48 | 48.4 / 48.5 | 28.32 / 28.12 | 18.16 / 18.05 | 1.24 / 1.23 |
| Control −5.31, 2.81 | 56.3 / 57.2 | 23.45 / 20.90 | 15.56 / 15.35 | 1.07 / 1.05 |
| Valley −5.31, 2.81 | 47.8 / 49.0 | 28.12 / 27.30 | 18.37 / 18.03 | 1.26 / 1.22 |
| Control −4.71, 2.09 | 56.8 / 57.3 | 22.73 / 20.29 | 15.50 / 15.38 | 1.06 / 1.05 |
| Valley −4.71, 2.09 | 48.4 / 49.1 | 27.28 / 26.90 | 18.35 / 18.07 | 1.24 / 1.22 |

Across these six valley visits the GPU took 18.03–18.37 ms on average and real-time throughput ranged from 47.8 to 49.1 FPS. All three control positions rendered faster. The original screenshot still cannot establish an exact before-and-after ratio.

The separate fixed-step run reproduced all five earlier surface checksums and the support counts 0, 0, 0, 100 and 9. Median query times in that same order were 1.250, 1.230, 0.861, 0.414 and 0.908 ms. At (−5.01, 2.48) the query changed from 9.184 to 1.230 ms, an 86.6% reduction. Median full Jolt update time changed from 11.502 to 3.845 ms there.

### Gate, bank and six trial entrances

| View | Mean FPS | Frame p95, ms | GPU mean, ms | Physics steps per frame |
| --- | ---: | ---: | ---: | ---: |
| Control gate | 93.0 / 93.7 | 16.42 / 16.13 | 9.11 / 9.04 | 0.65 / 0.64 |
| Valley gate | 92.9 / 94.2 | 16.56 / 16.39 | 9.06 / 9.04 | 0.64 / 0.64 |
| Control bank | 68.8 / 69.6 | 20.91 / 20.52 | 12.41 / 12.45 | 0.88 / 0.86 |
| Valley bank | 69.3 / 69.4 | 20.57 / 20.78 | 12.43 / 12.44 | 0.87 / 0.86 |
| Mill | 91.5 / 97.6 | 16.59 / 16.26 | 9.13 / 9.04 | 0.65 / 0.61 |
| Timber | 92.8 / 92.3 | 16.75 / 16.85 | 8.76 / 8.77 | 0.65 / 0.65 |
| Pottery | 81.3 / 81.4 | 18.18 / 18.21 | 10.32 / 10.28 | 0.74 / 0.73 |
| Mine | 91.9 / 90.8 | 16.65 / 16.92 | 8.93 / 8.94 | 0.65 / 0.66 |
| Harbour | 100.3 / 99.2 | 15.47 / 15.84 | 8.02 / 8.05 | 0.60 / 0.60 |
| Lock | 87.5 / 87.1 | 17.18 / 17.23 | 9.17 / 9.15 | 0.68 / 0.69 |

The scene attachment times were 7.821 and 8.977 s for the six-region control and 11.019 and 10.833 s for the valley. These cover the call to `root.add_child(entry)` and exclude asset loads before attachment and the following warmup. The frame windows describe specific viewpoints and lighting. They are not a lower bound on performance during play.

### Optional planar reflections

Two fixed close views used a 61° camera and 15.5 h lighting at native 4K. Each view ran with reflections off, Planar, Eco, Eco, Planar and off. Each visit used 68 warmup and 144 timed frames. These are elapsed-time FPS in the close water views, with the normal overlay hidden. The earlier trial views use a different camera. No profile was saved.

| View | Off | Planar | Eco |
| --- | ---: | ---: | ---: |
| Upper lake | 88.3 / 87.7 | 79.7 / 80.3 | 82.9 / 82.6 |
| Old lock | 70.3 / 70.3 | 63.0 / 63.0 | 66.4 / 66.3 |
