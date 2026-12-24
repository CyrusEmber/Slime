# Mainland verification

## Scope

The project default remains the river valley. F7 **生成大陆** preserves the draft and selects `valley.mode = "mainland"` with version 1. **切换到河谷** removes the mode. Both actions keep the terrain seed and region settings. A missing `res://scripts/pcg/ember/ember_landmarks.gd` stops activation and leaves the editor in its previous world.

## Real v1 integration · 2026-12-24

The real provider is available at `scripts/pcg/ember/ember_landmarks.gd`. Only this section reports joint checks. The earlier survey below used `tests/mainland_provider.gd`, which supplies planning dimensions and counts calls without rendering churches or effects.

Run the project console inside the scratch helper with `--headless --path . --fixed-fps 60 --script res://tests/test_NAME.gd` and the arguments below. Reject script errors even if a success line follows.

| Test | Scope and result |
| --- | --- |
| `mainland_editor -- --real` | Real preview, F7 edit, trial, restart, return and mode exit passed. Verified one active batch, three roof sources, three streams, halo location, retired batch disposal, play-only collision and dry interiors. |
| `mainland_play -- --real` | Seed 2485 passed the normal exit, nest return, loop, harvest and Water revisit. |
| `mainland_play -- --real --shoal --backwards` | Seed 76 passed the backwards exit, turn, return, harvest and Water revisit. Minimum camera distance 4.013 m. |
| `mainland_landmarks` and `mainland_landmarks -- --shoal` | Both passed a JSON draft reload, paired flash, ambient recovery, live layer rebuild, cleanup and physical trips through both doors in each direction. |
| `kingdom_ember` and `mainland_view` | Provider checks and separate consumer visibility tests passed. The latter uses a test double. |
| `kingdom_depths` | **Failed** at line 83 on the loaded return from the underground clay pickup. Goal XZ (0, 3.93), reached (0.011497, 0.640178, 2.853809). Matches the original-city baseline in A's [record](../add-kingdom-ember-pcg/verification.md). No movement, geometry or timeout changes. |

F7 originally omitted both churches from rain exposure. The preview now includes the provider's roof boxes when rebuilding the region cover list. Play keeps its existing course registration. The regression failed in both preview interiors before the fix and passed after rebuilding. A concurrent indentation error at the region limit check in `poi_editor.gd` interrupted one run. Corrected the indentation and reran the affected tests.

Hidden GPU runs used the ordinary follow camera at 1280×720, 60 Hz simulation and weather seed 2485. The excerpts show the nest, skip the intermediate walk, then sample the approach and stationary view at different intervals, encoded at 8 fps. They are for framing, not real-time pulse timing. Both clips decoded and sought successfully. The capital and full corona are visible together with the core. Seed 76 faces the entrance until the player turns.

- [2485 forward](../../../screenshots/20261224-170442-mainland-joint/2485/motion.mp4) · [first response](../../../screenshots/20261224-170442-mainland-joint/2485/016.png) at local Z −19.995 m.
- [76 backwards and turn](../../../screenshots/20261224-170442-mainland-joint/76/motion.mp4) · [before turning](../../../screenshots/20261224-170442-mainland-joint/76/021.png) · [after turning](../../../screenshots/20261224-170442-mainland-joint/76/025.png).

The owner has not played this opening yet and explicitly requested no archive. First destination, voluntary return and home preference remain unobserved. The independent fourth-ring prototype and future city expansion are outside this v1 check.

The joint fixture starts a fresh primitive at the lip for the effect check and at each connecting road for door checks. On both seeds the first sampled pulse was 0.3364 and the core simultaneously reached RGBA (1.6055, 1.0714, 0.5853, 1). The check samples the completed effects pass before the next physics update, since colony physics writes the base tint again. After 90 ticks the original tint returned. Rebuilding removed the old batch with no second pulse or duplicate roofs. Chapel local Z went from 9 to 1.62 and back to 8.70. Cathedral Z went from 13 to 1.60 and back to 12.70. These are local physical approaches. The road network between the cave and those approaches is covered by graph tests, not a continuous player walk.

## Earlier fixture runs

### Reproduction

- Run `./verify.ps1 mainland mainland_view mainland_editor mainland_play` with the project engine. The four tests exercise plan replay, visibility, preview and gameplay respectively.
- For the reverse exit, use the project console through the scratch helper with `--headless --path . --fixed-fps 60 --script res://tests/test_mainland_play.gd -- --shoal --backwards`. The player turns in place after stopping outside. No change to movement thresholds.
- For real landmarks use the commands in the joint section above.
- The legacy suite is `./verify.ps1 poi_regions valley_plan valley_geography valley_editor valley_play valley_travel`. The travel test starts at the sign and crosses the real gate approach.
- Run `openspec validate add-mainland-pcg --strict` before handoff.

## Plan samples

Coordinates are world XZ in metres. The slope is the steepest sampled centerline grade between the spawn and lip on the existing 0.5 m field. It does not measure the body's maximum climb angle. The planner checks dry support and connects each road to a transformed threshold. Negative road IDs start at −2 to keep −1 available for a normal start.

| Terrain seed | Lip XZ | Rejected cave candidates | Maximum slope | Distinct connected destinations at fork |
| --- | --- | ---: | ---: | ---: |
| 2485 | −84.16, 111.50 | 306 | 9.73° | 4 |
| 76 | −102.14, 253.28 | 18 | 13.95° | 2 |
| 2026 | −86.66, 144.38 | 3 | 7.67° | 4 |

Seed 2485 initially looked through the pottery settlement at the capital. The GPU view showed that a clear center ray alone could leave much of the silhouette behind buildings. The survey now checks the width of the vista against secular lots. It rejects that first site and uses the next qualifying candidate. Seed 76 kept its original site.

## Checks and limitations

All four focused tests and the six listed legacy regressions passed. The forward run on 2485 measured 4.04 m minimum camera distance to the body center along the exit and return. The reverse run on 76 measured 4.01 m. The latter produced zero calls while facing away and one after turning in place. In each run, the primitive circled the column and stopped at the slit. After harvesting gel and a berry, the channel filled the water reserve to 100. Both runs learned Water and reached local X 8.2 m within 0.32 m, then crawled out. An earlier rock course blocked the Water body at X 7.04 m. The final generator clears the chamber without changing the test target.

Reversing the region array on reload reproduces lots, roads, elevation and bed samples. Excluding a chapel moves the reserved site while the locked mill stays fixed. Impossible inputs preserve the accepted draft. The editor test exercises a rejected rebuild, a successful edit, an explicit trial, restart, F7 return and exit from mainland mode. The visibility fixture checks a turned camera, physical occlusion, core outside the frustum, clipped disk, replacement and stale revisions.

The starting chamber uses a separate closed rock shell over a graded floor with a shallow channel. Gel and berries are anchored at the bank until collected. The test uses normal resource interactions and the existing evolution transaction. It checks the primitive body against the slit before learning Water, then uses crawl in both directions. The alternate home is the existing roofed spring pier, connected to the trade network. No relocation or colony rules have changed.

The fixture runs cover the fork and shelter through the route graph. The project board's `20261224-151723-mainland-pcg` pair is the unchanged default gate. The `20261224-153435-mainland-cave-fixture` pair compares the initial cave and successive rock courses at the original candidate, before the sightline correction.

The route checks rebuild a bidirectional graph from the emitted polylines, sample short segments for dry support and match longer crossings to bridge endpoints. The fork reaches the causeway, the two planned doors and the spring in both directions. The built spring kit supplies roof cover over a submerged site. Only the cave route and the legacy gate run have continuous player traversal evidence.

The two cave review clips contain 201 frames at 10 fps. The initial gate clips contain 30 frames at 20 fps. Both pairs were discovered through the board gallery and decoded at matching seek positions. The final follow-camera excerpts are stored separately under `screenshots/20261224-151723-mainland-fixture/final-2485/` and `final-76/`. They use the real play scene with seed 2485 for weather. Rendering pauses between the nest still and the approach to the exit while the player keeps walking under physics. Each excerpt starts outside the lip and includes no synthetic landmark geometry.

## Separate playtest

The owner confirmed on 2026-12-24 that they have not played yet. Record the first destination chosen without a prompt, whether the player voluntarily returns to the cave and which other place they would settle in and why. Keep acceptance and archival pending that review.
