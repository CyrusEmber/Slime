---
owner_files:
  - tools/profile_building_instances.gd
  - tools/profile-building-instances.ps1
  - tools/profile-sun-shadows.ps1
  - tools/profile_sun_shadows.gd
  - tools/profile-shadow-casters.ps1
  - tools/profile_shadow_casters.gd
  - tools/profile-town-trees.ps1
  - tools/profile_town_trees.gd
  - tools/profile-forest-cells.ps1
  - tools/profile_forest_selection.gd
  - tests/test_forest_selection.gd
  - tools/profile_forest_cells.gd
  - scripts/pcg/forest_hlod.gd
  - scripts/pcg/crown_volume.gd
  - scripts/environment/woodland_crown.gd
  - tests/test_world_occlusion.gd
  - scripts/gen/island_outpost.gd
  - scripts/gen/outpost_architecture.gd
  - scripts/gen/kingdom.gd
  - scripts/gen/kingdom_cache.gd
  - scripts/gen/kingdom_parts.gd
  - scripts/gen/kingdom_motion.gd
  - scripts/gen/kingdom_surface.gd
  - scripts/pcg/settlement_buildings.gd
  - scripts/pcg/settlement_house.gd
  - scripts/pcg/settlement_room.gd
  - scripts/pcg/ember/house.gd
  - scripts/pcg/ember/house_mesh.gd
  - scripts/pcg/ember/commoners_block.gd
  - scripts/pcg/ember/commoners_plan.gd
  - scripts/pcg/ember/capital_plan.gd
  - scripts/pcg/ember/capital_rings.gd
  - scripts/pcg/ember/grand_cathedral.gd
  - assets/models/make_houses.py
  - assets/models/house_parts.json
  - tests/settlement_fixture.gd
  - tests/settlement_glazing.gd
  - tests/settlement_framing.gd
  - tests/test_house_parts.gd
  - tests/test_house_glass.gd
  - tests/test_settlement_routes.gd
  - tests/test_settlement_world.gd
  - tests/test_kingdom_ember_block.gd
  - scripts/pcg/ember/ember_landmarks.gd
  - scripts/pcg/ember/church.gd
  - scripts/pcg/ember/ember_effects.gd
  - tools/probe_kingdom_lights.gd
  - scripts/gen/kingdom_depths.gd
  - scripts/gen/depths_encounters.gd
  - scripts/gen/depths_figures.gd
  - scripts/entry/kingdom_tour.gd
---

# 王城与聚落

[回到岛屿入口](islet-environment.md) · [建筑制作与验收](../design/world/procedural-models.md) · [室内可见集](../design/world/indoor-visibility.md) · [居民](island-ai.md#settlement-routines-and-housing)

The Phase 3 course builds a 256 m² stilt village beyond the berry terrace. Eight houses and five patrols share the gate origin from `data/gameplay/combat.tres#outpost`. The apron stays 0.8 m deep. The deck footprint excludes scenery before batching and collision generation. Guards share an attack cooldown. The animation speed aligns `windup_s` with bow release (frame 14) or the midpoint of the club swing (frame 13 of the 9–17 window at 24 fps). An arrow or swinging club must contact the player inside the yard to deal damage. Leaving the yard cancels the encounter. Run `./verify.ps1 outpost guard_contact phase_three_loop survival_transactions` to check pursuit, damage, patrol recovery, progression and scenery clearance.

## Village architecture

The village and walled town share the [site generator](../../scripts/gen/outpost_architecture.gd) and [Blender building kit](../design/world/procedural-models.md). The village keeps eight lots, including the rear belfry. The walled template has thirteen, including the keep. Build a room and its furniture from each lot's seed. Use the kit's cut openings, clear glass and stone or timber framing under the local roof. The [creek village](../../ref/environment/creek-sunset/09-gothic-village.png) remains the visual reference.

In `island_outpost.gd`, keep lot footprints solid for navigation. Use the door frames to select patrol stops away from landings. Weight landings only for patrols and returns so the narrow streets in the walled variant stay connected. Gatehouse windows cut through the stone courses, backing and perimeter collision. The player collides with the generated walls, panes and individual furnishings. Guards approach the jamb when pursuing a target inside, leaving the centre of the doorway free. The architectural generator projects the seven-board rain hood at the drip rail underside and supplies the eaves, arch roof and belfry slab for the [shelter map](materials.md#3-invariants). Both entries include the deck and apron, even in previews with no colliders. The plank finish stands 4 mm above the terrace to prevent competing depths. The walking surface stays at the original deck height.

The eight courtyard porches also provide landing rectangles in the site's local frame. During break selection [settlement life](../../scripts/ai/settlement_life.gd) checks the worker capsule against those rectangles. The watch segment stays clear too. The night route past the bread seller is part of the [installed world test](../../tests/test_settlement_world.gd).

Run `--walk --morning` to include the locked kitchen at work time. With `--walk --site=water` the installed actor crawls into the kitchen and through the courtyard drain, turns with or without cargo and recovers outside. In a low passage the follow camera fits the deformed Water body to the opening. On exit its pitch follows the spreading surface. The [framing check](../../tests/settlement_framing.gd) projects the live surface on every installed route and tests the four Water silhouette extremes for occlusion. Use `--angles` with the Water route to repeat both passages at ten additional starting yaws. The kitchen garden respects the pantry aperture even for leaves without colliders. Both ends of the courtyard drain reserve a recovery area before the stall chooses its barrel position.

In F6 press F7, select the village and use 近看. Check the open gateway from the south and the doorways facing the courtyard. Run `./verify.ps1 poi_regions outpost guard_contact weather_surfaces` for both templates, patrols, weapon contacts and shelter.

## Chapel trial

In play, open **F3 → Chapel trial**. The [GM button](../../scripts/debug/slime_gm.gd) uses the usual save check and starts a separate mainland trial without a survival journal. The current layout is used if it supports the mainland, otherwise the trial uses the shipped kingdom. Walk to the front of the altar and press E to take the mill amber from the gold plate. Press F to switch to Water, line up on the blue gutter and hold Ctrl while moving through the right wall. Follow the gutter back to the door. F switches back in open space. **F3 → Leave chapel** reloads the original world plan. Choose the saved game as usual. Trial loot and Water do not transfer.

The [chapel recipe](../../scripts/pcg/ember/church.gd) places the 8 × 12 m nave on a 13 × 16 m reserved lot. The lot seed controls eaves, roof rise, window width and bay spacing. The 40 cm slot has a 1.4 m throat for the Water controller's side probes. The shallow gutter is a visual route marker. The [Blender bake](../../tools/bake_chapel_stone.py) produces a seamless pigment and roughness tile. The [packer](../../tools/pack_chapel_stone.gd) saves it with mipmaps for the chapel masonry shader. Run `./verify.ps1 chapel kingdom_ember mainland mainland_play language -Spec play-ember-chapel` to check the circuit and integration.

## Kingdom city inspection

在 `pcg_test` 编辑器选 06 王国城市，进入分区近看。左右切换机位，退出时恢复岛屿视角。酒馆内通过视野适应缩放，保持机位半径以免穿墙。透过城门时保留地平线，用门框平面裁剪岛屿批次。

The [kingdom](../../scripts/gen/kingdom.gd) in region 06 uses full scale and a 70 × 64 m ellipse on the expanded western shore. The [compact test fixture](../../tests/poi_regions.json) keeps the 0.35 scale for legacy village-sized regions. A fixed, chance or weighted region can select it. Its regional seed controls finish and small variations. Locking retains these across world seed changes. Existing drafts keep their village or walled town choice.

[Surface](../../scripts/gen/kingdom_surface.gd) builds 5 rural sites, 7 sites in the lower town and 5 on the royal terrace. The mill and camp paths meet the track to the gate. Inside the walls, the main street bends around the fountain and branches into the inn and cart lanes. The [generator](../../scripts/gen/kingdom_parts.gd) lays stones along the curves and keeps grass clear of junctions. Street ramps reserve their grades before paving. The [road cutter](../../scripts/gen/road_cut.gd) trims individual faces at forks and ramp edges while retaining the original local coordinates, tint and pose. The exposed part of each wheel strip has a matching slot in the ramp. Cut paving shares the wet reflection mask and ripple events with intact stones. The [road regression](../../tests/test_pcg_gate_surface.gd) checks course counts, exposed surface heights, crossings and gaps across three seeds. The stalls flank an open forecourt. The inn patrons share a table and the pen holds three ewes and two lambs.

The five Inn Lane homes and eight western courtyard homes share joinery and furniture with the shops, manor, bell tower, mill, great hall and two wings. Preserve the cross aisle between wings and the stair landings. Chapel and abbey windows use real openings, including the rose above the parapet. The [manufacturing guide](../design/world/procedural-models.md) covers source export, transparent panes, UV and collision tests. [Lot tests](../../tests/test_settlement_routes.gd) include both deck layouts. The [installed route test](../../tests/test_settlement_world.gd) compares both scene entries and walks the new lots in play. [Courtyard tests](../../tests/test_kingdom_ember_block.gd) cover the original thirteen, the two northern approaches and the Water drain.

[Surface motion](../../scripts/gen/kingdom_motion.gd) updates selected instances in the existing mesh batches. Wind speed drives the mill. The porter walks between the hay cart and the gate. Other residents gesture, raise mugs or strike the anvil. The sheep graze and the cat watches the lane. Each city runs its own animation clock, paused in cutaway view. Preview motion does not advance the island weather or alter regional draws.

The kingdom surface emits short-range light at generated lanterns and hearths. Lantern intensity follows `island_dusk` on the current Sky. The fires keep their local light during the day. These lights inherit surface visibility and fade over 14–22 m at full scale. The [render rig](render-rig.md) selects nearby fixtures for shadowing over a shorter 4–12 m fade. The independent [visibility experiment](../../openspec/changes/probe-kingdom-lighting/measurements.md) compares clustered lights and static ray sampling.

In full-size play, the city and [depths](../../scripts/gen/kingdom_depths.gd) share one physics world. The city deck stands 4.25 m above its site so the vault floor clears the island and sea. The south bridge follows the terrain at its far end. The torchlit passage between the west ramp and east stairs descends to a landing above the canal. Turn left or right at the bottom, then follow the canal back toward the market. Both canal bridges lead to the stock rooms, prison and sanctuary. The PCG editor keeps its separate cutaway view.

From the south gate, turn left before the fountain and climb the west ramp. The generator reserves the ramp width when fitting the rotated bread stall and stops palace paving at the terrace edge. Follow the terrace west to the abbey. Walk up the central aisle, turn right beside the altar and double back down the side passage to the sanctuary crystal. The opening starts inside the nave. The terrace, deck and paving share its footprint. Run `./verify.ps1 abbey` to check ramp clearance and walk from spawn to the crystal and back outside the abbey with one player body.

Press E to collect clay by a bridge. Bring it up the ramp and follow Cart Lane east of the fountain to the smithy. G fires the clay and E takes the shell. The smithy uses the kiln recipe and the generated forge position. The cellar supplies grain, the prison has mushrooms and the sanctuary has oil fruit. Run `./verify.ps1 kingdom_depths` for the uninterrupted walk, collection, return and firing sequence. Physics uses the generator's original transforms because headless MultiMesh reads cannot reconstruct the buildings.

The generated canal, cask aisle and prison cell supply the three encounter positions. After learning Water, hold Ctrl and crawl across the sluice. Touch the cellar web with Fire for half a second. While touching Fire, the strands damp motion perpendicular to the web. Burn progress decays when contact breaks. Take an 8 m run-up in Armor to ram the cell door at the normal wall-breaking speed. Each cleared obstacle stays open for the life of the scene. See [enemy reactions](island-ai.md) and run `./verify.ps1 depths_encounters`.

Run `./verify.ps1 kingdom poi_regions weather_surfaces` to check route clearance, footprint, repeatability, selection, moving parts, foot placement, layer reuse, weather and camera restoration. The headless renderer does not retain instance transforms. Run `python tools/capture.py --fixed-fps 60 --quit-after 360 --script res://tests/test_kingdom.gd` on the GPU and check for `PASS_KINGDOM_INSTANCES=true` to verify the animated MultiMesh instances.

## 植树、遮挡与实例性能

[Town tree placement](../../scripts/pcg/tree_spacing.gd) projects nearby structures onto the ground and tests one trunk footprint and one offset crown circle per tree. Keep the original variant and orientation. Trees move with their planters on the same deck. When no site fits, skip the tree and keep the planted grass. The cache stores a null entry for that site. The [valley cover pass](../../scripts/pcg/valley_cover.gd) relocates conflicting vegetation within its original cell and resamples height and slope. If the wild cover search is exhausted, that pass keeps the original tree and warns. Run `./verify.ps1 pcg_vegetation` for the default mainland's tree counts by district, cover counts, building intersections and root support.

ForestHLOD shares derived camera values only while frame, active camera, camera pose, projection and viewport height match. It caches the exact hysteresis limits. Run `./verify.ps1 forest_selection valley_play` and the [moving selection benchmark](../../openspec/changes/world-occlusion/forest-selection.md) to check per-tree levels from the first unselected frame through motion. A cell reuses its levels only within the last complete scan’s motion bound. Recompute margins for the selected levels during that same scan.

Each forest retires empty batches after all slot changes in a scan. Keep at most one spare trunk and one spare crown per controller. The original full-detail batches bind their materials on first display. Run `./tools/check-forest-travel.ps1` on Forward+ to visit the city, courtyard, mill and timber district twice. It checks instance parameter usage, ownership, transforms, material selection and visible tree counts. The reported microseconds cover the forest CPU update only.

For the valley, `./tools/profile-forest-cells.ps1` measures [four ForestHLOD partition policies](../../openspec/changes/world-occlusion/forest-cells.md) on stationary and moving cameras. Pass `-Gallery screenshots/temporary/性能调试/<timestamp>-<label>` for matched clips and frames.

Run `./tools/profile-town-trees.ps1` for the [town tree partition, ForestHLOD and shadow comparison](../../openspec/changes/world-occlusion/town-trees.md). Use `-Gallery screenshots/temporary/性能调试/<timestamp>-<label>` for matched views and clips.

Run `./tools/profile-shadow-casters.ps1` for [shadow caster attribution](../../openspec/changes/world-occlusion/shadow-casters.md). It disables casting per group in a disposable play session and checks the sum against the viewport shadow counters.

Run `./tools/profile-sun-shadows.ps1` for the hidden [sun shadow comparison](../../openspec/changes/world-occlusion/sun-shadows.md). Pass `-Gallery screenshots/temporary/性能调试/<timestamp>-<label>` to record the matched views and camera sweeps after timing each viewpoint.

Run `./tools/profile-building-instances.ps1 -Repeat` for the hidden Forward+ [building instancing comparison](../../openspec/changes/world-occlusion/auto-instancing.md). Both modes use an isolated shader uniform budget. Only the benchmark replaces static timber and masonry batches with shared mesh instances.
