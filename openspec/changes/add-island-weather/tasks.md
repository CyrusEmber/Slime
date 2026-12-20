# Island weather delivery and review

Follow the [weather roadmap](../../../docs/design/roadmap.md#岛屿天气) in order. Each stage adds checks to the same recorded route. Keep implementation evidence, integration results and owner acceptance separate.

For each visual iteration, inspect play and established approaches first. Follow the [visual rounds](../../../docs/playbook.md#visual-rounds) with at most two parameter groups. Capture the actual workspace before editing and repeat afterward with the same scene, seed, camera, crop, lighting, resolution, inputs, timing and playback speed. Use the existing generated entries without hand-placing objects.

See the [integration and review record](review.md) for paired media, checks and outstanding measurements. A completed verification task records an executed check, including any misses. The owner decides acceptance separately.

## 0. Controls and reproducible weather

- [x] 0.1 Add the shared island snapshot and preset validation for play and captures. Test defaults, independent channels, mixed inputs, invalid presets and unchanged generation in `weather`.
- [x] 0.2 Extend F3 with single-channel edits, surface inspection, strike controls, instant changes and timed transitions. Check reversal, exact endpoints, reopening and the GM shortcut in `island_playground`.
- [x] 0.3 Separate weather hold, game pause and frozen inspection. Check elapsed time, contact eligibility, queued event timing and resume without catch-up using a scripted event.
- [x] 0.4 Record and replay seeds, initial histories, resolved conditions, timed inputs, camera, event sequence and sample time. Start with controlled receiver data. Compare onset and settled samples with reversed shot order and different warmup lengths.
- [x] 0.5 Document controls and replay inputs. Verify `SLIME_WEATHER`, existing shot presets and the unchanged F5 play and F6 PCG entry points before adding new effects.

## 1. Material response, exposure and fire

- [x] 1.1 Resolve the [seven material responses](design.md#3-share-material-responses-without-sharing-object-state) with existing endpoints. Test invalid profiles, single-instance reuse and the [fixed-light sweep](../procedural-props-materials/specs/environment-materials/spec.md).
- [x] 1.2 Connect rain and drying to session wetness. Extend `material_wetness` for clamping, error counts, first draw at 0.7, explicit zero and clean GM restart.
- [x] 1.3 Separate static exposure and mobile history. Test two same-material receivers crossing shelter, re-entry after culling, LOD changes, removal and slot reuse.
- [x] 1.4 Derive exposure from generated roofs and decks. Check outside, roof top, covered boards, a roof without a collider, the wet shore and reused submerged assets.
- [x] 1.5 Bind wet responses across terrain, foliage, wood, metal, cloth, gel and both stone forms. Review texture, face masks, plant state, fire progress and distinct wet highlights.
- [x] 1.6 Resolve local rain and Water before heat and ignition. In `vegetation_contact`, check a single wet tick, a whole palm, dense patch barriers, later spread and simultaneous Water and fire using controlled fixtures.
- [x] 1.7 Retain the 31-plant check. Exercise 973, 977 and 978 plants with the last burning, 36/45/60 ticks at 60 Hz and one step spanning 0.6 s. Repeat 0.2 s bursts after drying with registration reversed.
- [x] 1.8 Check the visible wet root cue against ignition at 5.9 and 6.1 s, local rewetting at 4 s, the 10 s deadline, sheltered drying, char and 8 s scorch expiry. Run `fire_damage` and `water_combat`.
- [x] 1.9 Document the material profiles, exposure and contact rules in the affected guides. Verify receiver history replay and run `./verify.ps1 -Quick` to check module ownership.

## 2. Rainfall and impacts

- [x] 2.1 Add depth-tested near drops, a distant veil and ground and leaf impacts. Replay the outpost approach and inspect the same roof edge from both sides.
- [x] 2.2 Add bounded visual rings on exposed lake, river and sea surfaces. Verify increasing impact rate, immediate cutoff, decay, sheltered water and a swimmer's continuing wake.
- [x] 2.3 Replay a split-waterline dive. Check above-water streaks, underwater clarity, shallow caustics and unchanged buoyancy. Record the result in the water guide.

## 3. Wind in play and on water

- [x] 3.1 Move gusts across rooted grass and palms. Check bending order, recovery, shadows and edge culling in a camera sweep. Run `beach_props` and `vegetation_contact`.
- [x] 3.2 Bind the visible F5 knight's cape and connect clouds, rain, flames and smoke. Reverse wind at the kiln, rotate the camera and compare against calm air. Verify contacts and heat sources stay fixed.
- [x] 3.3 Send mean wind to the next sea spectrum update. Verify speed, heading, swell, water-only edits, reference presets and release in `water_menu` and the [island water replay](../../../docs/modules/water.md#dx12-island-preview).
- [x] 3.4 Add lake wind detail after incident-wave suppression. Check calm and crosswind with `tools/check_ocean_regions.gd`, the separate `--calm-entry` check and a swimming pass with visible rain rings.
- [x] 3.5 Layer river wind detail over existing flow. Reverse wind with a drifting body and check downstream travel and wakes. Document units, regional response and override precedence.

## 4. Snow and thaw

- [x] 4.1 Add independent drifting snow, mixed precipitation and a cold-to-warm transition. Verify the 0 °C boundary, persistence after snowfall, bounded meltwater and dry recovery.
- [x] 4.2 Apply cover by exposure, slope and material. Compare tops, steep sides, roofs, shoreline, submerged tufts and open water after leaving and returning to the view.
- [x] 4.3 Verify local deposits on armour, cloth, gel and stone. Test two controlled receivers leaving shelter at different times. Check the face in play and verify no inherited ground snow.
- [x] 4.4 Compare dry, wet and spent vegetation under snow at follow-camera distance. Verify ignition predictions, continued scorch expiry, no thaw rescue and no changes to collision. Update the material guide.

## 5. Fog, lightning and combinations

- [x] 5.1 Combine distance fog and drifting low mist. Review the lake-to-gate route, reflected fog and a split-waterline dive with and without precipitation.
- [x] 5.2 Bind seeded and manual flashes to a cloud pulse, bolt, surface light and delayed thunder. Verify near and far delays, pause, storm end, teardown and a strike during a transition.
- [x] 5.3 Replay on-camera and off-camera strikes with reduced flash. Compare peak scene and HUD brightness, the key and grade counts and matching sound time. Document the controls.
- [x] 5.4 Replay a passing shower, a foggy thunderstorm and sleet becoming a blizzard. Check layer independence, the shutdown order and remaining surface histories.

## 6. Integration verification

- [x] 6.1 Run `./verify.ps1 weather material_wetness vegetation_contact fire_damage water_combat island_playground water_surface water_menu` and `./verify.ps1 -Spec add-island-weather`. [Record failures and retest fixes](review.md#regression-commands).
- [x] 6.2 Replay the [shore walk](../../../docs/design/world/weather.md) across all stages. Measure exposed sand, frame times, draws and primitives against the [visual targets](../../../docs/contract.md) at the existing resolution.
- [x] 6.3 For every iteration verify matching PNG names and playable `motion.mp4` in `v1/` and `v2/` of a fresh review folder. Record the **自定义对比** entry, links and synchronized playback and seeking results.

## 7. Owner acceptance

- [ ] 7.1 Hide the controls. Record whether a player can identify wind direction, shelter, residual wetness and ignitable grass under snow and can find the return path in fog.
- [ ] 7.2 Record the owner's decision on the short-shower rule, snow cues and matched reviews, including unresolved misses. Keep these decisions separate from automated results.

Archive only after acceptance, then verify the adopted capabilities and live links.
