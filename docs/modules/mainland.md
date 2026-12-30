---
owner_files:
  - scripts/biomes/forest/actor.gd
  - scripts/biomes/wild_food.gd
  - scripts/biomes/forest/nut.gd
  - scripts/biomes/forest/region.gd
  - scripts/biomes/forest/survey.gd
  - scripts/biomes/lake/actor.gd
  - scripts/biomes/lake/region.gd
  - scripts/biomes/lake/review.gd
  - scripts/biomes/lake/school.gd
  - scripts/biomes/lake/survey.gd
  - scripts/biomes/meadow/actor.gd
  - scripts/biomes/meadow/bounce_mushroom.gd
  - scripts/biomes/meadow/encounter.gd
  - scripts/biomes/meadow/runtime.gd
  - scripts/biomes/meadow/survey.gd
  - scripts/biomes/meadow/tree.gd
  - scripts/biomes/snow/actor.gd
  - scripts/biomes/snow/profile_fixture.gd
  - scripts/biomes/snow/region.gd
  - scripts/biomes/snow/review.gd
  - scripts/biomes/snow/survey.gd
  - scripts/biomes/volcano/actor.gd
  - scripts/biomes/volcano/profile_fixture.gd
  - scripts/biomes/volcano/region.gd
  - scripts/biomes/volcano/review.gd
  - scripts/biomes/volcano/survey.gd
  - scripts/biomes/wetland/banks.gd
  - scripts/biomes/wetland/encounter.gd
  - scripts/biomes/wetland/region.gd
  - scripts/biomes/wetland/survey.gd
  - scripts/gen/terrain_field.gd
  - scripts/gen/vegetation.gd
  - scripts/environment/mainland_dragon.gd
  - scripts/environment/dragon_clip.gd
  - scripts/gen/poi_regions.gd
  - scripts/debug/poi_editor.gd
  - scripts/pcg/valley_plan.gd
  - scripts/world/world_catalog.gd
  - scripts/world/world_object.gd
  - scripts/world/capabilities.gd
  - engine/modules/slime_jolt/slime_ecs.h
  - engine/modules/slime_jolt/slime_ecs.cpp
  - tests/test_native_ecs.gd
  - tests/test_highland_entry.gd
  - scripts/world/species_def.gd
  - scripts/world/animal_def.gd
  - scripts/world/deer_def.gd
  - scripts/world/roster_species.gd
  - scripts/world/biome_def.gd
  - scripts/world/world_def.gd
  - scripts/world/species_variant_def.gd
  - data/world/catalog.tres
  - data/species/animals/sika_deer.tres
  - scripts/pcg/mainland/plan.gd
  - scripts/pcg/mainland/hinterland.gd
  - scripts/pcg/mainland/highland.gd
  - scripts/pcg/mainland/nest.gd
  - scripts/pcg/mainland/opening.gd
  - scripts/pcg/valley_field.gd
  - scripts/pcg/valley_routes.gd
  - scripts/pcg/valley_region.gd
  - scripts/pcg/valley_biomes.gd
  - scripts/pcg/valley_work.gd
  - scripts/pcg/valley_ground.gd
  - scripts/pcg/world_occlusion.gd
  - scripts/pcg/valley_cover.gd
  - scripts/pcg/mainland/ecology.gd
  - scripts/pcg/meadow_clearance.gd
  - scripts/pcg/tree_spacing.gd
  - scripts/pcg/wildlife_plan.gd
  - scripts/pcg/valley_wildlife.gd
  - tests/test_world_catalog.gd
  - tests/test_world_object.gd
  - tests/test_wildlife_plan.gd
  - tests/test_wildlife.gd
  - scripts/pcg/valley_flora.gd
  - scripts/pcg/valley_shrub.gd
  - scripts/pcg/wildflower.gd
  - scripts/pcg/shrub_leaf_cluster.gd
  - scripts/pcg/shrub_leaf_detail.gd
  - scripts/pcg/valley_kit.gd
  - scripts/pcg/valley_craft.gd
  - scripts/pcg/valley_key.gd
  - scripts/pcg/valley_mill.gd
  - scripts/pcg/mill_croft.gd
  - scripts/pcg/croft_resident.gd
  - scripts/pcg/mill_baker.gd
  - tests/test_mill_neighbors.gd
  - scripts/pcg/croft_guard.gd
  - scripts/pcg/valley_crossing.gd
  - scripts/pcg/valley_village.gd
  - scripts/pcg/valley_landmark.gd
  - scripts/pcg/valley_waypost.gd
  - scripts/pcg/waypost_mesh.gd
  - scripts/pcg/valley_map.gd
  - assets/shaders/environment/valley_ground.gdshader
  - assets/shaders/environment/valley_cover.gdshader
  - assets/shaders/environment/valley_map.gdshader
  - data/world/mainland.tres
  - tests/poi_regions.json
  - tools/profile_valley.gd
---

# 大陆勘测与河谷

[区域编辑](islet-environment.md#poi-regions-in-f5-and-f6) · [聚落](kingdom.md) · [世界活动](../design/world/world-activity.md) · [勘测回归](#valley-checks)

## River valley

Rebuild with `./engine/build.ps1` before starting the game on this branch. SlimeECS stores component columns without nodes. Use `island.activity.entities` for active player, scheduled actor, pickup, crop, meadow and volcanic harvest queries. Keep handles in their originating storage and never save slot numbers. The view column contains a transient instance ID. Scope snapshots to the relevant query and apply the named fields through the checkpoint adapter. Full native restore replaces all entity handles. A query belongs to that storage. Read projected blocks as snapshots, then apply validated writes by handle. Flush queued structure changes after consumers finish. See [native ECS design](../../openspec/changes/introduce-native-ecs/design.md). Verify with `./verify.ps1 native_ecs world_object biome_meadow survival_transactions survival_journal`.

The meadow owns one batch of regrowth clocks. Only the simulation advances them. Snapshots store remaining time by generated key. The pickup registry tracks identity independently of the spatial index, which only sees residents. Restore loose rows and cargo keys before accepting delayed interactions. Controllers register actors before LOD attachment. Callers must discard unpublished candidates on failed mount.

WorldObject binds an existing node to its local owner and placement key. Keep the binding for delayed requests and check it against the original owner. Freeing the node or releasing its binding invalidates those requests. PropLod.Batch.describe reads an original placement on demand. For deferred pickup, call `Resources.pickup_request(item)` at selection and invoke the returned callable while valid. A body rebuild or control handoff expires the request. Checkpoints preserve pickup `object_key` and wood eligibility. Resources updates the wetland roster on transfer and clears transient reservations on restore. Older checkpoints receive missing keys and keep generated branch assignments.

The species board can step meadow animals, biome encounters and the smith in isolation. Register a copied definition in the world catalog and the same biome list as its base. Give it a unique ID and set body_id to the original ID. Keep the same kind, variant order and habitat envelope. The six surveys choose a compatible definition by stable placement key after ranking. The species field keeps the body and habitat key. The optional definition_id identifies the selected blueprint. No extra placement or RNG draw is needed. Run `./verify.ps1 world_catalog world_object species_board biome_meadow`.

On the mainland, [ecology](../../scripts/pcg/mainland/ecology.gd) samples the open coast, nearby low banks, higher slopes and woodland density. Meadow fills the gaps. The [cover pass](../../scripts/pcg/valley_cover.gd) uses these influences before checking clearance. Keep the original stream draws so road plots stay in place. Up to two existing dry plots can grow oil fruit, one near the coast and one at a slope transition. The opening 12 m stays exempt from redistribution. See the [route trial](../design/world/island-ecology.md).

[Meadow batches](../../scripts/pcg/valley_cover.gd) use the occupied rectangle of the CPU terrain grid. Include complete 0.8 m cells through the outermost nonzero alpha sample. Both colour and shadow batches retain the tile origin, height allowance and wind margin. The shared blade transforms, terrain layer, density and contact period stay unchanged. [Valley play](../../tests/test_valley_play.gd) checks a dense tile, a masked half and a single remaining row.

[ValleyField](../../scripts/pcg/valley_field.gd) measures approximate metres from sub-cell crossings of the generated ocean boundary on its 0.5 m grid. The prevailing wind follows the base heading in `data/environment/render.tres` (0° toward +X for the shipped weather routes). Upwind shelter, facing and mountain relief blend sandy aprons into rock benches and cliffs. Both profiles cross sea level and join the underwater shelf. The southern tidal outlet retains its channel and port profile. The final descent to the map floor stays off the inner shelf.

The relief cache includes the prevailing direction. Bump its revision when changing the profiles. Terrain, contacts and water share the height samples. Runtime weather never rebuilds the field. Run `./verify.ps1 mainland valley_geography` for cross-shore surveys, access and port clearance.

[Village](../../scripts/pcg/valley_village.gd) and [landmark](../../scripts/pcg/valley_landmark.gd) lots use [shared building and room recipes](../../scripts/pcg/settlement_buildings.gd). Preserve the croft's thatch and pantry, crossed logs in the timber settlement, blind party walls and roof studios at the pottery, the mine headframe and the port's stepped gables. Keep the mill's depressed channel open beneath the granary. The kitchen counter supports supplies at 0.79 m and the low side opening admits Water while the front door is locked. Check the normal schedule separately with `mill_croft`.

## Wildlife and visibility

Enable **动物分布 / Wildlife ranges** in the F7 editor. Gold numbers identify home ranges. Hover over a row for its centre in world XZ, or click it to zoom to the pair. The markers stay at home while animals roam in play. The toggle is a session preference.

The [wildlife survey](../../scripts/pcg/wildlife_plan.gd) runs after settlement, road, crop and cover placement. Each [pair](../../data/world/mainland.tres) uses its own terrain-seeded stream. Survey points exclude wet ground, steep grades, roads, reserved lots, all-content exclusion zones, solid vegetation and crops. Named ranges need two viable points and 26 m separation from earlier centres. Each 32 m patch then surveys up to three additional habitat pairs with 13 m separation. A shared seeded noise field varies local pair counts and roadside plant spacing. Missing sites or unsuitable ground can omit a range. On the mainland the arrival pair uses the cave approach. Preview builds static poses and play advances groups within 64 m of the player. Run `./verify.ps1 wildlife_plan wildlife valley_editor valley_play` to check seeds, local encounters, UI and gameplay.

Playable [terrain and building occluders](../../scripts/pcg/world_occlusion.gd) belong to their generated owners. Play enables native occlusion on its viewport by default. Launch with `-- --no-world-occlusion` to disable it. Preview keeps the previous setting and leaving play restores it. Use `./verify.ps1 world_occlusion valley_play` and the hidden GPU runner with `--fixed-fps 60 --script res://tools/profile_ai_lod.gd -- --world-occlusion` for comparisons. Keep the independent collision proxy experiment separate. Relief above 2 m on an 8 m block splits it to 4 m. Relief above 4 m on a 4 m block splits it to 2 m. Each leaf stays below all overlapping ground samples. The playable [architecture upload](../../scripts/gen/kingdom_parts.gd) partitions groups of at least 320 pieces whose horizontal centers span more than 24 m. Members wider than 12 m use a separate batch. Keep the recipe layout unchanged and rebind joints to the packed slots. Leave paving receivers, step and light batches intact. [Forest HLOD](../../scripts/pcg/forest_hlod.gd) splits 64 m cells with at least 48 trees into 32 m quadrants at levels 0–2. Quadrants with at least 20 trees split again at levels 0–1 into 16 m cells. Distant valley proxies share the parent. Playable settlement layers use 16 m groups at all levels through `ForestHLOD.attach_town`. See the [integration and CPU profile](../../openspec/changes/world-occlusion/forest-motion.md). Rebuild bounds from active transforms on membership changes. Keep trunk contacts, original full detail batches, layer bits and wind margins intact.

Natural oak and pine, F7 groves and site trees use the [shared mainland tree recipes](procedural-props.md#mainland-trees). A grove on dry mainland chooses pine in upland habitat and a seeded oak/pine mix elsewhere. Island groves keep palms. Natural cover selects variants by world XZ after route and plot exclusions, independently of the other vegetation streams. The grove kind keeps the draft ID `grove` in both languages.

The [shared biome entry](../../scripts/pcg/valley_biomes.gd) runs once per mainland revision after the wildlife survey. Lake approaches, wetland routes, forest sites and meadow groups share space in that order. Existing ranges, harvest points and the arrival corridor take precedence. Travel keeps the generated owner alive. Preview disables processing and removes contact shapes.

[WildFood.berry](../../scripts/biomes/wild_food.gd) checks shared wild fruit eligibility. Only synchronous, locally checked candidates may skip a second availability check. The bear and meadow rabbit keep separate reach and sight rules and recheck retained items before eating. Check `food_index`, `biome_forest` and `biome_meadow`.

The [highlands](../../scripts/pcg/mainland/highland.gd) refine two 192 m squares of the southern extension at 1 m spacing. The foothills meet the original 8 m grid. Meshes, Jolt contacts and sampling share the same heights. The survey reads the actual ground and material masks, including the downhill runout, cool route and heated crater. A separate collidable rock ledge supports the bat. The course accepts positions beyond the island's 1024 m limit inside the generated extension. The fall threshold still applies.

Set `snow_rise_m` and `volcanic_rise_m` on the [mainland](../../data/world/mainland.tres) in the Inspector. Zero restores the underlying terrain for that region. Keep species on the snow and volcano resources. The entry checks the terrain seed, routes, final ground and prior reservations before claiming a site. Run `./verify.ps1 highland_entry biome_entry biome_snow biome_volcano survival_journal` for configuration, preview, reattachment and saves. Pass `--require-highlands` to the biome_entry script for both real mainland seeds. Run test_mainland_landmarks.gd with `-- --highlands` and again with `-- --highlands --shoal` for physical contacts and continuous walks from each foothill and back.

Volcanic harvests save local site keys. A temporary exit releases the rows and keeps the spent keys until the same world reattaches. A different world starts fresh. Restoring a harvest must never emit a second drop.

Run `./verify.ps1 biome_entry` for both seeds. The check reverses the preview input order against the same final cover, compares accepted and omitted records, checks terrain connectivity and probes the same body and inventory at six checkpoints. The [lake trial](../../scripts/biomes/lake/review.gd) uses the generated turtle landing.

## Mainland survey and entrances

The mainland opening faces the [five-ring capital](../../scripts/pcg/ember/capital_rings.gd). The terrain seed selects its centre on the [southern extension](../../scripts/pcg/mainland/hinterland.gd) before the cave survey. The 8 m grid joins the 0.5 m valley grid at Z = 416 m. The extension carries terrain and the full-size city. The existing region editor, settlement simulation and road network still cover the original valley and island.

The laboratory survey favours the northern coastal ridge, away from the inland capital. It checks the graded fork against the connected road grid before accepting the chamber. Constrained seeds can fall back to a sheltered inland site. The laboratory retains a second walkable surface over the cut floor. The cave axis points at the cathedral crossing, 350 m above the outer gates. The moving sun passes this bearing at 18:00. Respawning at the original vessel restores the exit bearing without rewinding the clock. Run `./verify.ps1 mainland_landmarks capital_island` and the real-provider walk `tests/test_mainland_play.gd -- --real` for the opening and return.

`pcg_test` 中实验室与旧河谷共用大陆。先为王城引道开湾，再解道路。长桥从大陆到南门海滩，短坡保留村庄通行。用 `./verify.ps1 capital_island poi_regions mainland_editor` 检查通路和预览复用。

The authored ellipses 07–12 request a mill village, timber village, pottery village, mine, port and flooded lock. Follow the double-sided signs for distances along the lanes. The Spring route leads to a covered pier on the northern lake. The eastern tributary passes through the lake at the ruins. Dive with Water and Ctrl under the lock, or take the raised ledge. The mine follows a descending cut west of its yard. Industry goods use the existing item catalog.

The port survey checks the full foundation and the water beneath the quay and barge at terrain resolution. On difficult shores it searches the same ellipse more closely, preferring the standard 23.82 m reach. It can add up to four spans to clear a shoal. The deck, piles, moorings, hull, collision and atlas share the resulting length. The full pier footprint respects exclusion masks. Unsuitable sites stay blocked.

## Seeds, terrain and routes

The [plan](../../scripts/pcg/valley_plan.gd) assigns world XZ positions to 64 m cells on the half-open rectangle from (−448, −96) to (64, 416). The island retains its existing mesh and solvers. A tidal mainland south of the island uses one elevation sample every 0.5 m. Each 32 m mesh shares the same border values, normals and triangle diagonal as adjacent meshes and Jolt height maps. The water bed uses those vertices with local current and shelter data. Static vegetation uses spatial batches and independent collision shapes. Roads and sites reserve space before vegetation.

The optional `valley` section persists version 1 and a terrain seed. Old drafts omit it and keep their original island layout. Regional rolls change details independently of geography. Moving a site or changing exclusions can reselect the site, regrade dry lots and reroute trade paths. Terrain and roads stay cached when only the finish changes.

In F7, 换种子 changes the regional seed. To compare terrain, enter an integer from 0 to 2147483647 in 地形种子 and press Enter or 重建地形. The editor rebuilds the field, water and routes with the current unsaved regions. It keeps the selected region, zoom, map centre and locked rolls. A lock preserves the roll. The site still needs suitable ground. To compare harbours, select 11, use 定位选区 and switch between 2485 and 76. Only 保存草稿 writes the draft.

Relief, vegetation density and river beds use 16 strips with private sample buffers. Channel curves and noise seeds are shared read-only inputs. The planner joins the buffers in world row order before surveying sites. Physics and rendering use these same values. Bridge planks on each pitch meet flush, so a single rotated box per section covers their top, sides and 0.18 m thickness.

The route planner finds the largest connected dry network on a 2 m survey grid, adds spans with straight exits and relaxes shared bends together. It grades the mainland bridge ends into the dry bank before placing the decks and road signs. The dry road to a flooded ruin ends in a 1 m square level landing. Its shoulders blend back into the bank before the next survey point, keeping the waterline and submerged passage intact. A separate vegetation pass reserves the resulting paths, both piers, signs and workyards. Rejected sites show a reason in F7.

F7 keeps separate snapshots of elevation, path coverage, wear and paving. Rerouting across a flat tile still refreshes its mesh and affected vegetation. To check this from the editor, switch zone 12 to probability mode and alternate between 100% and 0%. Zoom in on the eastern bank to see the path move. Returning to 100% restores the original routes. A regional detail reroll leaves the ground intact.

## Sites and supplies

区域 07–12 在大陆和河谷共用磨坊、木材、制陶、矿场、港口和水闸生成器。每处有两份散落物资。水闸从干燥路边进入，水形态下潜后在顶棚下松开下潜键取石。生产与产物见[工坊](inventory.md#valley-workshops)。

In play, the mainland ground uses 0.5, 1 and 2 metre grids. Every tile keeps its full border and collision height map. Mainland trees select by projected crown height with nominal cuts at 180, 85, 42 and 18 pixels and a 9% margin. Cells batch matching meshes. At 18–42 px a solid core carries sparse cutout oak sprays or tapered pine fans in the same mesh. Below 18 px only solid clusters remain. Both share foliage pigment, weather and mirror clipping. Trunk contacts stay on the original nodes. Hedges thin by whole clumps. Distant settlement houses drop small fittings while retaining structural pieces and contacts.

In play, look for ripe sunberries and chia beside the first junction outside the mainland cave or near the valley landing. Look for berries on open ground, chia along wet margins and mushrooms with mycelium in woodland. Mushrooms require woodland habitat and a final tree crown footprint. Woodland fungi keep their planted 0.8 m cell clear. Other plots leave the blade grid intact. The 0.20 m meadow texture tapers grass around harvest roots to full height at roughly 0.54 m. Tree, stone and flower masks are independent. Other woodland slots grow berries. The footprint approximates shade independently of time of day. Wild plants root directly in terrain with a small grass clearance. Their visible yields follow local ground heights while their pickup anchors stay fixed. Grain comes from human settlements. Wild plots never grow wheat. E gathers one item. Each wild plant regrows after its last item leaves the plant, independently of the island berry quota. The editor reserves the spots and play adds the harvest.

Mainland grass uses a shared 0.8 m grid. Zero alpha excludes blades, otherwise growth is `2 - alpha`. Shade, bank height, altitude and grade reduce height and density. Between 12 and 22 m the terrain takes over the grass pattern as blades shrink.

Short grass tapers along workyards and road shoulders using the terrain’s interpolated road weight. Church walls and steps keep a 1 m margin. Signposts and piers clear their bases and decks. Trees and shrubs still respect the full reservations.

## Wayfinding and signs

At the first mainland junction, the sign faces the cave. Read up as straight ahead. Each arrow follows the road about 6 m out of the junction. Destinations that share a departure appear together, and a return route does not repeat a name. The planner tries the right verge first, then the left, and skips the sign if neither side has a clear site.

[WaypostMesh](../../scripts/pcg/waypost_mesh.gd) builds the mainland fork sign and the distance signs on mainland roads, in the legacy valley and on the island approach to the capital. At the fork, each departure cuts one bevelled arm and additional names hang below it. The compass inlay compensates for the arm’s tilt. The fork fits its 2.4 m shoulder reservation.

Each distance sign has two double-sided arms. The upper arm follows the road tangent toward the next destination and the lower arm points back toward the start. Both faces show the same distances. The mainland and legacy valley keep their surveyed sites, distances and 2.84 m reservations. On the island, the generator projects the existing post onto the approach road and measures along it to the south bridge and the gate, including the final ramp to the arch.

Switching languages keeps the inscription anchors and board lengths. Each post uses three meshes and only the carved body supplies collision.

The cave approach and the first stretch toward the capital exclude trees and rocks while allowing grass, flowers and crops on dry verges. Roads, building footprints and exclusion zones still apply. Run `./verify.ps1 mainland mainland_play valley_play survival_transactions chia_gel` for seed replay, roadside pickup, regrowth, site stock and the island quota.

## Valley checks

Run `./verify.ps1 valley_settlements` to compare preview and play geometry, roof coverage, passages and supplies on terrain seeds 2485 and 76.

Run `./verify.ps1 valley_plan valley_geography valley_editor valley_play valley_travel poi_regions` for deterministic generation, water connectivity, road clearance, ground contact, bridge traversal and editing. For a long traversal, run the project Godot console with `--headless --path . --fixed-fps 60 --script res://tests/test_valley_travel.gd -- --tour` through the scratch helper. It keeps the same body and camera from the sign to the lake pavilion and follows all eight roads of the default seed. Use `-- --tour --shoal` to repeat the walk with terrain seed 76.

For a longer survey, use `--headless --path . --script res://tests/test_valley_geography.gd -- --sweep` through the same helper. This runs the geography checks for seeds 1 through 512 and reports site, road and bridge counts per seed. Use `-- --spread` for 512 samples across the full seed range. The short run includes both endpoints, four to six bridges, both harbour regressions and edit replay.

The inner mill croft shares its frame with the village generator. In play the household and the [bread seller](../../scripts/pcg/mill_baker.gd) follow the island clock. The live seller replaces the shop figure at its generated counter. The shop lane runs past the well to the porch. Keep the guard grid aligned with this lane. Noise starts an investigation and sustained sight starts eviction. The porch guard uses the outpost tree and weapon contacts after a local call. Carry the marked mycelium to a nest for faster cultivated fungi. Verify with `./verify.ps1 mill_neighbors mill_croft mill_foraging valley_play guard_contact homestead`.

Run `test_valley_play.gd` with the hidden GPU capture workflow to also verify uploaded tree and rock poses, structural triangles, Crest depth and current in both lakes and the main channel, dry land at the mill and snow exposure while submerged. Pass `-- --shoal` to cover the extended quay. The headless run has no live water textures.

For real frame times, run `python -B tools/capture.py --resolution 3840x2160 --script res://tools/profile_valley.gd` through the scratch helper, with a scratch log and no fixed frame rate. The benchmark reads the current F3 quality settings, alternates the six-region control and the valley in both orders, and prints frame times at the gate, misty bank and all six mainland sites. Run with no other GPU tests active. A valid run ends with `PASS_VALLEY_PROFILE=true` and 20 samples.
