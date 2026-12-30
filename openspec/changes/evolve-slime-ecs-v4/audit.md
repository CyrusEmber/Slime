# World audit baseline

This is a static inventory of the working tree at `ed11cf2` including local edits. Links point to inspection starting points. The inventory records existing calls and gaps, including disabled paths. It cannot establish runtime coverage or performance. Reconcile it against the measured revision before scoring.

## 1. Public systems

| ID | Capability | Reference implementation or consumer |
| --- | --- | --- |
| A1 | Entity identity | [runtime](../../../scripts/activity/runtime.gd#L58) |
| A2 | Lifecycle | [world_object](../../../scripts/world/world_object.gd#L24) |
| A3 | Regions | [valley_region](../../../scripts/pcg/valley_region.gd#L68) |
| A4 | Time | [island_weather](../../../scripts/environment/island_weather.gd#L39) |
| A5 | Activity scheduling | [schedule](../../../scripts/activity/schedule.gd#L62) |
| A6 | Deadlines | [deadlines](../../../scripts/activity/deadlines.gd#L12) |
| A7 | Persistence | [survival_journal](../../../scripts/slime_forms/survival_journal.gd#L77) |
| A8 | Diagnostics | [runtime](../../../scripts/activity/runtime.gd#L230) |
| B1 | Spatial candidates | [spatial_index](../../../scripts/activity/spatial_index.gd#L37) |
| B2 | Occupancy | [meadow_animal](../../../scripts/ai/meadow_animal.gd#L111) |
| B3 | Targeting | [companion_outing](../../../scripts/slime_forms/companion_outing.gd#L105) |
| B4 | Perception and sight | [encounter](../../../scripts/ai/encounter.gd#L34) |
| B5 | Surface queries | [world_surface](../../../scripts/environment/world_surface.gd#L5) |
| B6 | Collision and rays | [physics_batch](../../../scripts/activity/physics_batch.gd#L73) |
| C1 | Decisions | [utility_selector](../../../scripts/ai/utility_selector.gd#L34) |
| C2 | Actions | [action_motion](../../../scripts/ai/action_motion.gd#L17) |
| C3 | Movement and steering | [action_motion](../../../scripts/ai/action_motion.gd#L58) |
| C4 | Groups and avoidance | [meadow_animal](../../../scripts/ai/meadow_animal.gd#L198) |
| C5 | Bodies | [player](../../../scripts/slime_forms/player.gd#L243) |
| C6 | Physics LOD | [physics_lod](../../../scripts/slime_forms/physics_lod.gd#L119) |
| C7 | Life and metabolism | [colony](../../../scripts/slime_forms/colony.gd#L172) |
| D1 | Items | [resources](../../../scripts/slime_forms/resources.gd#L71) |
| D2 | Ownership and transfer | [resources](../../../scripts/slime_forms/resources.gd#L625) |
| D3 | Containers and capacity | [resources](../../../scripts/slime_forms/resources.gd#L509) |
| D4 | Interaction permissions | [capabilities](../../../scripts/world/capabilities.gd#L8) |
| D5 | Production and handover | [production](../../../scripts/activity/production.gd#L129) |
| D6 | Harvest and regrowth | [survival_crops](../../../scripts/slime_forms/survival_crops.gd#L194) |
| E1 | Heat and contact | [family_heat](../../../scripts/slime_forms/family_heat.gd#L20) |
| E2 | Environmental exposure | [weather_exposure](../../../scripts/environment/weather_exposure.gd#L23) |
| E3 | Water and immersion | [rigid_water_body](../../../scripts/environment/rigid_water_body.gd#L273) |
| E4 | Environmental reactions | [oil_reaction](../../../scripts/slime_forms/oil_reaction.gd#L34) |
| E5 | Weather and day | [island_weather](../../../scripts/environment/island_weather.gd#L131) |
| F1 | Presentation binding | [world_object](../../../scripts/world/world_object.gd#L35) |
| F2 | Visibility | [schedule](../../../scripts/activity/schedule.gd#L62) |
| F3 | Pose scheduling | [pose_pool](../../../scripts/activity/pose_pool.gd#L57) |
| F4 | Residency | [residency](../../../scripts/activity/residency.gd#L31) |
| F5 | Particles and effects | [particles](../../../scripts/activity/particles.gd#L35) |
| F6 | Audio sources | [runtime](../../../scripts/activity/runtime.gd#L305) |

## 2. Module integration

Each code is one observed relationship. A bare code indicates shared use somewhere in that module. `~` indicates partial use, `!` duplicated work or fragmented writes, `=` dedicated behavior, and `*` a conditional path or fixture. M16 is a prototype. An absent code is unassessed unless the owner documents why it does not apply.

| ID | Module | Capabilities | Entry points |
| --- | --- | --- | --- |
| M01 | World bootstrap and store | `A1 A2 A3 A5 A8 F3 F4 F5 F6` | [islet](../../../scripts/gen/islet.gd#L34) · [runtime](../../../scripts/activity/runtime.gd#L23) |
| M02 | View binding and exit | `A1 A2 D4 F1` | [world_object](../../../scripts/world/world_object.gd#L24) · [capabilities](../../../scripts/world/capabilities.gd#L8) · [runtime](../../../scripts/activity/runtime.gd#L258) |
| M03 | Actor clocks and scheduling | `A1 A2 ~A4 A5 A8 C1 F1 F2 ~F3` | [actor_lod](../../../scripts/ai/actor_lod.gd#L57) · [runtime](../../../scripts/activity/runtime.gd#L9) · [meadow_animal](../../../scripts/ai/meadow_animal.gd#L97) |
| M04 | Region assembly and simulation | `A2 A3 ~A5 D1 D5 F4` | [islet](../../../scripts/gen/islet.gd#L357) · [valley_region](../../../scripts/pcg/valley_region.gd#L68) · [valley_biomes](../../../scripts/pcg/valley_biomes.gd#L219) |
| M05 | World save and item restore | `A7 ~A1 D1 ~D2 D3 D5 D6 E5` | [survival_journal](../../../scripts/slime_forms/survival_journal.gd#L77) · [survival_snapshot](../../../scripts/slime_forms/survival_snapshot.gd#L53) · [survival_world](../../../scripts/slime_forms/survival_world.gd#L72) |
| M06 | Player and forms | `A1 A2 A7 C5 =C7 D4 F1` | [phase_one](../../../scripts/gen/phase_one.gd#L58) · [player](../../../scripts/slime_forms/player.gd#L237) · [survival_snapshot](../../../scripts/slime_forms/survival_snapshot.gd#L279) |
| M07 | Soft body and stone form | `~C2 ~C3 C5 E3` | [xpbd_controller](../../../scripts/slime/xpbd_controller.gd#L48) · [water](../../../scripts/slime_forms/water.gd#L158) · [stone](../../../scripts/slime_forms/stone.gd#L14) |
| M08 | Guard and water attacks | `B5 =C2 C5 ~C7 ~D4 ~E4` | [primitive_guard](../../../scripts/slime_forms/primitive_guard.gd#L86) · [water_combat](../../../scripts/slime_forms/water_combat.gd#L134) · [resources](../../../scripts/slime_forms/resources.gd#L308) · [world_surface](../../../scripts/environment/world_surface.gd#L12) |
| M09 | Colony and companion decisions | `A1 A2 A5 A8 B4 C1 C2 ~C3 ~C7 E4 E5 F1 ~F3` | [colony](../../../scripts/slime_forms/colony.gd#L164) · [companion](../../../scripts/slime_forms/companion.gd#L55) |
| M10 | Companion outing | `!B1 !B3 =B6 ~C1 ~C3 D1 !D2 ~D3 ~D4` | [companion_action](../../../scripts/ai/companion_action.gd#L14) · [companion_outing](../../../scripts/slime_forms/companion_outing.gd#L73) |
| M11 | Home care and camp meals | `~C1 ~C3 ~C7 D1 !D2 ~D3 =D4` | [companion_action](../../../scripts/ai/companion_action.gd#L17) · [home_care](../../../scripts/slime_forms/home_care.gd#L88) · [colony](../../../scripts/slime_forms/colony.gd#L185) |
| M12 | Nursery, play and riding | `~A5 ~C1 =C2 ~C5 =D4 =F3` | [colony](../../../scripts/slime_forms/colony.gd#L186) · [companion_action](../../../scripts/ai/companion_action.gd#L29) · [nursery](../../../scripts/slime_forms/nursery.gd#L60) · [home_social](../../../scripts/slime_forms/home_social.gd#L88) · [head_play](../../../scripts/slime_forms/head_play.gd#L33) |
| M13 | Home burrow and foraging | `A1 A2 A5 A7 !B1 !B3 B4 =B6 C1 C2 ~C3 D1 !D2 =D6 F1` | [foraging](../../../scripts/slime_forms/foraging.gd#L89) · [colony](../../../scripts/slime_forms/colony.gd#L167) · [survival_snapshot](../../../scripts/slime_forms/survival_snapshot.gd#L334) |
| M14 | Space follow and backpack | `A7 =C3 C5 D2 D3 =F2 =F3` | [space_slime](../../../scripts/slime_forms/space_slime.gd#L43) · [resources](../../../scripts/slime_forms/resources.gd#L764) · [survival_snapshot](../../../scripts/slime_forms/survival_snapshot.gd#L190) |
| M15 | Form station and resonance | `=B3 D1 ~D2 D3 =D4 =D6` | [form_station](../../../scripts/slime_forms/form_station.gd#L16) · [resonance](../../../scripts/slime_forms/resonance.gd#L125) |
| M16 | Control transfer and physics LOD (fixture) | `*A1 *A2 *B1 *B2 *C3 *C4 *C5 *C6 *F1` | [control_transfer](../../../scripts/slime_forms/control_transfer.gd#L12) · [physics_lod](../../../scripts/slime_forms/physics_lod.gd#L119) · [ground_motion](../../../scripts/slime/ground_motion.gd#L77) · [test_slime_drivers](../../../tests/test_slime_drivers.gd#L5) · [test_slime_physics_lod](../../../tests/test_slime_physics_lod.gd#L3) |
| M17 | Valley wildlife and meadow groups | `A1 A2 A3 A5 A8 B1 B2 B4 C1 C2 ~C3 C4 F1 F2 ~F3` | [valley_wildlife](../../../scripts/pcg/valley_wildlife.gd#L68) · [meadow_animal](../../../scripts/ai/meadow_animal.gd#L97) |
| M18 | Meadow food and hunting | `~A1 A2 A3 !B1 !B3 =B4 ~B5 =B6 C2 ~C3 D1 !D2 F1` | [runtime](../../../scripts/biomes/meadow/runtime.gd#L233) · [encounter](../../../scripts/biomes/meadow/encounter.gd#L52) |
| M19 | Meadow trees and impacts | `A1 A2 A3 ~A5 A7 D1 D4 =D6 F1` | [runtime](../../../scripts/biomes/meadow/runtime.gd#L70) · [meadow_processor](../../../engine/modules/slime_jolt/meadow_processor.cpp#L27) · [survival_world](../../../scripts/slime_forms/survival_world.gd#L277) |
| M20 | Forest animals | `A1 A2 A3 *A5 !B1 !B3 =B4 =C2 =C3 D1 !D2 F1` | [region](../../../scripts/biomes/forest/region.gd#L68) · [actor](../../../scripts/biomes/forest/actor.gd#L102) · [valley_biomes](../../../scripts/pcg/valley_biomes.gd#L232) · [runtime](../../../scripts/activity/runtime.gd#L204) |
| M21 | Wetland animals and mud | `A1 A2 A3 *A5 =B3 =B4 ~B5 =C3 =C4 C5 !D2 ~D4 ~E3 =E4 F1` | [region](../../../scripts/biomes/wetland/region.gd#L95) · [encounter](../../../scripts/biomes/wetland/encounter.gd#L108) · [valley_biomes](../../../scripts/pcg/valley_biomes.gd#L215) · [resources](../../../scripts/slime_forms/resources.gd#L625) |
| M22 | Koi | `A1 A2 A3 !B1 !B3 =C2 ~C3 =C4 D1 F1 ~F3` | [region](../../../scripts/biomes/lake/region.gd#L108) · [actor](../../../scripts/biomes/lake/actor.gd#L102) · [lake_processor](../../../engine/modules/slime_jolt/lake_processor.cpp#L73) |
| M23 | Swans, turtles and jellyfish | `A1 A2 A3 *B3 =B4 =C2 ~C3 ~C5 =D4 F1 ~F3` | [region](../../../scripts/biomes/lake/region.gd#L39) · [actor](../../../scripts/biomes/lake/actor.gd#L127) |
| M24 | Snow and highland animals | `~A1 A2 A3 =B4 ~B5 =C2 =C3 =E4 F1` | [valley_biomes](../../../scripts/pcg/valley_biomes.gd#L108) · [highland](../../../scripts/pcg/mainland/highland.gd#L143) · [region](../../../scripts/biomes/snow/region.gd#L35) · [actor](../../../scripts/biomes/snow/actor.gd#L63) |
| M25 | Volcanic animals and gathering | `~A1 A2 A3 A7 =B2 ~B5 =C2 =C3 ~D1 ~D4 =E1 =E4 F1` | [valley_biomes](../../../scripts/pcg/valley_biomes.gd#L228) · [region](../../../scripts/biomes/volcano/region.gd#L57) · [actor](../../../scripts/biomes/volcano/actor.gd#L60) |
| M26 | Settlement residents and homes | `A1 A2 ~A4 A5 A8 =B2 ~B4 B5 B6 C1 ~C2 ~C3 F1 F3` | [settlement_life](../../../scripts/ai/settlement_life.gd#L99) · [human_routine](../../../scripts/ai/human_routine.gd#L44) |
| M27 | Mill resident and baker | `A1 A2 ~A4 A5 B4 C1 C2 ~C3 D1 F1 ~F3` | [croft_resident](../../../scripts/pcg/croft_resident.gd#L51) · [mill_baker](../../../scripts/pcg/mill_baker.gd#L1) · [mill_croft](../../../scripts/pcg/mill_croft.gd#L80) |
| M28 | Settlement and croft alerts | `=B2 ~B4 B5 B6 =C1 ~C3` | [settlement_life](../../../scripts/ai/settlement_life.gd#L201) · [settlement_watch](../../../scripts/ai/settlement_watch.gd#L1) · [croft_guard](../../../scripts/pcg/croft_guard.gd#L17) · [human_routine](../../../scripts/ai/human_routine.gd#L44) |
| M29 | Outpost guards | `A1 A2 ~A4 A5 A8 =B2 B4 C1 =C2 ~C3 F1 ~F3` | [island_outpost](../../../scripts/gen/island_outpost.gd#L330) · [runtime](../../../scripts/activity/runtime.gd#L9) |
| M30 | Underground encounters | `A1 A2 ~A4 A5 A8 =B4 C1 =C2 ~C3 ~C7 ~D4 F1 =F3` | [depths_encounters](../../../scripts/gen/depths_encounters.gd#L168) · [resources](../../../scripts/slime_forms/resources.gd#L308) |
| M31 | Mainland dragon | `*A1 *A2 ~A5 =C2 =C3 *F1 F2 =F3` | [islet](../../../scripts/gen/islet.gd#L236) · [mainland_dragon](../../../scripts/environment/mainland_dragon.gd#L62) · [slime_activity_steps](../../../engine/modules/slime_jolt/slime_activity_steps.cpp#L211) |
| M32 | Loose items and pickup sampling | `A1 A2 A5 A8 B1 B3 ~C5 D1 D2 D4 E3 F1 ~F2 F6` | [resources](../../../scripts/slime_forms/resources.gd#L71) · [spatial_index](../../../scripts/activity/spatial_index.gd#L120) · [slime_activity_steps](../../../engine/modules/slime_jolt/slime_activity_steps.cpp#L258) |
| M33 | Inventory and internal processing | `A7 C5 D1 D2 D3 =D5` | [resources](../../../scripts/slime_forms/resources.gd#L366) · [body_processing](../../../scripts/slime_forms/body_processing.gd#L41) · [cargo_physics](../../../scripts/slime_forms/cargo_physics.gd#L23) |
| M34 | Crops and replenishment | `A1 ~A2 A5 A6 A7 A8 D1 ~D2 D6 ~F2` | [survival_crops](../../../scripts/slime_forms/survival_crops.gd#L57) · [changes](../../../scripts/activity/changes.gd#L22) |
| M35 | Home, construction and storage | `A7 =B2 ~B5 D1 D2 D3 ~D4 D6` | [build_sites](../../../scripts/slime_forms/build_sites.gd#L249) · [homestead](../../../scripts/slime_forms/homestead.gd#L60) · [survival_snapshot](../../../scripts/slime_forms/survival_snapshot.gd#L48) |
| M36 | Regional production orders | `*A1 A2 A3 ~A5 A7 D5` | [valley_region](../../../scripts/pcg/valley_region.gd#L49) · [production](../../../scripts/activity/production.gd#L53) |
| M37 | Mill | `A3 ~A5 D1 !D2 =D4 D5 =F3` | [valley_region](../../../scripts/pcg/valley_region.gd#L247) · [valley_mill](../../../scripts/pcg/valley_mill.gd#L39) |
| M38 | Pottery and carpentry | `A3 ~A5 D1 !D2 =D4 D5` | [valley_region](../../../scripts/pcg/valley_region.gd#L260) · [valley_craft](../../../scripts/pcg/valley_craft.gd#L23) |
| M39 | Slime kiln | `A7 D1 D2 =D4 =D5 E1 ~E5` | [phase_one](../../../scripts/gen/phase_one.gd#L164) · [slime_kiln](../../../scripts/gen/slime_kiln.gd#L34) · [survival_world](../../../scripts/slime_forms/survival_world.gd#L304) |
| M40 | Tree impacts and first fire | `A7 D1 D2 =D4 =D6 ~F6` | [tree_impacts](../../../scripts/slime_forms/tree_impacts.gd#L31) · [first_fire](../../../scripts/slime_forms/first_fire.gd#L25) · [survival_world](../../../scripts/slime_forms/survival_world.gd#L274) · [course_audio](../../../scripts/audio/course_audio.gd#L221) |
| M41 | Heat sources, campfires and oil | `~B1 ~C7 E1 E4 ~F5` | [family_heat](../../../scripts/slime_forms/family_heat.gd#L20) · [heat_field](../../../scripts/slime_forms/heat_field.gd#L51) · [campfire](../../../scripts/slime_forms/campfire.gd#L98) · [oil_reaction](../../../scripts/slime_forms/oil_reaction.gd#L34) |
| M42 | Vegetation contact and burning | `~B1 E1 E2 ~E4 ~F2 F6` | [vegetation_contact](../../../scripts/environment/vegetation_contact.gd#L92) · [family_heat](../../../scripts/slime_forms/family_heat.gd#L24) · [vegetation_fire](../../../scripts/environment/vegetation_fire.gd#L84) |
| M43 | Day, weather and wind | `~A4 A7 E2 E5 ~F5` | [islet](../../../scripts/gen/islet.gd#L229) · [island_weather](../../../scripts/environment/island_weather.gd#L39) · [weather_schedule](../../../scripts/environment/weather_schedule.gd#L80) · [weather_wind](../../../scripts/environment/weather_wind.gd#L42) |
| M44 | Weather surfaces and precipitation | `~A2 E2 E5 ~F2 F5` | [island_weather](../../../scripts/environment/island_weather.gd#L87) · [weather_exposure](../../../scripts/environment/weather_exposure.gd#L54) · [weather_surfaces](../../../scripts/environment/weather_surfaces.gd#L168) · [precipitation](../../../scripts/render/precipitation.gd#L47) |
| M45 | Sea, buoyancy and waves | `~C5 E3 ~F2` | [crest_host](../../../scripts/environment/crest_host.gd#L258) · [crest_contacts](../../../scripts/environment/crest_contacts.gd#L31) · [crest_floating](../../../scripts/environment/crest_floating.gd#L94) · [rigid_water_body](../../../scripts/environment/rigid_water_body.gd#L273) · [stone](../../../scripts/slime_forms/stone.gd#L56) · [resources](../../../scripts/slime_forms/resources.gd#L386) · [islet](../../../scripts/gen/islet.gd#L444) |
| M46 | Surface feedback and footsteps | `B5 ~E3 ~F2 F6` | [world_surface](../../../scripts/environment/world_surface.gd#L5) · [water_combat](../../../scripts/slime_forms/water_combat.gd#L256) · [impact_audio](../../../scripts/audio/impact_audio.gd#L27) · [surface_contacts](../../../scripts/environment/surface_contacts.gd#L46) · [islet](../../../scripts/gen/islet.gd#L242) |
| M47 | Island, mainland and terrain | `A3 ~B5 F2 ~F4` | [islet](../../../scripts/gen/islet.gd#L83) · [valley_plan](../../../scripts/pcg/valley_plan.gd#L67) · [valley_ground](../../../scripts/pcg/valley_ground.gd#L73) · [highland](../../../scripts/pcg/mainland/highland.gd#L115) |
| M48 | Biome placement and conflicts | `A3 ~B2 ~B5` | [valley_region](../../../scripts/pcg/valley_region.gd#L186) · [valley_biomes](../../../scripts/pcg/valley_biomes.gd#L29) |
| M49 | Forest cover and static props | `~A3 ~F1 F2 F4` | [valley_cover](../../../scripts/pcg/valley_cover.gd#L543) · [forest_hlod](../../../scripts/pcg/forest_hlod.gd#L211) · [prop_lod](../../../scripts/environment/prop_lod.gd#L36) |
| M50 | Settlements, capital and underground structures | `~A1 ~A2 A3 ~F1 F2 F4` | [islet](../../../scripts/gen/islet.gd#L220) · [kingdom](../../../scripts/gen/kingdom.gd#L95) · [kingdom_surface](../../../scripts/gen/kingdom_surface.gd#L740) · [kingdom_depths](../../../scripts/gen/kingdom_depths.gd#L22) · [house_mesh](../../../scripts/pcg/ember/house_mesh.gd#L180) |
| M51 | Loading and residency | `~A2 ~A5 A8 ~F2 F4` | [world_load](../../../scripts/gen/world_load.gd#L315) · [model_stream](../../../scripts/gen/model_stream.gd#L93) · [residency](../../../scripts/activity/residency.gd#L36) |
| M52 | Camera, interior visibility and light | `~A5 B6 F2 ~F4` | [camera_follow](../../../scripts/camera/camera_follow.gd#L360) · [camera_obstruction](../../../scripts/camera/camera_obstruction.gd#L456) · [physics_batch](../../../scripts/activity/physics_batch.gd#L86) · [islet_sunset](../../../scripts/render/islet_sunset.gd#L162) · [room_visibility](../../../scripts/render/room_visibility.gd#L61) |
| M53 | Animation and pose delivery | `A5 A8 ~C2 F2 F3` | [settlement_life](../../../scripts/ai/settlement_life.gd#L247) · [pose_pool](../../../scripts/activity/pose_pool.gd#L57) · [meadow_animal](../../../scripts/ai/meadow_animal.gd#L406) · [meadow_pose](../../../scripts/environment/meadow_pose.gd#L212) · [quadruped_gait](../../../scripts/environment/quadruped_gait.gd#L89) · [kingdom_motion](../../../scripts/gen/kingdom_motion.gd#L154) |
| M54 | Particles and transient effects | `A8 F5` | [runtime](../../../scripts/activity/runtime.gd#L304) · [particles](../../../scripts/activity/particles.gd#L35) · [precipitation](../../../scripts/render/precipitation.gd#L48) · [rock_spray](../../../scripts/environment/rock_spray.gd#L41) · [impact_burst](../../../scripts/slime_forms/impact_burst.gd#L186) · [colony_view](../../../scripts/slime_forms/colony_view.gd#L138) · [flames](../../../scripts/slime_forms/flames.gd#L58) |
| M55 | Spatial audio and material feedback | `A8 B5 F6` | [runtime](../../../scripts/activity/runtime.gd#L305) · [game_audio](../../../scripts/audio/game_audio.gd#L204) · [course_audio](../../../scripts/audio/course_audio.gd#L63) · [virtual_voices](../../../scripts/audio/virtual_voices.gd#L64) · [impact_audio](../../../scripts/audio/impact_audio.gd#L27) |
| M56 | Visitor perception and batches | `~B1 ~B3 B4 =B6` | [encounter](../../../scripts/ai/encounter.gd#L34) · [meadow_animal](../../../scripts/ai/meadow_animal.gd#L204) · [colony](../../../scripts/slime_forms/colony.gd#L174) · [island_outpost](../../../scripts/gen/island_outpost.gd#L410) · [mill_croft](../../../scripts/pcg/mill_croft.gd#L223) |

The 435 observations include 234 bare, 106 partial, 18 fragmented, 61 dedicated and 16 conditional relationships. These counts are an inspection backlog. Do not divide bare entries by all observations to claim reuse.

## 3. Duplication and ownership decisions

| Scope | Shared work to verify | Retained decision or boundary |
| --- | --- | --- |
| D2 · M10/11/13/18/20/21/37/38 | Route 16 ordinary loose-list edits through the resource owner. | Keep outing cargo, meal turns, catches, beaver claims, recipe checks and station handoffs in action order. |
| D2 · M05/13/15 | Reconcile five restore edits and one failed-creation rollback separately. Together with ordinary edits this covers 22 sites in 11 scripts outside the owner. | Restore the original holder once. Suppress new rewards, harvests and deadlines during reconstruction or rollback. |
| B1/B3 · M10/13/18/20/22 | Replace five loose-food scans with ordered candidates from the existing index. Check hidden membership lookups in script and native paths. | Preserve distance origin, ties, height, diet, occlusion and protections. Only M22 changes freshness. See [food search](specs/world-simulation/spec.md#requirement-ordered-local-search-without-duplicate-population-scans). |
| B2/C3/C4 · M09/16/17/26/28/29 | Share fresh occupant data and compatible clearance tests. | Keep leader choice, housing, territorial rules, landing and attack interrupts local. |
| A4/A5/A6/C7 · M03/09/12/13/26–30/34 | Reuse compatible clocks, due work and life computations. | Keep action phases, biological rules, burrow delays and plot deadlines distinct. |
| E1/E4 · M39/41/42 | Filter the current heat snapshot and reuse exact exposure checks. | Preserve source exclusions, kiln rules, burning, washing and individual response timers. |
| D5/D6 · M13/15/19/34–40 | Notify committed removals and preserve existing scheduling services. | Global refill counts, clay inventory, bush protection, recipes, tree clocks and plot work have different semantics. |
| A2/F1–F6 · M01–04/31/43–55 | Verify bind, unbind, visibility, residency and presentation work separately. | Keep terrain generation, weather accumulation, rendering, sound and simulation on their own lifetimes. |

## 4. Completion checks

The inventory above is a historical baseline. Maintain only changed ownership, evidence and exceptions here. Link existing tests or measurements once for consumers that share the same proof. See the [handoff evidence](#6-handoff-evidence) and the [checklist](tasks.md) for current status.

| Scope | Baseline | Required evidence on the active route |
| --- | --- | --- |
| A · W01/W02 | 56 entries including the M16 prototype | Every production module has a verified state owner, trigger and invalidation path. Reconcile membership changes, including M16 when live. |
| B · W03 | 22 external writes across 11 scripts | Zero direct mutations of the resource owner's loose collection by other modules. Check aliases and new call sites as well as the original 16 ordinary, five restore and one rollback cases. |
| B · W04 | Five consumer scans | All five use local ordered candidates. No hidden traversal per candidate or lookup of retained targets. Verify on fixed local density with increasing distant items. |
| W05 · flagged relationships | Eight D2 flags plus B1 and B3 for each of five consumers | Resolve all 18 by module and capability. Record removed work or a justified local rule with owner, evidence and revisit trigger. No unexplained flag remains. |
| W05 · shared data | Reviewed facts and operations | Identify the authoritative source and retire duplicate writers. Document any distinct lifetime, semantics or read-only projection and its invalidation. |

The flags and edit sites overlap. Count them separately. A local rule cannot waive the write or search targets. Report counts, changes and residual gaps under the [coverage rules](design.md#coverage-and-evidence).

## 5. Frozen ownership scope

At the start of 4.0 the working tree was based on `ed11cf22caaa9cc1776ce15f06ace07a74083d06` with local changes. All 129 distinct relative source and test paths in sections 1–2 resolved. Recounting the capability tokens in the 56 rows reproduced 234 bare, 106 partial, 18 fragmented, 61 dedicated and 16 conditional observations. No production entry was added or retired. M16 has nine conditional observations and no driver or physics LOD caller in production. Keep its tests outside both production denominators until the first live takeover. This leaves **55 production modules and 426 observed relationships**. Each service counts once for its own state. A consumer still has to demonstrate its own handoff. A preview, extra binding, flag variant or test is never another module.

The table locates the active writers behind the [entry points](#2-module-integration). Read it as a responsibility map, not a migration score. In the absence of an alternative the existing local writer remains the fallback. Test names are reproduction targets for `./verify.ps1`. Only the runs in [handoff evidence](#6-handoff-evidence) have been replayed for this handoff.

| IDs | State owner and action point | Release, rejection or recovery | Checks |
| --- | --- | --- | --- |
| 01–03 | Islet attaches one Runtime and store. WorldObject owns each view lease. ActorLOD requests a decision and captures delivery at the caller. | World close invalidates rows. Reject late releases, use local phase on denial and reset view time on re-entry. | native_ecs, world_object, activity_runtime, actor_lod |
| 04–05 | ValleyRegion mounts the current plan and steps production. Journal validates the snapshot before SurvivalWorld reconstructs item keys and site references. | Release only this region. Reject invalid snapshots before writes and rebuild transient references. | biome_entry, survival_journal, region_jobs |
| 06–08 | Player owns the active form. The controller solves the body on physics ticks. PrimitiveGuard and WaterCombat resolve their own contacts. | A body swap invalidates old RIDs and guards against a second step. | phase_one_mobility, primitive_guard, water_combat |
| 09–12 | Colony senses before birth-order actions. CompanionOuting owns traveler cargo. HomeCare and Colony own delivery and dinner turns. Nursery assigns play and riding. | Interrupt or cancel at the original action. Restore the individual, release cargo once and clear expired claims. | companion_outing, home_berry_care, campfire_dinner, nursery_ride |
| 13–15 | Foraging owns rabbit, bush and burrow clocks after residents. SpaceSlime follows the player. Resources owns both bags. Stations own recipe progress. | Cancel stale bites and targets. Rebuild cargo from saved keys. Reject unusable recipes or full destinations. | foraging, space_bag, form_station, survival_transactions |
| 16 | ControlTransfer and PhysicsLOD are exercised by fixtures only. | Revisit at 5.1 and 5.5. | slime_drivers, slime_physics_lod |
| 17–19 | ValleyWildlife steps groups. Meadow encounters decide catches and food. Meadow runtime keeps tree timers across rig changes. | Recheck sight, interrupts and landing order. Release captured views and rebuild trees from current growth. | meadow_animals, meadow_hunt, biome_meadow, biome_entry |
| 20–21 | Forest steps its roster. ValleyBiomes supplies bear inputs and steps Wetland. Beaver encounter owns the stick lease. | Check current bindings at action, drop the lease on interruption and release only the exiting roster. | biome_forest, biome_wetland, biome_entry |
| 22–23 | Lake advances ordered members. The store steps registered koi. Other species and contacts stay on their actors. | Reject partial registration, repair before retry and commit only to the current rig. Local actors handle unregistered schools. | biome_lake, lake_fields |
| 24–25 | ValleyBiomes advances snow and volcano from the current terrain survey. Volcano owns site occupancy and spent keys. | Reject mismatched terrain, clear contacts on exit and restore spent keys only in the same world. | highland_entry, biome_snow, biome_volcano |
| 26–29 | SettlementLife schedules household routines. Croft and baker own their turns. Watch, village guard and outpost own separate alerts and combat. | Rebind beds and workers on rebuild. Clear invalid targets and allow alarm expiry and return. | settlement_life, mill_neighbors, mill_croft, outpost, guard_contact |
| 30–31 | DepthsEncounters owns enemy turns and interrupts. MainlandDragon owns flight time even off screen. | Invalidate replaced targets. Script flight stays active when native registration is off or unavailable. | depths_encounters, mainland_dragon |
| 32–33 | Resources advances loose physics, pickup input and carried load. BodyProcessing resolves a recipe at its action point. | Reissue colliding keys, retest ownership and capacity and invalidate old grid handles. | survival_transactions, floater_batch, phase_two_inventory |
| 34–35 | Crops owns plot work and quotas on the garden step. Homestead and BuildSites own placement and storage. | Reconcile seats, rebuild deadlines from remaining work and reject blocked sites. | background_simulation, growth_dispatch, homestead |
| 36–38 | Production owns detached orders by site. Bound mill and craft workers handle local intake, motion and delivery. | Release or rebind by site and version. A pending order settles once across restore. | region_jobs, valley_crafts |
| 39–40 | SlimeKiln owns firing. TreeImpacts owns drops. FirstFire consumes the available supply at interaction. | Reconstruct firing and branch state without repeating rewards. | phase_two_kiln, driftwood, tree_impact |
| 41–42 | FamilyHeat samples sources. OilReaction advances each exposure. VegetationContact and VegetationFire own plant response. | Renew the snapshot next step. Cancel exposure on washing and retire spent sources. | oil_digestion, campfire_dinner, vegetation_contact |
| 43–44 | IslandWeather advances the world clock and weather schedule. Surface and precipitation owners consume current exposure. | Restore weather separately from display bindings and reacquire surfaces on remount. | weather_timeline, weather_surfaces |
| 45–46 | CrestHost and RigidWaterBody resolve current water samples. SurfaceContacts and impact handlers consume body contacts. | Clear resting requests and discard obsolete body contacts on release. | floater_sleep, buoyancy, world_surface_play |
| 47–50 | Islet and ValleyPlan generate terrain. ValleyBiomes reserves sites. Cover and prop owners select views. Kingdom builds districts and interiors. | Rebuild on changed seed, survey or region. Static batches do not gain per-instance ticks. | mainland, biome_entry, building_hlod, kingdom_depths |
| 51–52 | WorldLoad and ModelStream control residency. CameraFollow, obstruction, room visibility and lights consume current bindings. | Cancel obsolete loads and invalidate visibility on camera or region changes. | world_load, model_stream, camera, room_openings |
| 53–55 | PosePool leases rigs to due animation owners. Particle and voice services budget requests from presentation and contact callbacks. | Release leases on exit. New views refresh pose. Retired effects and voices do not advance logic. | resident_poses, particle_budget, virtual_voices |
| 56 | Encounter samples visitors at the calling family's sensing point. It does not own their actions. | Reject stale samples and use local rays when the batch cannot answer. | shared_perception, wildlife_encounters |

For the first slice, freeze the five local searches (M10/13/18/20/22) separately from the eight fragmented D2 relationships (M10/11/13/18/20/21/37/38). Count one B1 and one B3 flag per search. M05 and M15 also edit membership during reconstruction and rollback but had no D2 flag. Initial removal counts are 0/22 external writes and 0/5 full scans. Sharing a pickup identity gives no credit for reusing a search. The remaining relationships need separate fact and operation classification in 6.3. Whole-world reuse, batch and view-free rates are unavailable until those eligible sets are reviewed.

## 6. Handoff evidence

### A · Before changing resource callers

The 4.7.2 player executable had SHA-256 `da15f327429a469b5729c9188328dcfc2b480ee85b420d0619941f2fab796883`. Pre-edit Git blob prefixes were `acfd3f5` (runtime), `6a133ef` (resources), `8ae6766` (spatial index), `4926250` (native pickup), `d9f83eb` (colony) and `b93915b` (lake). Use the generated play entry, original fixture clocks, default world seed 2485, and terrain seeds 2485 and 76 for the paired biome fixtures. These headless runs establish behavior only.

- M01–04, M09 and M17–25 use default phase families (companion, resident, depths), script delivery clocks and individual forest and wetland wake checks. The lake uses native views and registered koi with the region's 0.1 s food refresh. Additional sensor filters, dual clocks, shared range sleep, native landing, flight and order experiments are off. Reopen a parked speedup only under the [experiment policy](design.md#optional-experiments).
- M05/10/11/13/15/18/20/21/32–38 retain the pre-edit local action points in section 3. The rollback reference is Resources with the existing loose array, pickup grid, native pickup step and script fallback, the five ordered linear food searches, crop reconciliation with batch growth, and the dedicated production queue. Restore the whole affected writer and reader together at a safe point. No change to save fields, physics rate or the two scenes.
- The first `./verify.ps1` invocation passed **21/21**. [Runtime](../../../tests/test_activity_runtime.gd), [object](../../../tests/test_world_object.gd), [store](../../../tests/test_native_ecs.gd) and [ActorLOD](../../../tests/test_actor_lod.gd) cover stale exits, world changes, row swaps and once-only decision delivery. [Biome entry](../../../tests/test_biome_entry.gd), [lake](../../../tests/test_biome_lake.gd) and [volcano](../../../tests/test_biome_volcano.gd) cover view rebuilds and regional isolation. [Region jobs](../../../tests/test_region_jobs.gd) covers detached restore, worker replacement and the eight production combinations. The seven integrated cases together ran 9,217 physics ticks in eight scene builds.

```powershell
./verify.ps1 native_ecs world_object activity_runtime activity_services activity_backends activity_sharing actor_lod biome_entry biome_meadow biome_forest biome_wetland biome_lake biome_volcano survival_journal survival_transactions foraging form_station companion_outing campfire_dinner region_jobs valley_crafts
```

[Claim observation](../../../tests/test_slime_claims.gd) repeats the same near-player turn with diagnostics off and on, seed 2485. The extra distant AI read and snapshot leave the lighting sample, activity and due tick unchanged. Both runs deliver one decision, then inventory and swallow events, one player holder and the same next random value. A second request in the same step cannot take the serving or repeat the decision.

The second default invocation passed **13/13**. The explicit script pickup fallback passed **2/2** in a separate process. The last three default checks are isolated fixtures and confer no live control or grouped storage credit.

```powershell
./verify.ps1 slime_claims background_simulation home_berry_care meadow_hunt floater_batch floater_sleep phase_two_inventory space_bag growth_dispatch oil_digestion slime_drivers lake_fields slime_crowd
$env:SLIME_NATIVE_PICKUP_STEP = "0"
./verify.ps1 slime_claims survival_transactions
```

### Existing integration failures

Before the resource changes, `./verify.ps1 abbey kingdom_depths settlement_routes` passed only `settlement_routes`. Isolated runs with the same timing flags reproduced both walk limits in [the underground route](../../../tests/test_kingdom_depths.gd#L99). At 1,100 steps the abbey return stopped at XZ (−11.30743, −12.50766) for (−11.26, −15.0), 2.49 m short. The first depths walk stopped at (−0.055283, −13.88263) for (0, −17.46), 3.58 m short. This agrees with the [prior integration record](integration.md#L79). Preserve the original movement, input and thresholds for 6.4.

### B · Checked resource transfers

The 16 ordinary, five restore and one rollback sites now delegate membership to [Resources](../../../scripts/slime_forms/resources.gd). Its publication and withdrawal methods update loose order and holder together. Spatial presence alone grants no claim. A late action checks its original handle, world and view, then checks current reach and sight. Working arrays belong to the actor or storage object that received the item. Failed capacity and crafting checks leave inputs available. Failed preparation releases its private row and key. Restore reuses the saved key without gameplay notifications and invalidates the old claim.

[The ownership guard](../../../tests/test_pickup_ownership.py) checks scripts, tools and tests. It covers ordinary field writes, array methods, indexed assignments, `get` and `set`, and simple chained aliases including the old profiling alias. It excludes only Resources and does not attempt to resolve arbitrary dynamic GDScript. The remaining ordered array walks support physics, global quantities, inventory or saving.

[Camp dinner](../../../tests/test_campfire_dinner.gd) covers private cargo, atomic pair return, precheck contention, re-entry and exactly one growth and digestion event. [Live claims](../../../tests/test_slime_claims.gd) covers both claim orders, stale generation, foreign owner, stale reach, rollback, capacity, re-delivery and reservations across restore. [Inventory](../../../docs/modules/inventory.md) describes the active interface. Performance credit for the five searches requires the separate W04 measurements.

The weather regression exposed a snow hoofprint batch skipped by the mesh-only binder. [Weather surfaces](../../../tests/test_weather_surfaces.gd) checks shared material binding and repeated registration. The [matched temporary review](../../../screenshots/temporary/ECS/20261230-022307-雪地蹄印天气响应) has two hidden 4K Forward+ captures at the same generated track, 200 instances, 43.5° FOV, 36 frames at 12 Hz. The board discovered both versions. Seeks to 0, 18 and 35 matched sequential decoding in both clips. This is separate from ECS performance evidence.

On the rebuilt Godot binary `f0a009c79e27e7c544c12f4743d0c3da34828084899a495187067b320f739577`, the default run passed **19/19** in 13 launches. The Python guard passed **2/2** and reported zero external writes. The local-search candidate passed **6/6** and **5/5**. The first run below includes the two new input paths in focused fixtures regardless of the launch flag.

```powershell
./verify.ps1 food_index slime_claims campfire_dinner survival_journal survival_transactions foraging home_berry_care biome_wetland region_jobs background_simulation phase_two_inventory space_bag valley_crafts weather_surfaces biome_snow snow_tracks highland_entry biome_lake activity_sharing
python -B -m unittest discover -v -s tests -p test_pickup_ownership.py
$env:SLIME_ECS_LOCAL_FOOD = "1"
./verify.ps1 slime_claims floater_batch companion_outing foraging biome_meadow biome_forest
./verify.ps1 biome_lake lake_fields native_ecs activity_backends activity_sharing
```

### B · Ordered local food

[Resources](../../../scripts/slime_forms/resources.gd) owns the ordered loose collection. The four land observers and [lake](../../../scripts/biomes/lake/region.gd) request candidates at their original action points. `SLIME_ECS_LOCAL_FOOD=0` selects A, the post-W03 reference with a complete read and the old lake timer. `=1` selects B, the local read with current school inputs. Both arms already use the checked transfers, the same pickup grid and the same player membership lookup. This comparison cannot isolate the cost of W03 or separate the koi freshness change from its spatial lookup.

The [native query](../../../engine/modules/slime_jolt/slime_activity_steps.cpp) walks the current spatial cells, validates handle, view, owner, key, availability and order and sorts only out-of-order local hits. The script route uses the existing grid collector. Neither route asks the player sampler for food. The current read is valid only for that synchronous search. Retention and commitment check the item again. Re-release gets a new order. A school origin receives at most one search, including no-hit and same-update repair. Inactive schools do not poll. The output never survives that update.

[Food index](../../../tests/test_food_index.gd) compares the four land selectors and player on equal distances, protected fruit, both outing sight lines, a blocked ray, a retained target, re-release and cross-cell movement. A reflected, rotated, nonuniform grid and dense row swap kept the same order. Adding 0, 64, 512 and 2,048 distant pickups left one read at **8 cells, 2 candidates, 2 membership probes and 0 scan rows**. With native pickups enabled, both lookups occurred in the module. A wrong key, rebound view and in-progress transfer were rejected on both routes. [Lake](../../../tests/test_biome_lake.gd) checks movement, packing, replacement, expiry, paused schools, retry and first-equal ties on seeds 2485 and 76. The script fallback passed **4/4** with `SLIME_NATIVE_PICKUP_STEP=0` and `SLIME_ECS_LOCAL_FOOD=1` for `food_index biome_lake slime_claims survival_transactions`.

#### W04 callback comparisons

[Measurement script](../../../tools/measure_food_queries.gd), [round 1](evidence/food-r1.json) and [round 2](evidence/food-r2.json). Rebuilt engine SHA-256 `601308f40d0756af97045d4e045a6749018f4201f314de15ee6562e201cbbe00`. Launch the script headless with `-- --check` for the untimed replay, then launch fresh processes with no user arguments and with `-- --reverse`. Four arms use identical initial inputs, no observer overlay, no dual execution during timing and no engine tick between competing callback blocks. The generated mainland has 141 loose items, 11 lake actors and 6 koi. Four live groups registered and retired exactly 44 entity rows in each run. Five lake cases each matched motion, action, phase, yaw, events and clocks every step for 120 untimed steps. Extra current-input cases are covered by the lake regression.

Land rows measure one complete call to each of the four search methods plus player selection, at fixed decision points. They are a simultaneous search workload, not the cost of every animal tick. Numbers in the case names denote near and remote items. The moving case also crosses a cell and withdraws and returns an item each step. Lifetime includes fixture setup, 65 bodies, 32 invalidations and searches and teardown. Lake rows measure the complete generated-region physics callback, including target preparation, active gating, all species and presentation, with one stationary new berry and the indicated extra remote items. Registration and release are separate observations in the raw files. The initial empty-land and inactive-lake cases retain idle dispatch costs.

Units are µs per call or per lifetime. After warm-up each process alternated six ABBA and six BAAB groups. The cost columns show the median per-arm block mean. The two order columns show B − A median / MAD / B wins out of six, first ABBA then BAAB. Raw files retain each group, warm-up blocks, separate one-call samples, P50/P95/P99 and peaks. Single-call tails use 960 samples per arm or 480 above 1,000 items.

| Workload | R1 A → B | R1 ABBA · BAAB | R2 A → B | R2 ABBA · BAAB |
| --- | ---: | --- | ---: | --- |
| `land-4-0` | 45.70 → 43.18 | -3.22/0.77/6 · -2.16/0.23/6 | 47.23 → 43.52 | -3.79/1.84/6 · -3.31/1.18/5 |
| `land-4-64` | 496.17 → 44.36 | -453.77/3.54/6 · -446.47/6.67/6 | 501.14 → 45.16 | -454.91/3.19/6 · -452.59/4.14/6 |
| `land-4-512` | 3680.97 → 47.44 | -3649.03/52.22/6 · -3624.34/61.59/6 | 3719.59 → 48.59 | -3656.28/10.72/6 · -3743.28/26.34/6 |
| `land-4-2048` | 15546.13 → 52.00 | -15524.78/109.03/6 · -15481.63/99.53/6 | 15710.66 → 49.66 | -15615.53/290.06/6 · -15866.25/277.75/6 |
| `land-0-0` | 5.49 → 5.46 | -0.37/0.52/4 · 0.00/0.02/2 | 5.38 → 5.41 | -0.02/0.08/4 · -0.01/0.04/3 |
| `land-48-0` | 368.11 → 281.48 | -81.21/8.97/6 · -80.21/0.99/6 | 368.26 → 279.85 | -86.57/2.48/6 · -88.70/1.57/6 |
| `land-4-64-moves` | 528.25 → 75.60 | -458.73/3.33/6 · -444.77/5.02/6 | 535.20 → 73.22 | -464.08/9.78/6 · -458.28/1.77/6 |
| `lifetime` | 43507.75 → 24224.00 | -19766.75/428.50/6 · -19211.25/498.25/6 | 43478.00 → 24291.75 | -19463.75/796.00/6 · -18923.50/294.50/6 |
| `lake-idle` | 2.10 → 2.11 | 0.00/0.01/2 · 0.00/0.01/2 | 2.11 → 2.11 | 0.00/0.00/2 · 0.00/0.00/1 |
| `lake-0` | 124.79 → 122.11 | -2.38/2.85/4 · -2.81/4.33/4 | 121.79 → 120.36 | -4.24/3.08/4 · 0.98/1.58/2 |
| `lake-64` | 149.35 → 125.75 | -23.18/2.34/6 · -24.84/1.11/6 | 152.55 → 121.64 | -31.91/1.27/6 · -28.13/3.01/6 |
| `lake-512` | 350.05 → 124.92 | -227.50/9.39/6 · -224.83/4.67/6 | 357.31 → 121.70 | -235.49/3.32/6 · -228.98/4.80/6 |
| `lake-2048` | 1061.18 → 123.54 | -936.86/16.54/6 · -936.38/9.84/6 | 1114.96 → 123.70 | -985.88/4.99/6 · -1001.02/14.44/6 |

The initial script sort regressed the 48-item local workload (about 362 → 1,110 µs). Native ordering over a temporary handle list removed that regression but still cost about 9 µs on the four-item workload. The measured implementation reads the existing buckets directly. Both final rounds improve small, dense, moving and distant land workloads. The active lake with no extra remote items is close to parity. One reversed order has a small positive median. The corresponding A/B P95 values are 199/168 and 197/160 µs, P99 values 244/246 and 212/242 µs. At 2,048 extra remote items the lake callback median falls from about 1.1 ms to 0.124 ms, with P99 7,171/226 and 7,733/235 µs. Do not apply stress-case gains to the ordinary generated population.

#### W04 whole-frame comparisons

The [spawn sampler](../../../tools/profile_spawn.gd) records 600 frames after 75 warm-up draws. The [route](../../../tools/profile_activity_route.gd) keeps all ten checkpoints and 75 warm-up draws. Both use a hidden desktop with 3840×2160, Forward+, 4× MSAA, seed 2485 and the original physics frequency. `--timed-steps` connects the same physics interval collector on both arms. It emits samples only after timing. The observer overlay and dual execution stay off. GPU timing, physics interval and draw-to-draw time are separate measures. Counts over 12 ms refer to the latter. The [inspection target](../../../docs/contract.md) is provisional for play.

Use `SLIME_ECS_LOCAL_FOOD=0` for A and `=1` for B, one process per arm. The [same hidden runner](../../../tools/godot_process.py) launches the console executable with `--resolution 3840x2160 --path . --script res://tests/test_mainland_play.gd -- --real --seed=2485 --timed-steps --profile-spawn`. Use `res://tools/profile_activity_route.gd` without `--profile-spawn` for the route. Keep only complete logs accepted by [the route parser](../../../tools/activity_route.py). The numeric files retain the exact arguments, environment, build, per-process summaries and raw intervals in milliseconds. Each row averages two independent launches' percentiles and FPS. Frame counts and timeouts are totals.

| Run | Arm | Frames | Frame P50/95/99 | Physics P50/95/99 | GPU P50/95/99 | FPS | >12 ms | >16⅔ ms |
| --- | --- | ---: | --- | --- | --- | ---: | ---: | ---: |
| [spawn ABBA](evidence/food-spawn-abba.json) | A | 1200 | 10.555/11.281/12.622 | 3.945/5.824/6.573 | 9.191/9.509/9.648 | 94.057 | 24 | 0 |
| [spawn ABBA](evidence/food-spawn-abba.json) | B | 1200 | 10.544/11.58/13.02 | 3.975/5.908/7.075 | 9.183/9.527/9.627 | 93.742 | 41 | 0 |
| [spawn BAAB](evidence/food-spawn-baab.json) | A | 1200 | 10.557/11.112/12.538 | 3.948/5.365/7.387 | 9.2/9.499/9.605 | 94.258 | 19 | 0 |
| [spawn BAAB](evidence/food-spawn-baab.json) | B | 1200 | 10.557/11.565/13.429 | 3.902/5.802/7.085 | 9.204/9.52/9.671 | 93.685 | 37 | 0 |
| [route ABBA](evidence/food-route-abba.json) | A | 9631 | 12.586/15.869/17.938 | 5.036/6.571/7.472 | 11.08/14.128/16.157 | 78.152 | 6119 | 217 |
| [route ABBA](evidence/food-route-abba.json) | B | 9418 | 12.794/16.547/19.163 | 5.289/7.623/9.252 | 11.162/14.284/16.338 | 76.264 | 6361 | 428 |
| [route BAAB](evidence/food-route-baab.json) | A | 9577 | 12.637/16.006/18.17 | 5.187/6.945/8.392 | 11.054/14.203/16.215 | 77.613 | 6181 | 251 |
| [route BAAB](evidence/food-route-baab.json) | B | 9593 | 12.621/15.967/17.914 | 5.051/6.511/7.645 | 11.073/14.215/16.099 | 77.792 | 6173 | 218 |

The ABBA route runs slowed on the return to the cave with B. B's mean return-segment frame P99 was 5.07 ms higher. Reversing the order gave −0.07 ms. The full route physics P99 difference also reversed, from +1.78 ms to −0.75 ms. Both arms exceed 12 ms on substantial parts of the route. The spawn comparison produced 43 frames over 12 ms for A and 78 for B across both orders, but B's individual counts range from 6 to 31. These runs alone do not support a frame-time improvement.

A separate repeat isolated the spawn run from other checks. It started in BAAB order, then ABBA, with no commands inspecting the project during sampling. A and B had respectively 36 and 45 frames above 12 ms out of 2,400 each. Neither exceeded 16⅔ ms. Mean FPS and physics P95 are close. Frame P95 was 0.07–0.08 ms higher for B. Frame P99 changed direction across the two orders.

| Run | Arm | Frames | Frame P50/95/99 | Physics P50/95/99 | GPU P50/95/99 | FPS | >12 ms | >16⅔ ms |
| --- | --- | ---: | --- | --- | --- | ---: | ---: | ---: |
| [quiet-spawn ABBA](evidence/food-quiet-spawn-abba.json) | A | 1200 | 10.535/11.135/12.428 | 3.903/5.384/6.604 | 9.194/9.471/9.61 | 94.328 | 16 | 0 |
| [quiet-spawn ABBA](evidence/food-quiet-spawn-abba.json) | B | 1200 | 10.549/11.202/12.613 | 3.86/5.265/6.998 | 9.191/9.473/9.618 | 94.324 | 25 | 0 |
| [quiet-spawn BAAB](evidence/food-quiet-spawn-baab.json) | A | 1200 | 10.533/11.119/12.534 | 3.882/5.366/6.63 | 9.2/9.461/9.608 | 94.257 | 20 | 0 |
| [quiet-spawn BAAB](evidence/food-quiet-spawn-baab.json) | B | 1200 | 10.531/11.2/12.456 | 3.829/5.444/6.434 | 9.191/9.48/9.631 | 94.297 | 20 | 0 |

The [untimed observer run](evidence/food-route-counts.json) records the diagnostic wrapper and per-segment counts. The active duration varies slightly across real-time launches. A recorded 544 searches and 76,711 full-scan rows in 3,695 steps. B recorded 5,517 searches, 11,678 cells, 164 spatial candidates, 164 native membership checks and **zero full-scan rows** in 3,701 steps. This includes the increase to one search per active school origin per update. The return segment alone went from 237 searches and 33,417 rows to 2,380 searches and 72 candidates. The membership total also includes ordinary ownership checks outside food searches. Player membership probes were 1,007 and 1,006. The observation run is excluded from the timing data.

#### AI budget and live feeding

Each `tools/performance.py ai --check` had a separate process. Active comparison `20261228-014424-620866` has a physics P95 of 5.941 ms. The first block used BBBAAA and the second used ABBABAAB. Both blocks returned failure for the A overages below. All seven B checks passed. Keep the existing limits. These checks sample the broader AI workload. They cannot attribute an individual long step to a food reader.

| Run on 20261230 | Arm | AI mean ms | Physics mean ms | Physics P95 ms | Check |
| --- | --- | ---: | ---: | ---: | --- |
| 032116-021009 | B | 1.4232 | 4.8406 | 5.7875 | pass |
| 032149-321088 | B | 1.4235 | 4.8966 | 6.1585 | pass |
| 032221-454636 | B | 1.4944 | 4.9034 | 5.8665 | pass |
| 032302-500388 | A | 1.3638 | 4.8712 | 5.6675 | pass |
| 032335-958719 | A | 1.3882 | 4.8214 | 5.9180 | pass |
| 032410-190761 | A | 1.4987 | 5.0144 | 6.8400 | **fail +15.1%** |
| 033101-721363 | A | 1.4584 | 5.0754 | 6.2625 | pass |
| 033135-294232 | B | 1.3853 | 4.9132 | 5.7860 | pass |
| 033207-739977 | B | 1.3971 | 4.8214 | 5.5040 | pass |
| 033240-653256 | A | 1.4595 | 4.8930 | 5.8115 | pass |
| 033313-029779 | B | 1.3832 | 4.9501 | 5.7660 | pass |
| 033346-034178 | A | 1.4450 | 4.9096 | 5.8230 | pass |
| 033419-182555 | A | 1.5410 | 5.2518 | 7.4315 | **fail +25.1%** |
| 033453-963717 | B | 1.3942 | 4.8612 | 5.5355 | pass |

For the visual replay both arms used seed 2485, the first generated koi school and the actual pickup and release of `berry/(-18.65, 1.62, 7.45)/12`. Captured at 1280×720, low, FOV 70°, 60 Hz, every fifth step. The two 36-frame, 12 fps videos are on the temporary board under `ECS · 锦鲤投喂时机` (`screenshots/temporary/ECS/20261230-032525-锦鲤投喂时机`). Frame seeks matched sequential decode at 0, 8, 14, 21 and 35 in both. The same-build v1 reference fed on [30,44) and [65,93). The v2 current-input route fed on [30,40) and [64,89). Both released on step 15, with matching sampled item positions throughout. B drops the first meal when the fruit sinks below the surface band and stops tracking the second as it leaves school reach. These recordings verify the action and timing. They are excluded from performance costs.

To stress the full active school, the [real-time replay](evidence/food-feeding.gd.txt) starts a new generated play world for every launch, collects the same generated berry, spawns the water form at the same lake and aims the camera at the school. The first smoke test with uncontrolled player aim produced zero feeding frames, failed and was discarded. The measured runs use the same aim and default FOV in both arms. The player settles for at least 90 frames and 105 physics ticks, then releases the item. Measure 240 render intervals at 4K with the original MSAA, 60 Hz physics and live camera projection. No fixed FPS, image readback, audit counters or dual execution. Require a live native school, a nonzero feeding interval, one clock advance per physics step and an equal number of measured steps. Launch with the same process flags as the other 4K runs, putting a temporary copy of the linked script in the project as a `.gd` file. The raw records include release pose and velocity, which vary slightly with real-time stepping.

| Run | Arm | Frames | Frame P50/95/99 | Physics P50/95/99 | GPU P50/95/99 | FPS | >12 ms | >16⅔ ms |
| --- | --- | ---: | --- | --- | --- | ---: | ---: | ---: |
| [feeding ABBA](evidence/food-feeding-abba.json) | A | 480 | 14.756/16.417/18.498 | 6.182/8.902/10.159 | 13.368/13.677/13.859 | 67.012 | 480 | 18 |
| [feeding ABBA](evidence/food-feeding-abba.json) | B | 480 | 14.775/16.129/19.081 | 6.052/8.382/10.182 | 13.392/14.09/17.495 | 66.879 | 480 | 20 |
| [feeding BAAB](evidence/food-feeding-baab.json) | A | 480 | 14.675/15.057/15.45 | 5.777/6.804/8.475 | 13.336/13.645/13.789 | 68.026 | 480 | 2 |
| [feeding BAAB](evidence/food-feeding-baab.json) | B | 480 | 14.69/15.075/15.488 | 5.798/6.676/8.835 | 13.344/13.651/13.776 | 67.994 | 480 | 2 |
| [repeat-feeding ABBA](evidence/food-repeat-feeding-abba.json) | A | 480 | 14.689/15.141/15.971 | 5.906/7.489/9.341 | 13.356/13.668/13.82 | 67.934 | 480 | 2 |
| [repeat-feeding ABBA](evidence/food-repeat-feeding-abba.json) | B | 480 | 14.688/15.167/15.845 | 5.992/7.545/8.914 | 13.356/13.692/13.792 | 67.892 | 480 | 3 |
| [quiet-route ABBA](evidence/food-quiet-route-abba.json) | A | 9433 | 12.759/16.921/21.018 | 5.134/7.394/9.423 | 11.085/14.407/16.429 | 76.21 | 6198 | 505 |
| [quiet-route ABBA](evidence/food-quiet-route-abba.json) | B | 9374 | 12.85/16.986/20.406 | 5.345/7.599/9.074 | 11.182/14.418/16.571 | 75.683 | 6375 | 577 |
| [quiet-route BAAB](evidence/food-quiet-route-baab.json) | A | 9386 | 12.817/16.638/19.621 | 5.276/7.394/8.852 | 11.189/14.345/16.34 | 76.179 | 6379 | 468 |
| [quiet-route BAAB](evidence/food-quiet-route-baab.json) | B | 9643 | 12.58/15.891/17.884 | 5.065/6.602/7.522 | 11.089/14.135/16.039 | 78.148 | 6125 | 207 |

The first ABBA includes a 21.191 ms GPU P99 in launch two, with all other launch GPU P99s under 14 ms. Retain the entire group above and use a new four-launch ABBA with the original BAAB for the comparison. All 12 launches fed. Both arms spend more than 12 ms per frame with this view, including over 13 ms of GPU time. The two selected orders have a 0.018–0.026 ms increase in average launch frame P95. Physics P95 moves in opposite directions. The repeat route was measured BAAB then ABBA without running any other project commands. The return segment's B − A frame P99 was −4.34 ms then −1.48 ms. Across the four route orders the slower individual launches occur on both arms. A return slowdown tied to the local search did not recur.

The next table uses adjacent A/B pairs within each whole-frame order to expose the spread. Entries show B − A median in ms / median absolute deviation / B wins out of four pairs. Outer callback blocks above use both A and both B observations per order as specified. Raw per-launch frame, GPU and physics arrays are linked in the arm tables.

| Workload | Frame P95 | Frame P99 | Physics P95 | Physics P99 |
| --- | --- | --- | --- | --- |
| Spawn | 0.298 / 0.175 / 0 | 0.400 / 0.472 / 2 | 0.089 / 0.264 / 2 | 0.408 / 0.279 / 1 |
| Spawn repeat | 0.081 / 0.127 / 1 | -0.044 / 0.156 / 2 | -0.092 / 0.027 / 3 | 0.244 / 0.151 / 1 |
| Route | 0.310 / 0.349 / 1 | 0.269 / 0.525 / 2 | 0.242 / 0.676 / 2 | 0.533 / 1.248 / 2 |
| Route repeat | -0.747 / 0.979 / 2 | -1.737 / 3.052 / 2 | -0.710 / 1.013 / 2 | -1.330 / 1.685 / 2 |
| Feeding, replacement ABBA | 0.025 / 0.055 / 2 | 0.037 / 0.588 / 2 | -0.128 / 0.449 / 3 | -0.021 / 0.717 / 2 |

**Decision.** Enable the ordered local read at world construction for all five observers. The land and high-remote-density callback gains repeat. The base lake callback, 4K feeding and independent frame comparisons support parity within run variation. The small positive spawn P95 and mixed physics tails remain worth tracking. No claim of a whole-frame speedup. B met the existing AI checks. The two A failures remain recorded. To roll back, stop at world teardown, set `SLIME_ECS_LOCAL_FOOD=0` and construct the next world. This also clears any old lake timer and list. Keep the reference implementation through integrated acceptance. Setting `SLIME_NATIVE_PICKUP_STEP=0` selects the script index without restoring the scan.

With the default changed, `./verify.ps1 food_index biome_lake slime_claims campfire_dinner survival_transactions foraging companion_outing biome_meadow biome_forest biome_wetland floater_batch meadow_motion meadow_animals meadow_hunt meadow_clearance slime_crowd slime_physics_lod slime_drivers survival_journal` passed **19/19** in 11 launches. This also freezes the next handoff on the same build. The live owner is Resources for loose membership, with the established observer at each action point. Ground motion owns occupancy rows, PhysicsLOD publishes solved player and member centers and meadow groups publish their own landings in order. The first crowd replay uses seed 301, count 48 and spacing 1.15 with steering and straight paths. Keep the existing script meadow landing and unbatched ground movement during this handoff.

### B · Occupancy and action order

D1 uses the 19-case handoff above, including the generated den, meadow and forest owners. There is no second occupancy index. [Ground motion](../../../scripts/slime/ground_motion.gd) checks the world generation for a mover, a supported landing, each potential blocker and a size or position update. Physical slots remain removable after retirement. [PhysicsLOD](../../../scripts/slime_forms/physics_lod.gd) rejects missing rows before dispatch. [Meadow](../../../scripts/ai/meadow_animal.gd) retains the sensed roster, publishes each current landing at the original turn and removes retired occupants. A replacement publishes its own position and waits for the next decision. Other actors' positions, such as the separate den rabbit, stay intact.

[Resources](../../../scripts/slime_forms/resources.gd) resolves retained food handles through the current row. Companion, den and meadow decisions no longer follow a recycled node into a different generation. The bear checks the current reach and sight, binds the selected entity and calls the resource owner before publishing a feed contact. A failed transfer produces no meal notification. The two-claimant den replay and contested camp dinner still go through the same owner.

Before the fixes [slime_crowd](../../../tests/test_slime_crowd.gd) failed `live_occupancy`, [meadow_motion](../../../tests/test_meadow_motion.gd) failed `retired_before_turn` and `released_landing`, and [food_index](../../../tests/test_food_index.gd) failed retained-generation and contested bear checks. All passed after the fixes. The seed 301 crowd kept 1,060 accepted / 2,294 blocked / 3,354 sweeps for straight movement and 1,198 / 2,181 / 1,198 for steering. All 48 returned on each route. Rejected moves preserved the row and revision. The later actor could use a retired landing even before dense removal. A replacement retained its own slot after compaction.

`./verify.ps1 slime_crowd slime_physics_lod slime_drivers food_index meadow_motion meadow_clearance slime_claims biome_forest biome_meadow foraging companion_outing meadow_animals meadow_hunt action_motion wildlife_encounters campfire_dinner` passed **16/16**. With `SLIME_REQUIRE_ACTIVITY_NATIVE=1 SLIME_NATIVE_ANIMAL_LANDING=1 SLIME_NATIVE_PICKUP_STEP=0` the alternate `meadow_motion food_index slime_crowd` replay passed **3/3**. These checks leave the script landing and individual ground sweeps selected. Restore the complete prior caller and owner together at a world boundary if a replay regresses.

After D1, [land round one](evidence/food-d1-land1.json) and [land round two](evidence/food-d1-land2.json) repeat W04 with identical identity checks on both arms. Four local items cost 52.83 → 48.15 and 51.47 → 48.66 µs, 48 cost 377.21 → 287.85 and 377.21 → 289.56 µs. The empty case differed by +0.046 and −0.007 µs. At 2,048 remote items, local reads took 53.72 and 57.97 µs versus 15.91 ms for scans. These results compare selection paths after the fix. They do not isolate the cost of the safety checks.

### B · Heat and crop handoff

Before G1, `./verify.ps1 fire_damage fire_form oil_digestion slime_interactions vegetation_contact background_simulation growth_dispatch region_jobs harvest_lod phase_two_inventory survival_journal` passed **11/11** in six launches. This is the same local build and store as D1. [FamilyHeat](../../../scripts/slime_forms/family_heat.gd) collects emitters at priority 101 and resolves body samples. [HeatField](../../../scripts/slime_forms/heat_field.gd) checks the ordered segments. OilReaction owns the reaction timers. [Crops](../../../scripts/slime_forms/survival_crops.gd) owns the dirty plots, deadlines, quotas and yield. The reference runs separate contact and warning reads and reconciles seats against loose order and frozen state. Preserve the reference while testing either provider. The current launch and a fresh world are the switch boundaries.

### B · Heat snapshot

The [heat pass](../../../scripts/slime_forms/family_heat.gd) closes each field after the original scene, family and vegetation emitters. A receiver cannot add to the current field. Contact and warning share one read per resident. Contact keeps the first strongest source. Warning keeps the last nearest sustained flame, including when a stronger spark touches the body. Source exclusions, reach, body extent, hidden receivers, step order and OilReaction timers stay with the original owners.

[HeatField](../../../scripts/slime_forms/heat_field.gd) bounds ordered runs of eight segments, including segment radius, on snapshots of at least 12 sources. It waits for a second use or a combined contact and warning read before building the bounds. This avoids paying setup for a lone player. The 1 mm pad applies only to the coarse boxes. Exact geometry retains gameplay thresholds. Bounding consecutive runs preserves emission order and avoids duplication for long segments. Widely interleaved emitters can still require all exact checks.

[Snapshot checks](../../../tests/test_heat_snapshot.gd) replay 256 segments at 128 positions with seed 2485. They include self exclusions, overlapping ties, an 8 km spark, a radius grazing a block boundary, directional body support and 0/64/2,048 remote sources. Ordered remote blocks leave three local candidates. [Fire damage](../../../tests/test_fire_damage.gd) checks actual hidden resident ignition in the next snapshot and wash priority. A typed-array mismatch in a filtered result was caught by the boundary replay during tuning. The failed timing attempt was discarded and both rounds restarted.

An eager grid of 4 m cells cost about 502 µs versus 409 µs with 48 nearby sources and seven receivers. Delaying the grid still lost with 128 nearby sources. Reopen a grid only if unordered sources defeat the run bounds in a measured scene. The [first block comparison](evidence/heat-r1.json) and [reverse launch](evidence/heat-r2.json) recovered dense costs but added 1.6–1.9 µs at unoccupied spawn. The final pass avoids the redundant body-center read when the player emits no heat and skips a candidate call for a small roster.

The [replay](evidence/heat-callback.gd.txt) includes the previous contact and warning implementations as a test control. Both arms use the same generated scene, snapshot preparation, vegetation, real body, reactions, visual callbacks and teardown. The active arm selects the new snapshot. The control preserves the old loops, with only the unused optional argument and return adapted. Probe cases add the listed local sources, distant sources and receivers at a separate elevation. The residents cases exercise actual colony members with additional distant sources. Trace checks precede timing. Each sample includes building and releasing a fresh field. Each independent launch has a warm block and six ABBA plus six BAAB blocks with separate single-call samples. Raw units are µs. The order columns show B − A median / MAD / B wins in six groups for ABBA then BAAB.

| Workload | [R1 A → B](evidence/heat-final1.json) | R1 ABBA · BAAB | [R2 A → B](evidence/heat-final2.json) | R2 ABBA · BAAB |
| --- | ---: | --- | ---: | --- |
| `generated` | 41.17 → 42.77 | -0.73/2.20/4 · 1.34/0.69/0 | 40.95 → 41.36 | -0.17/0.27/4 · 1.88/1.82/1 |
| `heat-1-0-1` | 49.66 → 48.47 | -1.50/0.93/6 · -1.99/1.70/4 | 50.21 → 48.60 | -2.81/1.74/5 · -1.18/0.38/5 |
| `heat-4-0-7` | 94.84 → 74.60 | -19.60/2.63/6 · -20.44/1.65/6 | 95.09 → 75.81 | -16.05/4.33/6 · -16.41/2.93/6 |
| `heat-12-0-7` | 141.48 → 116.53 | -25.98/6.35/6 · -23.34/2.10/6 | 142.05 → 117.67 | -22.33/0.83/6 · -25.20/2.74/6 |
| `heat-48-0-7` | 349.59 → 271.69 | -67.10/4.31/6 · -82.29/5.57/6 | 341.26 → 272.20 | -64.28/4.94/6 · -70.56/4.31/6 |
| `heat-128-0-1` | 286.91 → 265.88 | -23.45/4.74/6 · -21.95/4.06/6 | 292.46 → 267.76 | -23.93/1.53/6 · -18.39/2.42/6 |
| `heat-128-0-2` | 356.98 → 319.80 | -36.79/4.67/6 · -33.65/4.55/6 | 360.43 → 325.58 | -42.41/1.47/6 · -24.92/8.34/6 |
| `heat-128-0-7` | 751.52 → 601.65 | -151.63/4.78/6 · -150.60/10.65/6 | 754.29 → 604.13 | -148.52/13.30/6 · -146.97/4.34/6 |
| `heat-0-128-0` | 223.71 → 221.12 | -1.63/4.10/3 · -3.74/2.34/4 | 228.13 → 219.69 | -9.48/5.04/5 · -3.41/3.63/5 |
| `heat-4-64-1` | 182.15 → 142.33 | -40.73/1.69/6 · -38.76/1.30/6 | 180.87 → 148.43 | -35.16/4.31/6 · -33.67/2.18/6 |
| `heat-4-64-2` | 224.45 → 151.17 | -72.41/3.51/6 · -72.28/2.41/6 | 225.00 → 151.75 | -73.29/0.79/6 · -68.01/3.69/6 |
| `heat-4-64-7` | 470.88 → 181.97 | -287.97/4.85/6 · -289.88/4.34/6 | 467.81 → 180.65 | -284.92/4.62/6 · -287.24/2.75/6 |
| `heat-4-512-7` | 3127.16 → 794.75 | -2321.44/15.28/6 · -2346.50/22.13/6 | 3132.09 → 791.38 | -2329.47/50.53/6 · -2330.97/19.69/6 |
| `heat-4-512-32` | 12385.28 → 975.06 | -11412.13/31.28/6 · -11411.53/17.84/6 | 12444.00 → 977.44 | -11482.47/29.63/6 · -11407.66/82.31/6 |
| `generated-again` | 41.48 → 41.53 | -1.33/1.97/4 · 0.14/1.49/3 | 41.89 → 43.03 | 0.90/1.75/2 · 0.18/1.21/2 |
| `residents-2-0` | 62.96 → 59.45 | -3.84/1.23/6 · -2.87/3.31/4 | 61.91 → 61.91 | -0.53/2.46/3 · -1.29/0.71/5 |
| `residents-2-64` | 252.00 → 187.99 | -66.42/3.85/6 · -59.60/3.74/6 | 251.60 → 185.89 | -62.70/1.28/6 · -67.96/7.65/6 |
| `residents-2-512` | 1543.75 → 929.69 | -614.63/27.81/6 · -614.02/7.06/6 | 1560.27 → 935.65 | -625.46/21.02/6 · -630.54/17.17/6 |
| `residents-7-0` | 97.97 → 89.44 | -9.41/1.13/6 · -8.51/1.59/6 | 98.81 → 93.43 | -6.93/2.53/6 · -4.76/4.88/5 |
| `residents-7-64` | 528.90 → 239.52 | -290.36/3.66/6 · -286.35/3.44/6 | 535.70 → 242.42 | -295.71/3.37/6 · -286.59/3.49/6 |
| `residents-7-512` | 3502.40 → 1002.96 | -2516.94/29.10/6 · -2482.73/17.19/6 | 3534.81 → 994.29 | -2542.52/5.23/6 · -2528.92/20.17/6 |

For 48 nearby sources and seven additional receivers, A/B P95 and P99 were 396/331 and 507/401 µs in round one, then 423/340 and 578/444 µs. All 24 groups improved. With seven actual residents and 512 additional distant sources the median falls from 3.50–3.53 ms to 0.99–1.00 ms. With no extra sources the two-resident case is near parity in one launch and faster in the other. Seven residents cost 98 → 89 and 99 → 93 µs. The generated scene initially has no residents, four registered emitters and no extra receivers. Its four single-call P50 comparisons were all 42/42 µs. Initial ABBA group deltas were −0.73 and −0.17 µs while BAAB yielded +1.34 and +1.88 µs. Repeats on the same launches show mixed signs, including a +0.90 µs median with 1.75 µs MAD. P99 varies in both directions. Treat the unoccupied case as unresolved below this noise level.

Independent seed 2485 whole-frame checks use the same engine, default local food and unchanged crop path in both arms. A sets `SLIME_ECS_LOCAL_HEAT=0` and B sets it to 1. Both use the common body read and sealed dispatch. The switch isolates separate linear reads versus bounded, combined reads. The original callback comparison above includes the common changes. The 4K spawn uses 600 frames after warmup per launch. The route runs through all ten segments, starting in reverse order. Times below are in ms.

| Run | Arm | Frames | Frame P50/95/99 | Physics P50/95/99 | GPU P50/95/99 | FPS | >12 ms | >16⅔ ms |
| --- | --- | ---: | --- | --- | --- | ---: | ---: | ---: |
| [heat-spawn ABBA](evidence/heat-spawn-abba.json) | A | 1200 | 10.516/11.147/12.441 | 3.872/5.22/7.257 | 9.195/9.486/9.596 | 94.346 | 20 | 0 |
| [heat-spawn ABBA](evidence/heat-spawn-abba.json) | B | 1200 | 10.51/11.104/12.183 | 3.875/5.265/6.212 | 9.191/9.479/9.592 | 94.541 | 15 | 0 |
| [heat-spawn BAAB](evidence/heat-spawn-baab.json) | A | 1200 | 10.525/11.105/12.081 | 3.895/5.431/6.499 | 9.204/9.469/9.639 | 94.445 | 13 | 0 |
| [heat-spawn BAAB](evidence/heat-spawn-baab.json) | B | 1200 | 10.52/11.184/12.129 | 3.877/5.337/6.952 | 9.189/9.47/9.589 | 94.402 | 17 | 0 |
| [heat-route ABBA](evidence/heat-route-abba.json) | A | 9642 | 12.576/15.847/17.863 | 5.026/6.488/7.244 | 11.116/14.173/16.132 | 78.246 | 6111 | 203 |
| [heat-route ABBA](evidence/heat-route-abba.json) | B | 9636 | 12.568/15.853/17.807 | 5.028/6.48/7.159 | 11.101/14.128/16.026 | 78.311 | 6081 | 188 |
| [heat-route BAAB](evidence/heat-route-baab.json) | A | 9645 | 12.554/15.862/17.881 | 5.047/6.506/7.425 | 11.093/14.112/16.127 | 78.278 | 6120 | 203 |
| [heat-route BAAB](evidence/heat-route-baab.json) | B | 9644 | 12.575/15.853/17.743 | 5.037/6.534/7.568 | 11.093/14.117/15.966 | 78.366 | 6110 | 197 |

| Adjacent pairs | Frame P95 | Frame P99 | Physics P95 | Physics P99 |
| --- | --- | --- | --- | --- |
| Spawn | -0.042 / 0.036 / 3 | -0.257 / 0.123 / 3 | 0.037 / 0.117 / 2 | -0.420 / 0.625 / 3 |
| Route | 0.000 / 0.017 / 2 | -0.088 / 0.053 / 4 | -0.002 / 0.006 / 2 | -0.070 / 0.028 / 3 |

Each entry is the median B − A in ms, MAD and count below zero across four adjacent pairs. Route frame P99 is lower in all four pairs, but GPU P99 also fell in both orders. Physics P95 changes sign. In the dry segment the frame P95 delta is +0.105/+0.090 ms with mixed physics P95, +0.385/−0.060 ms. In the grove physics P95 rose 0.090 ms in both orders with a mixed or near-zero effect on the frame tail. The bank and gate improved. There is no repeatable overall frame or physics regression and no attribution of whole-frame speedup. Enable the local snapshot for its lower callback cost with residents and more sources. Set the switch to 0 before starting a new world to replay the separate reads. No bounds survive a step or reload.

### B · Crop notifications

Each seated [pickup](../../../scripts/slime_forms/resources.gd) knows its [plot](../../../scripts/slime_forms/crop_plot.gd). Committed withdrawals and successful in-place thaws mark that plot in its existing change set. A frozen return can cancel a same-step round trip only when the whole original yield is present. The notice never hands out items, advances a timer or emits a reward. [Crops](../../../scripts/slime_forms/survival_crops.gd) clears old bindings before installing any replacements in stable plot order. It checks the resource owner's membership map for the actual yield. A surviving fruit keeps the plot ripe. Only the last detachment starts the whole wait at the garden step. The deadline and sprout queue, rate conversion, presentation and global quota remain independent.

The guard still reads frozen state on seated bodies because the engine permits direct writes to `RigidBody3D.freeze` and deletion. When it fails, it passes the seated set as its own membership list to select only invalid or thawed sockets. The active path has no loose-list comparison or private copy. The fallback compares loose order and reconciles with the loose set as before. Both use the same transfer checks. During an unfinished detachment [checkpoint capture](../../../scripts/slime_forms/survival_snapshot.gd) tests both fixed state and membership before recording a ripe facility.

[The live probe](../../../tests/test_background_simulation.gd) reverses every loose pickup twice with no plot commits. It swaps yields for the same number of stones without manually notifying the plot, checks failed claims, partial and last picks, direct thaw, immediate save after two owner thaws, exactly one new yield, hidden growth and rate changes. Moving a released berry 150 m away still fills the global quota. Consuming it frees one socket. [Regional recovery](../../../tests/test_region_jobs.gd) checks stale generations, unload, restore and returns. In both switch positions `--check-cycles` with `SLIME_ECS_ORDERS=1` passed 32 order cycles and four crop cycles per launch. A first diagnostic launch without the order flag failed the native-order prerequisite and passed its four crop checks.

The first trial used a bound callback per yield and walked individual sockets in script after a thaw. It spent an extra 11–17 µs per harvest in short groups. A [second design](evidence/crop-r1.json) used the native detached-body check and gave both arms constant-time membership. Its callbacks improved but rebuilding all seats cost about 22 µs more including release. The final comparison uses a direct plot reference for B, restores A's original per-item membership checks and records each release immediately after its own arm.

[Callback replay](evidence/crop-callback.gd.txt) starts a generated play world at seed 2485 with 61 plots and 141 loose items. There are 75 occupied sockets after initial maturity. Each arm rebinds the same full roster and checks the roster, counts and pending work after each group. A reconciles loose order. B uses notices. The return case performs an actual withdrawal and frozen return, quota forces global refill, and each cycle consumes one real yield then consumes, explicitly thaws or directly unfreezes the second one. It removes detached items and runs both half-periods through settlement. The unrelated cases move an extra stone through ownership with 2–2,048 extra loose items. Each launch includes warmup, six groups per order, and separate single-call tails. Units are µs. The order columns give paired B − A median / MAD / wins out of six, ABBA then BAAB.

| Workload | [R1 A → B](evidence/crop-final1.json) | R1 ABBA · BAAB | [R2 A → B](evidence/crop-final2.json) | R2 ABBA · BAAB |
| --- | ---: | --- | ---: | --- |
| `idle` | 4.93 → 2.18 | -2.76/0.04/6 · -2.60/0.19/6 | 5.07 → 2.19 | -3.00/0.16/6 · -2.81/0.02/6 |
| `return` | 15.91 → 12.17 | -3.52/0.06/6 · -4.07/0.27/6 | 15.76 → 12.27 | -3.69/0.65/6 · -3.58/0.13/6 |
| `quota` | 40.77 → 36.52 | -3.04/2.19/6 · -5.38/3.58/6 | 38.92 → 35.58 | -2.48/3.21/4 · -3.67/1.19/6 |
| `cycle` | 444.10 → 409.27 | -45.42/34.27/4 · -34.67/27.93/5 | 471.27 → 403.95 | -55.73/21.98/5 · -51.75/20.55/5 |
| `thaw` | 469.07 → 447.90 | -48.52/16.48/6 · -33.27/16.18/4 | 440.23 → 418.27 | -26.32/15.40/4 · -32.10/24.45/6 |
| `raw-thaw` | 457.73 → 414.70 | -48.13/11.88/6 · -37.42/11.28/5 | 464.82 → 419.55 | -30.32/28.10/5 · -38.00/37.20/4 |
| `unrelated-2` | 15.87 → 9.93 | -5.77/0.72/6 · -6.13/0.30/6 | 16.34 → 10.10 | -6.16/0.44/6 · -6.09/0.61/6 |
| `idle-2` | 5.00 → 2.19 | -2.81/0.02/6 · -2.87/0.34/6 | 5.07 → 2.19 | -2.87/0.05/6 · -2.91/0.09/6 |
| `unrelated-64` | 18.90 → 11.01 | -8.05/0.41/6 · -7.54/0.22/6 | 18.71 → 10.95 | -7.65/0.34/6 · -7.83/0.31/6 |
| `idle-64` | 6.13 → 2.18 | -3.94/0.04/6 · -4.02/0.08/6 | 6.25 → 2.19 | -4.07/0.18/6 · -3.97/0.12/6 |
| `unrelated-512` | 43.93 → 18.76 | -24.43/0.61/6 · -24.59/0.49/6 | 45.27 → 18.65 | -25.84/0.43/6 · -25.96/0.97/6 |
| `idle-512` | 14.34 → 2.20 | -12.11/0.24/6 · -12.14/0.22/6 | 14.36 → 2.19 | -12.11/0.13/6 · -12.27/0.17/6 |
| `unrelated-2048` | 130.71 → 45.45 | -80.93/5.73/6 · -86.88/4.88/6 | 124.23 → 45.16 | -78.72/4.21/6 · -79.06/1.39/6 |
| `idle-2048` | 42.30 → 2.19 | -40.18/0.51/6 · -39.91/0.56/6 | 42.84 → 2.22 | -40.63/0.34/6 · -40.70/0.52/6 |

Per launch 392 full setup and release pairs per arm give A/B setup medians of 230/150 then 231/151 µs. Clearing the plot references adds 4 µs to the median isolated teardown of 75 seats in both rounds, 55 → 59 µs. The full setup and release P50/95/99 is 288/358/566 → 213/262/370 then 290/368/558 → 212/287/403 µs. These are disjoint intervals. Ordinary cycle P95 moves 637 → 566 then 583 → 531 µs. P99 is mixed, 737 → 791 then 744 → 593 µs. Idle, unrelated transfers and all three cycle medians improve in both orders and rounds.

[Wheat replay](evidence/crop-distance.gd.txt) extends the regional fixture and holds residency fixed between A and B. The scene is paused while the crop clock advances at 60 Hz. Each run restores the same saved state and rebinds, flushes queued deletions, then times departure, 1,081 crop steps and handback together. A diagnostic trial derived a step count from floating-point deadline subtraction and sometimes took one extra step. Use the saved duration for the step count and check restored remaining work independently. All arms harvest at zero-based step 1,079 with a single yield, 142 loose items, no early wake, no dormant plot and no pending edit. The remote route unloads and resumes exactly once. Restores and departure, settlement and return probes are separate in the raw data. Each order column uses the same median / MAD / wins convention in µs.

| Cycle | [R1 A → B](evidence/crop-distance1.json) | R1 ABBA · BAAB | [R2 A → B](evidence/crop-distance2.json) | R2 ABBA · BAAB |
| --- | ---: | --- | ---: | --- |
| `resident` | 13752.75 → 10654.50 | -3038.25/101.50/6 · -3142.00/219.00/6 | 13688.50 → 10707.00 | -2916.25/277.00/6 · -3084.75/144.25/6 |
| `remote` | 14833.50 → 11629.00 | -3131.75/399.50/6 · -3220.75/280.00/6 | 14636.25 → 11409.50 | -3240.50/210.50/6 · -3257.50/108.50/6 |

All 48 paired groups improve. Remote full-cycle P95/P99 falls from 15.18/15.18 to 12.18/12.97 ms then 15.38/15.61 to 12.02/12.22 ms across 24 post-warm cycles per arm per launch. P99 here is the sample maximum. Remote settlement peaks are mixed, 493 → 577 and 533 → 344 µs. Full world restore plus rebinding medians vary in both directions, 4.50 → 4.59 ms and 4.53 → 4.40 ms in remote runs. These are headless clocks with actual growth and re-creation. They do not measure rendering or change the unload policy.

The candidate passed **19/19** using `./verify.ps1 fire_damage fire_form oil_digestion slime_interactions vegetation_contact background_simulation growth_dispatch region_jobs harvest_lod phase_two_inventory survival_journal heat_snapshot campfire_dinner activity_journey water_combat slime_claims survival_transactions activity_backends food_index`. After adding a real checkpoint rebind test, [the region probe](../../../tests/test_region_jobs.gd) also rejects a pickup's old generation when the node moves to a different plot, takes it through the new generation, and verifies just one commit for the new owner. With both heat and crop switches off, `region_jobs background_simulation heat_snapshot fire_damage` passed **4/4**. With both on and `SLIME_NATIVE_SIMULATION=0 SLIME_NATIVE_PICKUP_STEP=0`, `region_jobs background_simulation food_index` passed **3/3**.

Seed 2485 at 4K uses the same settings as the heat runs, with local heat and food active in all arms. Only `SLIME_ECS_CROP_NOTICES` changes. A selects 0 and B selects 1. The first four spawn pairs all have larger physics P95 on B, so the run is retained alongside two additional reversed starts and a launch-order control. All eight `crop-control` runs use 0 even in the B slots, recorded as `actual_mode`. The control surrounds the third comparison. No data below are discarded. Units are ms.

| Run | Arm | Frames | Frame P50/95/99 | Physics P50/95/99 | GPU P50/95/99 | FPS | >12 ms | >16⅔ ms |
| --- | --- | ---: | --- | --- | --- | ---: | ---: | ---: |
| [crop-spawn ABBA](evidence/crop-spawn-abba.json) | A | 1200 | 10.524/11.269/13.109 | 3.864/5.409/7.151 | 9.173/9.439/9.587 | 94.323 | 30 | 0 |
| [crop-spawn ABBA](evidence/crop-spawn-abba.json) | B | 1200 | 10.5/11.256/13.36 | 3.833/5.842/7.391 | 9.177/9.455/9.57 | 94.237 | 32 | 0 |
| [crop-spawn BAAB](evidence/crop-spawn-baab.json) | A | 1200 | 10.507/11.051/12.032 | 3.908/5.254/6.466 | 9.195/9.449/9.595 | 94.627 | 13 | 0 |
| [crop-spawn BAAB](evidence/crop-spawn-baab.json) | B | 1200 | 10.519/11.084/12.442 | 3.867/5.365/6.317 | 9.186/9.447/9.579 | 94.53 | 16 | 0 |
| [crop-route ABBA](evidence/crop-route-abba.json) | A | 9706 | 12.529/15.89/17.741 | 5.026/6.535/7.492 | 11.034/14.128/16.026 | 78.415 | 6108 | 197 |
| [crop-route ABBA](evidence/crop-route-abba.json) | B | 9628 | 12.587/15.868/17.764 | 5.028/6.518/7.684 | 11.073/14.163/16.099 | 78.162 | 6105 | 203 |
| [crop-route BAAB](evidence/crop-route-baab.json) | A | 9617 | 12.601/15.969/17.962 | 5.127/6.845/7.998 | 11.077/14.231/16.15 | 77.896 | 6193 | 226 |
| [crop-route BAAB](evidence/crop-route-baab.json) | B | 9629 | 12.54/15.917/17.898 | 5.099/6.734/7.824 | 11.043/14.185/16.164 | 78.16 | 6068 | 221 |
| [crop-repeat-spawn ABBA](evidence/crop-repeat-spawn-abba.json) | A | 1200 | 10.527/11.234/12.493 | 3.915/5.608/6.763 | 9.194/9.517/9.625 | 94.21 | 23 | 0 |
| [crop-repeat-spawn ABBA](evidence/crop-repeat-spawn-abba.json) | B | 1200 | 10.557/11.584/13.312 | 3.852/6.009/7.741 | 9.193/9.501/9.608 | 93.706 | 38 | 1 |
| [crop-repeat-spawn BAAB](evidence/crop-repeat-spawn-baab.json) | A | 1200 | 10.544/11.205/12.746 | 3.923/5.455/7.054 | 9.203/9.473/9.603 | 94.185 | 25 | 0 |
| [crop-repeat-spawn BAAB](evidence/crop-repeat-spawn-baab.json) | B | 1200 | 10.523/11.096/12.238 | 3.845/5.248/6.821 | 9.193/9.486/9.609 | 94.496 | 17 | 0 |
| [crop-third-spawn ABBA](evidence/crop-third-spawn-abba.json) | A | 1200 | 10.531/11.219/12.186 | 3.874/5.361/6.96 | 9.197/9.48/9.583 | 94.395 | 17 | 0 |
| [crop-third-spawn ABBA](evidence/crop-third-spawn-abba.json) | B | 1200 | 10.526/11.048/12.66 | 3.853/5.329/6.869 | 9.181/9.452/9.621 | 94.551 | 21 | 0 |
| [crop-third-spawn BAAB](evidence/crop-third-spawn-baab.json) | A | 1200 | 10.53/11.168/12.814 | 3.881/5.499/7.006 | 9.19/9.447/9.58 | 94.276 | 25 | 0 |
| [crop-third-spawn BAAB](evidence/crop-third-spawn-baab.json) | B | 1200 | 10.54/11.072/12.106 | 3.909/5.287/6.341 | 9.198/9.483/9.621 | 94.459 | 13 | 0 |
| [crop-control-spawn ABBA](evidence/crop-control-spawn-abba.json) | A | 1200 | 10.552/11.079/12.513 | 3.887/5.317/6.888 | 9.198/9.474/9.6 | 94.282 | 20 | 0 |
| [crop-control-spawn ABBA](evidence/crop-control-spawn-abba.json) | B | 1200 | 10.528/11.397/12.793 | 4.176/5.649/7.131 | 9.184/9.481/9.604 | 94.161 | 27 | 0 |
| [crop-control-spawn BAAB](evidence/crop-control-spawn-baab.json) | A | 1200 | 10.535/10.965/11.755 | 3.871/5.346/6.72 | 9.199/9.468/9.626 | 94.571 | 6 | 0 |
| [crop-control-spawn BAAB](evidence/crop-control-spawn-baab.json) | B | 1200 | 10.515/11.225/12.773 | 3.873/5.674/7.081 | 9.199/9.459/9.596 | 94.252 | 22 | 1 |

| Adjacent pairs | Frame P95 | Frame P99 | Physics P95 | Physics P99 |
| --- | --- | --- | --- | --- |
| Spawn I | 0.032 / 0.102 / 1 | 0.410 / 0.364 / 1 | 0.251 / 0.140 / 0 | 0.013 / 0.162 / 2 |
| Route | -0.021 / 0.082 / 2 | 0.002 / 0.047 / 2 | -0.060 / 0.042 / 4 | 0.192 / 0.141 / 1 |
| Spawn II | -0.037 / 0.071 / 2 | 0.119 / 0.628 / 2 | 0.065 / 0.272 / 2 | 0.593 / 0.384 / 1 |
| Spawn III | -0.096 / 0.048 / 4 | -0.035 / 0.509 / 2 | -0.113 / 0.234 / 2 | -0.091 / 0.137 / 2 |
| Control 0 vs 0 | 0.263 / 0.207 / 0 | 0.483 / 0.369 / 1 | 0.332 / 0.439 / 2 | 0.243 / 0.490 / 2 |

Each entry gives the median B − A in ms, MAD and number lower in four pairs. Across the 12 real spawn pairs frame P95/P99 deltas are −0.048/+0.190 ms (MAD 0.084/0.523). Physics P95/P99 are +0.111/+0.046 ms (MAD 0.236/0.248). The first physics P95 delta of +0.251 ms does not hold after reversing and restarting. The equal-mode control alone spans −0.204 to +0.861 ms. The full route has lower physics P95 in all four pairs. Its P99 is mixed across orders, including the +0.411 and −0.758 ms steps in BAAB. There is no reproducible whole-frame change beyond launch scatter. Leave the game settings, time step and performance limits unchanged. Enable notifications on the strength of complete growth cycles and ownership checks. For rollback, set the flag to 0 before launch. A new garden builds from live or restored yields and carries no seat references from the old world.

`tools/performance.py ai --check` on the default combination passed against the original budget (run `20261230-053456-589345-ai-1`, AI-owned nodes mean 1.453 ms, physics mean 4.980 ms and P95 5.993 ms). No baseline write.

After enabling both paths, `./verify.ps1 heat_snapshot fire_damage background_simulation growth_dispatch region_jobs harvest_lod phase_two_inventory vegetation_contact` passed **8/8**, including the new cross-plot rebind check.

### C · Actor phase and delivery clocks

Stage B's final `./verify.ps1 -Quick -Spec evolve-slime-ecs-v4` passed (strict, two current scenes, zero localization errors and 228 Python tests with four skips). On the same dirty tree, engine and store, [Runtime](../../../scripts/activity/runtime.gd) selects a phase at registration. [ActorLOD](../../../scripts/ai/actor_lod.gd) requests work at the action point. The default ECS row provides the phase. The scheduler alone owns pose elapsed time and actual decision tick. Repeating a request never commits delivery. A denied phase query uses the original inputs locally, while a denied optional clock query hands back the surviving values once.

- With `SLIME_REQUIRE_ACTIVITY_STEPS=1`, `./verify.ps1 native_ecs actor_lod meadow_motion biome_lake activity_runtime world_object` passed **6/6**. With the same requirement and `SLIME_ECS_ACTOR_CLOCKS=1`, `native_ecs actor_lod meadow_motion biome_lake` passed **4/4**. The script fallback with `SLIME_NATIVE_ACTOR_LOD=0 SLIME_ECS_ACTOR_CLOCKS=0` passed `actor_lod meadow_motion activity_runtime` **3/3**.
- [Scheduler tests](../../../tests/test_actor_lod.gd) exercise 24/24.01 m, camera-only proximity, offscreen idle and gaps, a second request before delivery, forced and skipped decisions, 360 mixed deltas and repeated ticks, row swap, live rates, denied write after begin, retirement and re-entry. [The native check-only replay](evidence/clock-pair.ps1.txt) passed register, final and reverse using `-Native -CheckOnly` in a temporary directory. Registration exercises 0/2/7/56 actors, exit, fresh handles on re-entry and release. Both fixed 60 Hz orders compare 1,792 ticks per case for 2, 7, 56, distant, interrupted mixed and empty groups. State, decisions, pose deltas, targets, transforms and random progress match.
- Keep dual clocks off. [The isolated final layout](performance-investigation.md#三项决定与剩余风险) still added 0.53–2.66 µs per step for two actors and 3.09–8.68 µs for seven, with only 9/48 and 4/48 wins. These earlier timings only support retaining the rejection. Reopen if one native call can also consume the real decision and pose without per-member clock traffic or if a materially changed workload shows that clock delivery itself dominates. Recheck callers if the store changes.

### C · Meadow action handoff

[Group dispatch](../../../scripts/ai/meadow_animal.gd) is called by the [home foragers](../../../scripts/slime_forms/foraging.gd) and [valley wildlife](../../../scripts/pcg/valley_wildlife.gd). Entry is the default near and ECS phase path on the existing store, with ActorLOD delivery and script landing. Direct threats precede the ordered one-hop warning pass. Decisions, movement and publication run in turn order. The script occupancy check reads live positions. [The native landing experiment](../../../engine/modules/slime_jolt/slime_simulation.cpp) already has a second implementation of that same predicate.

With native simulation and activity steps required, `./verify.ps1 meadow_motion meadow_animals meadow_hunt wildlife wildlife_encounters shared_perception foraging biome_meadow actor_lod activity_runtime` passed **10/10** before C2. [Four additional interruption checks](../../../tests/test_meadow_motion.gd) then failed on repeated delivery from a brain update, detachment with immediate re-entry of the same node, a parent transform change after sensing, and movement from an old action after reattachment. The corrected turn guard passes all four.

[First paired round](evidence/meadow-turn-v3a1.json) and [reverse](evidence/meadow-turn-v3a2.json) retained the script occupancy check. Both orders matched across eight workloads. For seven near actors the first implementation added 3.30–7.93 µs per step and won just one of 24 groups. At distance it added 1.59–7.95 µs per step. This is a reason to reduce per-member crossings at the action point. Keep the whole native landing experiment off. Compare the shared occupancy predicate separately before considering it for a default.

### C · Meadow action integration

[Group dispatch](../../../scripts/ai/meadow_animal.gd) fixes the roster at sensing, invalidates pending work on exit, filters replacement and retired participants and rechecks liveness after a brain callback. A nested group call during delivery cannot advance the roster a second time. The actor converts the player center through the current parent at its turn. Publication keeps the latest visible occupant's position. Warnings only use direct sensing. Selection, urgent interruption, RNG, pose, physics checks and landing stay with the existing writers.

Same engine `c5d15e12a9e8337bfedfde631fedd5eabf9ecaa3e86cc6bc6aea0a46e09cb028`, seed 2485, 60 Hz. [Control reconstruction](evidence/meadow-turn-control.py.txt) at this handoff gives `baseline()` 41fd74d82d7b. B is b504147e99ce. For the [paired script](evidence/meadow-turn.gd.txt), put the control in a scratch sibling `candidate.gd` with the probe as `replay.gd`. Use `--headless --fixed-fps 60 --script <replay.gd> --` with `--check` separately for parity, then standard and `--reverse` for timing. Require native steps. Keep dual clocks and native landing off. No state comparison or counter instrumentation inside timings.

Checks match after each of 1,792 steps per case. The near pair and single seven-member pack made 3,584 and 12,544 deliveries, eight packs 100,352. Far and absent-player groups each made 1,993. Mixed includes changing parents, failed placement and absence. Boundary crosses 24 and 65 m. Compare transforms, action, next destination, RNG, visibility, phase, level, decision and pose delivery. Cost in µs per full step, two warm groups excluded, 12 × 128 steps per arm per launch. Each order shows median paired B−A / MAD / wins out of six.

The [final script](../../../scripts/ai/meadow_animal.gd) uses the typed steering query, commits a retained occupant in its own turn and rereads a replacement on the exceptional path. It keeps script occupancy. [Uninstrumented costs](evidence/meadow-turn-script1.json) and [reverse](evidence/meadow-turn-script2.json).

| Members | First A → B | ABBA · BAAB | Reverse A → B | ABBA · BAAB |
| --- | ---: | --- | ---: | --- |
| `pair` | 92.93 → 92.98 | -0.05/0.46/3 · 1.01/0.91/2 | 92.81 → 94.84 | 2.69/0.45/0 · 0.45/0.59/2 |
| `single` | 320.48 → 322.69 | 2.97/2.34/0 · -0.40/1.71/4 | 324.02 → 326.15 | 2.92/2.69/1 · 0.59/3.11/2 |
| `dense` | 2680.98 → 2677.45 | -7.34/9.87/4 · -2.64/23.63/4 | 2692.99 → 2684.05 | -8.38/24.76/3 · 6.37/8.15/2 |
| `far` | 175.87 → 176.03 | -0.30/1.25/4 · 0.25/0.98/3 | 181.75 → 185.45 | 0.27/1.41/3 · 2.65/6.02/2 |
| `mixed` | 240.28 → 244.27 | 3.68/2.57/2 · 0.09/2.46/3 | 244.78 → 242.85 | 3.90/4.07/2 · -1.79/2.82/4 |
| `boundary` | 251.64 → 253.38 | -1.18/5.45/3 · 4.80/8.43/2 | 249.08 → 253.38 | 3.69/3.72/2 · 1.59/3.48/1 |
| `quiet` | 177.23 → 178.08 | -0.24/2.85/3 · -0.30/0.71/3 | 178.07 → 180.28 | 2.96/2.59/2 · 3.47/3.47/2 |
| `empty` | 0.85 → 0.57 | -0.23/0.05/6 · -0.27/0.03/6 | 0.85 → 0.56 | -0.28/0.01/6 · -0.30/0.11/6 |

[Counts](evidence/meadow-script-crossings.json) use an untimed instrumented check. Both versions agree on path, decision, tree, landing, position visit and steering counts. The rejected phase fallback stays at zero. Two and seven near actors use 3,584 and 12,544 immediate deliveries with zero phase calls. Seven far actors use 12,544 stored phase calls. Mixed uses 6,062 immediate and 6,482 stored. Occupancy visits 2,506 positions for the pair and 38,162 for seven. No extra synchronous native occupancy call.

[Lifecycle](evidence/meadow-life.gd.txt) includes recipe lookup, real poses and brains, registration, leaving, reattaching and freeing. At each boundary outside the clocks check scheduler count and old generation invalidation. [Forward](evidence/meadow-life-script1.json) and [reverse](evidence/meadow-life-script2.json) include switching peaks. Same units and order notation.

| Members | First A → B | ABBA · BAAB | Reverse A → B | ABBA · BAAB |
| --- | ---: | --- | ---: | --- |
| `all_0` | 640.50 → 628.25 | -14.25/17.75/5 · 25.25/21.50/1 | 635.50 → 626.00 | -2.50/9.00/4 · -7.50/12.50/4 |
| `all_2` | 1532.25 → 1570.75 | -37.75/36.25/4 · 31.75/129.25/3 | 1509.50 → 1520.50 | -7.25/80.50/3 · -6.00/109.00/3 |
| `all_7` | 3509.25 → 3611.75 | 44.00/117.00/2 · 161.00/237.75/3 | 3645.75 → 3643.75 | -66.50/106.00/3 · 18.50/183.50/2 |
| `all_56` | 24660.75 → 24667.75 | 422.50/280.50/1 · 54.75/377.75/3 | 26095.75 → 26427.75 | 498.50/291.00/2 · 105.75/585.50/1 |

The smaller trial put some two-member deliveries and dense lifetime cycles behind A. [Long turn](evidence/meadow-turn-long1.json), [reverse](evidence/meadow-turn-long2.json), [long lifetime](evidence/meadow-life-long1.json) and [reverse](evidence/meadow-life-long2.json) repeat the listed cases with `ROUNDS = 48`, 24 groups per order. At 6,400 checked steps, pair and pack P99 were 232 → 227 / 213 → 209 and 656 → 639 / 629 → 580 µs. Quiet P99 was 446 → 452 / 439 → 460 µs, P95 304 → 307 / 305 → 302. Median differences remained inside the order spread or changed sign on reversal. Treat as parity with measurable guard work.

| Members | First A → B | ABBA · BAAB | Reverse A → B | ABBA · BAAB |
| --- | ---: | --- | ---: | --- |
| `pair` | 97.04 → 97.89 | 0.14/1.47/12 · 2.73/1.78/5 | 96.81 → 96.52 | -0.27/1.77/14 · 0.02/1.29/11 |
| `single` | 335.10 → 334.63 | 3.17/3.60/8 · -0.83/5.18/13 | 330.11 → 331.14 | 0.19/2.18/11 · 0.61/3.76/11 |
| `boundary` | 265.31 → 264.06 | -0.83/4.74/13 · 1.71/4.02/8 | 264.03 → 265.42 | 2.50/4.65/9 · 1.25/4.42/10 |
| `quiet` | 196.15 → 194.00 | -2.29/3.49/16 · 2.76/4.31/7 | 192.47 → 193.39 | 0.46/2.84/9 · 0.30/3.22/12 |
| `all_0` | 640.50 → 643.25 | 6.50/31.25/8 · 3.00/17.75/9 | 648.50 → 639.50 | -14.50/34.50/12 · -4.25/6.75/16 |
| `all_2` | 1572.50 → 1554.50 | -39.25/53.75/16 · -25.50/76.50/14 | 1532.00 → 1530.00 | -1.00/75.75/12 · -5.00/87.00/13 |
| `all_7` | 3503.25 → 3483.00 | -20.50/161.75/12 · 6.50/128.75/12 | 3486.50 → 3499.75 | 44.00/104.50/10 · 15.00/160.25/11 |
| `all_56` | 24538.25 → 24602.75 | -67.75/473.50/15 · 163.75/415.75/10 | 24862.00 → 24661.25 | -368.00/534.25/17 · -358.50/513.50/18 |

[Real callback probe](evidence/meadow-turn-fixed.gd.txt) loads the selected action script before instantiation and checks phase ownership. Use `SLIME_TEST_MEADOW_ARM=A` or `B` and `SLIME_TEST_MEADOW_FILE` pointing to the control or active script. Each launch warms 90 steps, then measures 96 blocks × 16 steps, 11 members, one or two near. All eight launches give identical block hashes for positions, actions, RNG, levels, delivery ticks, decision counts and pose timing. Differences use 96 block means. The home callback includes the colony.

| Order | Owner | A mean/P50/P95/P99 | B mean/P50/P95/P99 | B−A/MAD/wins |
| --- | --- | --- | --- | --- |
| [ABBA](evidence/meadow-script-fixed-abba.json) | Home | 387.45/376/533/629 | 391.06/378/545/681 | 2.30/8.63/40 |
| [ABBA](evidence/meadow-script-fixed-abba.json) | Valley | 287.51/283/347/433 | 289.83/284/351/456 | 2.28/6.28/37 |
| [BAAB](evidence/meadow-script-fixed-baab.json) | Home | 391.09/377/550/663 | 388.85/377/536/652 | -1.22/8.41/53 |
| [BAAB](evidence/meadow-script-fixed-baab.json) | Valley | 288.51/282/350/460 | 288.71/284/346/437 | -0.30/5.34/49 |

The 4K tests reuse `_use_meadow()` in a temporary subclass before `super._initialize()` in [spawn](../../../tests/test_mainland_play.gd) and [route](../../../tools/profile_activity_route.gd). Run `--real --seed=2485 --timed-steps` plus `--profile-spawn` at spawn. Mean quantiles per arm across two launches in ms.

| Run | Arm | Frames | Frame P50/95/99 | Physics P50/95/99 | GPU P50/95/99 | FPS | >12 ms | >16⅔ ms |
| --- | --- | ---: | --- | --- | --- | ---: | ---: | ---: |
| [meadow-script-spawn ABBA](evidence/meadow-script-spawn-abba.json) | A | 1200 | 10.509/10.996/12.096 | 3.845/5.265/6.709 | 9.185/9.459/9.563 | 94.725 | 14 | 0 |
| [meadow-script-spawn ABBA](evidence/meadow-script-spawn-abba.json) | B | 1200 | 10.514/11.066/12.273 | 3.813/5.137/6.323 | 9.188/9.488/9.588 | 94.614 | 17 | 0 |
| [meadow-script-spawn BAAB](evidence/meadow-script-spawn-baab.json) | A | 1200 | 10.533/11.059/12.731 | 3.857/5.227/6.998 | 9.189/9.489/9.617 | 94.355 | 24 | 0 |
| [meadow-script-spawn BAAB](evidence/meadow-script-spawn-baab.json) | B | 1200 | 10.529/11.008/11.946 | 3.928/5.273/6.54 | 9.19/9.482/9.59 | 94.629 | 12 | 0 |
| [meadow-script-route ABBA](evidence/meadow-script-route-abba.json) | A | 9631 | 12.607/15.846/17.821 | 5.064/6.588/7.556 | 11.119/14.093/16.059 | 78.226 | 6171 | 193 |
| [meadow-script-route ABBA](evidence/meadow-script-route-abba.json) | B | 9627 | 12.563/16/18.008 | 5.062/6.491/7.27 | 11.072/14.283/16.295 | 78.071 | 6140 | 231 |
| [meadow-script-route BAAB](evidence/meadow-script-route-baab.json) | A | 9648 | 12.56/15.858/17.724 | 5.117/6.652/7.611 | 11.018/14.122/16.069 | 78.175 | 6104 | 204 |
| [meadow-script-route BAAB](evidence/meadow-script-route-baab.json) | B | 9652 | 12.576/15.86/17.796 | 5.031/6.544/7.528 | 11.096/14.092/16.008 | 78.255 | 6131 | 200 |
| [meadow-script-repeat-route ABBA](evidence/meadow-script-repeat-route-abba.json) | A | 9654 | 12.585/15.914/17.859 | 5.071/6.542/7.556 | 11.089/14.147/16.117 | 78.105 | 6160 | 211 |
| [meadow-script-repeat-route ABBA](evidence/meadow-script-repeat-route-abba.json) | B | 9638 | 12.613/15.864/17.937 | 5.06/6.538/7.577 | 11.096/14.126/16.241 | 78.159 | 6138 | 207 |
| [meadow-script-repeat-route BAAB](evidence/meadow-script-repeat-route-baab.json) | A | 9649 | 12.574/15.92/17.81 | 5.069/6.534/7.496 | 11.08/14.189/16.042 | 78.051 | 6166 | 210 |
| [meadow-script-repeat-route BAAB](evidence/meadow-script-repeat-route-baab.json) | B | 9648 | 12.54/15.833/17.799 | 5.03/6.484/7.287 | 11.068/14.108/16.089 | 78.362 | 6110 | 191 |

| Comparison | Frame P95 | Frame P99 | Physics P95 | Physics P99 |
| --- | --- | --- | --- | --- |
| Spawn | 0.005 / 0.056 / 2 | -0.140 / 0.317 / 3 | -0.048 / 0.080 / 2 | -0.458 / 0.628 / 3 |
| Route | 0.079 / 0.076 / 1 | 0.109 / 0.060 / 0 | -0.108 / 0.049 / 3 | -0.084 / 0.098 / 2 |
| Route repeat | -0.087 / 0.048 / 3 | -0.001 / 0.018 / 2 | -0.004 / 0.031 / 2 | -0.154 / 0.219 / 2 |

Each cell uses the adjacent pairs' median B−A / MAD / B wins out of four. The first route P99 increase warranted a repeat. The first ABBA frame P95 change of +0.154 ms coincided with GPU +0.190 ms. Across eight route pairs the frame P95 and P99 differences were +0.002/0.088/4 and +0.049/0.068/2, physics −0.057/0.063/5 and −0.084/0.171/4. The repeat changed signs. Treat as parity.

**Rejected occupancy switch.** An isolated prototype exposed the existing native landing predicate to script while leaving the other landing checks alone. Engine `cfa38f6516793ec1b5a038deba7685439afa7ef9cac9012f0eb420308691e044`, seed 2485. [Calls](evidence/meadow-crossings.json) matched across all workloads. The seven-member path exchanged 38,162 script iterations for 5,475 native calls. [Guard held fixed](evidence/meadow-turn-occupancy1.json) and [reverse](evidence/meadow-turn-occupancy2.json) cut the seven-member median from 326.41 → 316.81 and 323.70 → 319.31 µs. [Together](evidence/meadow-turn-share1.json) and [reverse](evidence/meadow-turn-share2.json) show near parity against the original. [Long](evidence/meadow-turn-tail1.json) and [reverse](evidence/meadow-turn-tail2.json) did not repeat the initial mixed P99 increase. [Lifetime](evidence/meadow-life-cycle1.json), [reverse](evidence/meadow-life-cycle2.json), [real callbacks](evidence/meadow-fixed-abba.json) and [reverse](evidence/meadow-fixed-baab.json) showed no consistent whole-cycle gain.

[Spawn](evidence/meadow-spawn-abba.json), [reverse](evidence/meadow-spawn-baab.json), [repeat](evidence/meadow-repeat-spawn-abba.json) and [repeat reverse](evidence/meadow-repeat-spawn-baab.json) raised a BAAB physics tail concern. [Route](evidence/meadow-route-abba.json) and [reverse](evidence/meadow-route-baab.json) did not settle it. Holding the same guard fixed and toggling just occupancy in the normal launcher, [ABBA](evidence/meadow-occupancy-spawn-abba.json) and [BAAB](evidence/meadow-occupancy-spawn-baab.json) showed +0.423/0.266/0 ms frame P95 and +0.430/0.079/0 ms physics P95 across four pairs. The binding, switch and script branch were removed. Revisit only if occupied-space work grows measurably or a different implementation avoids the extra crossing. No whole-frame speedup claim.

With native steps and simulation required, the ten handoff tests plus `activity_backends physics_batch ground_motion` passed **13/13**. Combined native landing opt-in passed `meadow_motion actor_lod` **2/2**. With both native simulation and actor LOD off, those plus `activity_runtime wildlife_encounters` passed **4/4**. Native clock registration and both replay orders passed again. `tools/performance.py ai --check` passed at 1.397 ms mean owner, 4.918 ms mean physics and 5.994 ms physics P95. No budget change.

### C · Forest and wetland wake

Before the change, native_ecs, biome_forest and biome_wetland passed on both entry paths. New [cross-block](../../../tests/test_native_ecs.gd#L70) and [moving forest](../../../tests/test_biome_forest.gd#L135) cases failed on the opt-in path. The native filter had compared forest-local positions with a world player center. [The query](../../../engine/modules/slime_jolt/slime_ecs.cpp) now reads the direct actor’s world position and keeps the [wetland child position](../../../tests/test_biome_wetland.gd) in encounter space. At the exact boundary, with live visibility, reordered membership or a stale generation, dispatch the ordered loop. Active wetland encounters still check temperature at their turns. Coating, washing and load updates stay outside the skip.

Engine `25997d602faa0c4ab434c7dbc693560a85ae64096fb99fef6995960ef8e1a924`. With native steps required, `./verify.ps1 native_ecs actor_lod activity_runtime world_object biome_entry biome_forest biome_wetland biome_lake meadow_motion meadow_animals` passed **10/10** by default and **10/10** with `SLIME_ECS_ANIMAL_RANGES=1`. [Regional replay](evidence/regional-pair.gd.txt) with `--headless --fixed-fps 60`, `--ranges-only --check --terrain-seed=N`, plus `--empty-forest` on 4 and `--reverse` on second launch. Both arms use the same registration and order. At each site, compare after each pair of steps for 128 groups, including actions, transforms, timing, held objects, contacts, washing and load. Wetland sites include far, duck, mud, frog and beaver. Terrain 77 emitted the same [shore pine placement warning](../../../scripts/pcg/valley_cover.gd#L446) in both orders. Saved explicitly with the check, no generator or threshold change.

| Terrain | Forest / wetland | Forest sites | Verified |
| --- | --- | --- | --- |
| 2485 | 4 / 29 | far, wild_boar, brown_bear | [First](evidence/forest-wetland-check-2485-f.json) · [reverse](evidence/forest-wetland-check-2485-r.json) |
| 76 | 1 / 27 | far, brown_bear | [First](evidence/forest-wetland-check-76-f.json) · [reverse](evidence/forest-wetland-check-76-r.json) |
| 4 | 0 / 27 | far | [First](evidence/forest-wetland-check-4-f.json) · [reverse](evidence/forest-wetland-check-4-r.json) |
| 5 | 2 / 25 | far, red_squirrel, wild_boar | [First](evidence/forest-wetland-check-5-f.json) · [reverse](evidence/forest-wetland-check-5-r.json) |
| 6 | 1 / 29 | far, red_squirrel | [First](evidence/forest-wetland-check-6-f.json) · [reverse](evidence/forest-wetland-check-6-r.json) |
| 77 | 2 / 26 | far, root_sprite | [First](evidence/forest-wetland-check-77-f.json) · [reverse](evidence/forest-wetland-check-77-r.json) |

[First round](evidence/forest-wetland-run-2485-f.json) and [reverse](evidence/forest-wetland-run-2485-r.json) omit `--check` for timing. Same build and terrain, 256 steps per arm, 8 groups per order, median B−A / MAD / wins in µs per step. Block timings cannot give individual step tails.

| Group / site | First ABBA · BAAB | Reverse ABBA · BAAB |
| --- | --- | --- |
| wet / far | -6.209/0.037/8 · -6.26/0.145/8 | -6.434/0.283/8 · -6.217/0.072/8 |
| wet / mallard | 0.098/1.248/4 · -0.545/1.254/6 | 0.422/0.82/2 · 0.027/1.094/4 |
| wet / mud_creature | -0.463/1.516/5 · -0.469/0.859/5 | 0.355/0.697/3 · 0.117/2.188/4 |
| wet / frog | 1.768/1.898/3 · 0.762/0.961/3 | -0.201/1.219/4 · -0.34/2.266/4 |
| wet / beaver | -0.939/0.83/7 · 1.908/2.195/3 | 0.529/1.055/3 · 0.125/0.891/4 |
| forest / far | -4.002/0.131/8 · -3.998/0.082/8 | -3.959/0.064/8 · -3.965/0.041/8 |
| forest / wild_boar | 0.322/1.143/3 · 0.025/0.279/4 | -0.189/0.762/5 · -0.039/0.088/7 |
| forest / brown_bear | -0.404/0.615/5 · 0.686/1.098/2 | -0.105/0.352/4 · 0.467/1.059/3 |

Keep the ordered loops. The local far skip helps, with mixed active costs. [Prior clean registration and six-seed measurements](performance-investigation.md#区域与湖区) apply only to that earlier build. A larger sustained population or material measured far callback load would justify fresh lifecycle, six-seed costs, real callbacks and 4K tests for adoption. Exclude the older contaminated whole-frame samples. No shared-sleep credit in active coverage.

### C · Lake sensing and pose validation

The W04 food source changed the measured callback. [Current isolated replay](evidence/lake-geometry.gd.txt) holds native koi and indexed food fixed. Both sides register every animal into the same world and require the current rig, binding, entity and region. Compare one sensor at a time with the same native pose checks. For `--views-only`, leave sensors off, register both with the same path and then switch just pose validation from script to native. Its registration row is A/A. Seed 2485, same build as [wake](#c--forest-and-wetland-wake), `--headless --fixed-fps 60`. Empty, two swans, two turtles, one jellyfish, three koi and a mixed 11-member group. Check 192 steps per mode before timing. Compare positions, clocks, phase, actions, events, rider, cooldown, elapsed time, locks and rig transforms. Fail on a different registration count.

With native steps required, default `biome_lake native_ecs food_index` passed **3/3** and `biome_lake` passed for each sensor and separately for `SLIME_ECS_LAKE_VIEWS=0`. [Geometry](../../../tests/test_biome_lake.gd#L90) checks first tie, deck competition, submerged reach, multi-target fallback, cross-region and retired handles. [View tests](../../../tests/test_biome_lake.gd#L215) refuse an obsolete pose while advancing the action and refresh the current state once restored.

- `SLIME_ECS_LAKE_SENSOR=swan` · [check](evidence/lake-geometry-swan-c.json) · [first](evidence/lake-geometry-swan-f.json) · [reverse](evidence/lake-geometry-swan-r.json)
- `SLIME_ECS_LAKE_SENSOR=pond_turtle` · [check](evidence/lake-geometry-pond_turtle-c.json) · [first](evidence/lake-geometry-pond_turtle-f.json) · [reverse](evidence/lake-geometry-pond_turtle-r.json)
- `SLIME_ECS_LAKE_SENSOR=crystal_jellyfish` · [check](evidence/lake-geometry-crystal_jellyfish-c.json) · [first](evidence/lake-geometry-crystal_jellyfish-f.json) · [reverse](evidence/lake-geometry-crystal_jellyfish-r.json)
- Pose only · [check](evidence/lake-geometry-views-c.json) · [first](evidence/lake-geometry-views-f.json) · [reverse](evidence/lake-geometry-views-r.json)

Two warm groups, eight measured per order and launch. 192 register/release cycles or full physics callbacks per side per group. A and B show the median of four order medians. The last columns give paired median B−A / MAD / wins. µs per cycle or step. The raw pairs include all groups and far sites. Block sums do not give individual frame quantiles.

| Switch | Workload | A → B | First ABBA · BAAB | Reverse ABBA · BAAB |
| --- | --- | ---: | --- | --- |
| swan | swan registration | 12.80 → 15.50 | 2.91/0.28/0 · 2.77/0.16/0 | 2.44/0.37/0 · 2.80/0.16/0 |
| swan | swan near | 22.27 → 23.62 | 0.07/1.11/4 · 1.71/1.56/3 | 0.73/1.03/3 · 2.71/1.57/1 |
| swan | mixed near | 124.62 → 125.97 | -0.87/4.85/5 · 1.00/1.53/3 | 0.65/2.47/3 · 2.26/0.98/1 |
| pond_turtle | pond_turtle registration | 12.95 → 15.69 | 2.78/0.69/0 · 2.83/1.19/0 | 3.29/0.95/0 · 2.78/0.14/0 |
| pond_turtle | pond_turtle near | 29.72 → 29.79 | -0.66/1.57/5 · 0.10/0.78/3 | 0.14/1.00/4 · -0.49/0.82/4 |
| pond_turtle | mixed near | 124.42 → 126.41 | 3.18/3.43/2 · 1.33/1.86/2 | 0.34/3.03/4 · 0.45/3.19/4 |
| crystal_jellyfish | crystal_jellyfish registration | 8.44 → 10.24 | 1.84/0.46/0 · 1.84/0.19/0 | 1.44/0.14/0 · 1.81/0.17/0 |
| crystal_jellyfish | crystal_jellyfish near | 36.67 → 36.35 | 0.56/1.11/3 · -1.05/1.04/6 | 0.61/0.59/3 · 0.25/0.22/1 |
| crystal_jellyfish | mixed near | 124.16 → 123.92 | 0.77/2.52/4 · 2.09/1.72/3 | -1.93/3.50/5 · -1.86/1.28/6 |
| views | swan near | 23.34 → 22.28 | -1.65/0.78/6 · -1.25/0.89/7 | -0.75/1.08/6 · -1.29/1.08/6 |
| views | pond_turtle near | 30.95 → 29.47 | -2.21/0.91/7 · -0.41/0.47/6 | -3.58/0.61/7 · -2.69/1.12/7 |
| views | crystal_jellyfish near | 37.45 → 36.40 | -1.02/0.49/8 · -0.89/1.68/5 | -0.53/1.34/5 · -1.73/0.92/7 |
| views | koi near | 19.52 → 17.77 | -1.64/1.02/7 · -1.85/1.32/8 | -2.43/0.24/8 · -1.57/0.47/7 |
| views | mixed registration | 79.51 → 80.39 | -0.59/1.22/5 · -0.81/0.60/7 | 0.25/2.02/4 · 1.13/0.38/0 |
| views | mixed far | 2.13 → 2.13 | 0.01/0.03/3 · 0.04/0.04/2 | -0.02/0.12/5 · -0.01/0.02/4 |
| views | mixed near | 132.87 → 125.24 | -11.07/2.99/8 · -5.45/2.36/7 | -10.69/3.69/8 · -4.14/1.33/7 |

All three single-species sensors cost more to register in 32/32 pairs each, without a repeatable near improvement. Leave them disabled until candidate counts or the geometry implementation materially change. Current native ownership validation improved mixed near callbacks in 30/32 pairs, with the script guard as fallback. Preserve wrong-binding rejection on both routes. No new default.

### C · Animal family decisions

[Wake traces](#c--forest-and-wetland-wake), [lake traces and variant costs](#c--lake-sensing-and-pose-validation) and [the five ordered searches](#b--ordered-local-food) cover M20–M23. The registered group owns membership and release. `agent`, `region` and `view` share identity. Forest and wetland also register `probe`. On exit, detach view fields and retire the region’s rows. Re-entry obtains new generations. Per-actor choices still require the domain owner and live world.

| Owner | Verified work in the running path | Local dependency |
| --- | --- | --- |
| [Forest](../../../scripts/biomes/forest/region.gd) | Ordered visibility and interruption. The bear reads indexed berries in world space and consumes through the resource owner, eliminating a separate loose-item scan. | Squirrel nuts are separate tree objects. Preserve current nut availability, boar movement, bear possession and tree-spirit fire/water checks. |
| [Wetland](../../../scripts/biomes/wetland/region.gd) | Use the mount order directly, eliminating per-step member copies. Limit thermal reads to active frogs and mud creatures. Beaver stick ownership passes through resource operations. | Earlier visitors can change later readings. Keep cold, heat, dive, stick pickup, wash and cargo decisions in action order. |
| [Swan](../../../scripts/biomes/lake/actor.gd#L156) | Ordered first nest tie, shared pose validation. Full near callback for two, 22.28 µs. | Nest territory and response. No sensor rows by default. |
| [Pond turtle](../../../scripts/biomes/lake/actor.gd#L250) | Ride current targets directly, no second deck snapshot. Full near callback for two, 29.47 µs. | Rider competition, physical support and transport remain ordered. |
| [Jellyfish](../../../scripts/biomes/lake/actor.gd#L330) | One near callback, 36.40 µs. Matching view required for pose only. | Check each eligible submerged target’s line of sight in order before emitting an interrupt. |

Lake values use the native-guard arm of the view-only comparison. Three koi alone used 17.77 µs and the mixed eleven used 125.24 µs. The following are current ordered-loop medians of the four order medians, µs per regional callback. Each named site places the observer near that species. Each value includes all active members there.

| Terrain | Forest | Wetland | Raw paired data |
| --- | --- | --- | --- |
| 2485 | far 4.74, wild_boar 22.18, brown_bear 28.22 | far 8.47, mallard 89.45, mud_creature 57.92, frog 79.38, beaver 57.25 | [First](evidence/forest-wetland-run-2485-f.json) · [reverse](evidence/forest-wetland-run-2485-r.json) |
| 76 | far 1.43, brown_bear 12.78 | far 8.04, beaver 82.25, mud_creature 73.88, frog 57.45, mallard 90.02 | [First](evidence/forest-wetland-run-76-f.json) · [reverse](evidence/forest-wetland-run-76-r.json) |
| 4 | far 0.30 | far 8.04, mallard 118.25, beaver 78.00, mud_creature 48.35, frog 50.47 | [First](evidence/forest-wetland-run-4-f.json) · [reverse](evidence/forest-wetland-run-4-r.json) |
| 5 | far 2.54, red_squirrel 30.68, wild_boar 16.91 | far 7.58, frog 67.82, mud_creature 72.33, mallard 68.25, beaver 24.10 | [First](evidence/forest-wetland-run-5-f.json) · [reverse](evidence/forest-wetland-run-5-r.json) |
| 6 | far 1.44, red_squirrel 23.18 | far 8.43, beaver 64.19, mallard 104.66, mud_creature 74.89, frog 32.99 | [First](evidence/forest-wetland-run-6-f.json) · [reverse](evidence/forest-wetland-run-6-r.json) |
| 77 | far 2.55, root_sprite 28.34 | far 7.76, mallard 87.34, mud_creature 50.03, frog 76.27, beaver 76.07 | [First](evidence/forest-wetland-run-77-f.json) · [reverse](evidence/forest-wetland-run-77-r.json) |

Across the same six terrains the sleep candidate won all 160 nonempty forest and 192 wetland far pairs. The empty forest stayed at 0.30 µs. At the mallard on terrain 4 it lost 22/32 with positive median differences in every order. Keep the current active routes. Recheck if the interaction workload changes or if an implementation can prove inactivity without adding a second per-member pass. The koi layout and swan motion trials remain separate.

### C · Single actors and production

The leading scenario in [companion outing](../../../tests/test_companion_outing.gd) creates three residents, grows an adult, tests invitation and interruption, then hands off cargo, saves, drops and returns. Freeze this production route before control work. Colony senses in roster order, resolves dinner, care and nursery, then calls each child’s `step_ai` with one schedule view. The selector drives Travel or Escape. Outing requests the current ground step, checks clearance and support, commits the body then updates carried items. One current player, one traveling resident at most, no second movement writer. SHA-256 of the working sources at this handoff on engine `25997d602faa`.

- [colony.gd](../../../scripts/slime_forms/colony.gd) · `02931ba61c889d9065102f603f4fb093e77a7a414843a9761a1271007b989818`
- [companion.gd](../../../scripts/slime_forms/companion.gd) · `ada503fcfc51b214e93e26a4477a93897f70214d2c638aac066fdae988c7b3b8`
- [companion_action.gd](../../../scripts/ai/companion_action.gd) · `71ddda0ae46362ac396817cf776a8e40cc5d074e67f21763b1ab2719365d02a9`
- [companion_outing.gd](../../../scripts/slime_forms/companion_outing.gd) · `1ee7c2eff20d9a0bcf301b011308bf264f5fcbe4fe3815d5dd9de91d47c76eb4`
- [ground_motion.gd](../../../scripts/slime/ground_motion.gd) · `44a2d33aa726d6907b1b77d9a26d062996b7fc57707c21c33448d69be31298ce`
- [test_companion_outing.gd](../../../tests/test_companion_outing.gd) · `53bb1c61d997e7676fb8f2533c42470c0da588defa722bf13c58becdb28a18b9`

Native steps required. `actor_lod companion_outing settlement_life mill_neighbors guard_contact region_jobs` passed **6/6** on entry. `SLIME_ECS_ACTOR_PHASE` selects the named family independently of meadow. With all optional families on local phases the five actor checks passed **5/5**. [The extended scheduler test](../../../tests/test_actor_lod.gd) reuses the same roster across all selectors and a second world, checks retired rows, identity, phase access and first pose on wake. [The guard](../../../tests/test_guard_contact.gd) keeps local phases by default. Companion, resident and underground phases stay in the active store. ActorLOD owns delivery and elapsed pose time.

| Only selected | Current check | Earlier callback P99 in µs | Earlier frame P99 in ms |
| --- | --- | --- | --- |
| Companion | companion_outing **1/1** | 2213 → 2044, 2078 → 2035 for the colony | 29.29 → 26.82, 25.51 → 24.07 |
| Resident | settlement_life and mill_neighbors **2/2**, including sleep, hit and return | 144 → 127, 237 → 134 | 26.29 → 31.38, 26.70 → 25.61 |
| Guard | guard_contact and settlement_life **2/2**, first contact and patrol | 763 → 735, 709 → 708 | 21.72 → 23.54, 20.98 → 24.70 |
| Guard repeat | Same earlier frame experiment | 679 → 668, 677 → 652 | 27.99 → 30.54, 22.33 → 39.60 |

[Historical registration and callback comparison](performance-investigation.md#三处额外成本的复测) and [four guard observations](performance-investigation.md#三项决定与剩余风险) retain the original workloads. Repeat GPU P99 also increased from 23.07 → 24.74 and 18.73 → 31.33 ms, preventing attribution to scheduling. Revisit guard only after a changed dispatch or a measured need with reproducible GPU isolation.

[Eight orders](../../../tests/test_region_jobs.gd#L344) use mask bits 1 mill, 2 kiln, 4 timber. Idle and single attached stations stay local. Each multi-station transfer advances once remotely, hands back a still-running clock, advances once on the worker and then transfers to a fresh job. The new tests verify the returned job’s elapsed delta, zero remaining world rows and restoration with work in flight. Both native and script clocks pass. With `SLIME_ECS_ORDERS=1` run `test_region_jobs.gd -- --check-cycles` and repeat with `--reverse`. Both launches passed 32 full 180-step order cycles and four crop cycles, including the surrounding save, stale job, replacement worker and detached settlement checks. [Full-step animation on the last partial interval](../../../tests/test_native_ecs.gd#L130) remains required. Keep the script clock after [earlier complete cycles](evidence/accept-02/pairs.csv) found no repeatable gain. Revisit with a larger concurrent order load or shared processing that removes per-order calls.

### C · Underground, flight, crops and the world

The [generator](../../../scripts/gen/depths_encounters.gd#L81) and [transferred D3d scope](v2-tasks.md#L103) define **six generated enemies of four kinds**. The roster contains three rats, mud, spider and guard in that order. This is the population used for 3.7. No species were added. [The test](../../../tests/test_depths_encounters.gd) checks order and six distinct identities. Each of the six gets both ordinary and advantage windows, cancellation at the final windup step, first eligible contact and shared cooldown. A live form change interrupts later actors in that step. The default, `SLIME_ECS_ACTOR_PHASE=depths` and `off` all passed. Keep current phase ownership. Historical near/far participation and callbacks are in [the single-family comparison](performance-investigation.md#三项决定与剩余风险).

[Dragon](../../../tests/test_mainland_dragon.gd) passed independently with and without `SLIME_ECS_FLIGHT=1`. The hidden body advances, reappears on the current route, lands, holds alert and takes off. Re-entry retires the old generation. A refused clock write hands back at 5.5 seconds after a 5.25-second ECS time, with a single advance. The clean historical hidden case added 0.84 and 0.71 µs per step and lost 32/32 pairs. Keep local flight unless the clock crossing changes or a larger active population warrants reconsideration.

[Crop notification and deadline checks](#b--crop-notifications) include harvest, hidden advance, settlement, return and restore. Both `--check-cycles` orders above passed all four crop cycles per launch. Keep the original release policy. Earlier unload/return won only 13/32. A new release policy must first improve the complete cycle. The current production decision is limited to event notification.

On engine `25997d602faa` with native steps required, `depths_encounters mainland_dragon growth_dispatch region_jobs` passed **4/4**. After adding the roster assertions, `./verify.ps1 depths_encounters highland_entry biome_snow biome_volcano biome_entry survival_journal mill_croft outpost survival_transactions floater_batch phase_two_inventory background_simulation homestead valley_crafts phase_two_kiln driftwood tree_impact oil_digestion campfire_dinner vegetation_contact weather_timeline weather_surfaces weather_wind floater_sleep buoyancy world_surface_play mainland building_hlod world_load model_stream camera room_openings resident_poses particle_budget virtual_voices shared_perception wildlife_encounters activity_stream world_object` passed **39/39**, 30 launches. All 119 source references for M24–M56 in the [inventory](#2-module-integration) resolved. Match the tests above and the preceding independent runs to the [trigger and retirement map](#5-frozen-ownership-scope).

| Owners | Decision at this handoff |
| --- | --- |
| M24–M31 | Retain the highland terrain selection and current save keys, per-owner alarms and current phase selectors. No shared visibility gate for interrupts or dragon progress. |
| M32–M42 | Resource transfers, indexed search and crop deadlines use B. Preserve construction, kiln, tree, fire and plant settlement in their current owners. No duplicate production clock. |
| M43–M46 | Retain environment time, exposure, buoyancy, contact and sleep/wake batches. Surface feedback consumes committed contacts. |
| M47–M52 | Keep generated structures, placement, view batches, residency and interior visibility at their current granularity. The pre-existing abbey and depths traversal failures remain tracked under 6.4. |
| M53–M56 | Pose leases, effects and voice budgets stay presentation-only. Batched sightings leave action and response with each consumer. No additional per-prop scheduler. |

### C · Four isolated costs

Use clean launches on engine `25997d60` with seed 2485, fixed 60 Hz, native steps required and no concurrent game. Exclude older whole-frame readings taken alongside another game. Same world and registration per comparison. No combined speedup or new default.

- [Wetland](evidence/regional-pair.gd.txt) with `--members-only --terrain-seed=2485`, sleep checks off in both arms. A copies the current ordered dictionary values, B reads mount order. [Check](evidence/wetland-members-check-2485-f.json) · [reverse check](evidence/wetland-members-check-2485-r.json) · [first](evidence/wetland-members-run-2485-f.json) · [reverse](evidence/wetland-members-run-2485-r.json).
- [Sleep](#c--forest-and-wetland-wake) A uses the ordered loop, B checks whole-group sleep first, same membership. [Six terrains](#c--animal-family-decisions) include the active counterexample. Keep this flag off.
- [Lake replay](evidence/lake-callback.gd.txt) for 11 animals including six koi. Require local food, no extra sensors, native views at registration, exact counts and original entity count after release in both check and timing. Dump `samples`, `orders` and each unsorted `tails` array before quantiles. With `--views-only` compare script vs native pose validation using native koi. [Check](evidence/lake-writer-views-c.json) · [first](evidence/lake-writer-views-f.json) · [reverse](evidence/lake-writer-views-r.json).
- Without that option keep native pose checks, compare script vs native koi calculation with the same identities. [Check](evidence/lake-writer-koi-c.json) · [first](evidence/lake-writer-koi-f.json) · [reverse](evidence/lake-writer-koi-r.json). Both checks compare 240 successive ticks including transforms, events, phases and clocks. Keep current native calculation and pose check with their script replacements.

Regional arms run 256 steps per group after warm-up. Lake arms run two 120-step blocks each per group, skipping the first group. Both use eight measured groups per order per launch. Times in µs per complete callback. A and B show the median of four order medians. Last columns give paired median B−A / MAD / wins.

| Switch | Site | A → B | First ABBA · BAAB | Reverse ABBA · BAAB |
| --- | --- | ---: | --- | --- |
| Member copy | wet / far | 10.06 → 8.50 | -1.404/0.457/8 · -1.645/0.146/7 | -1.518/0.209/8 · -1.557/0.121/8 |
| Member copy | wet / mallard | 92.32 → 89.41 | -3.115/0.887/7 · -2.092/2.348/6 | -0.695/2.068/6 · -3.377/0.844/8 |
| Member copy | wet / mud_creature | 59.38 → 58.01 | -1.332/0.994/7 · -2.453/0.717/8 | -2.354/0.703/8 · -0.375/0.771/4 |
| Member copy | wet / frog | 82.65 → 80.56 | -2.861/1.891/6 · -0.363/1.346/4 | -0.447/1.342/4 · -4.262/2.367/6 |
| Member copy | wet / beaver | 59.01 → 58.32 | -0.068/0.963/5 · -1.057/1.779/6 | -0.395/1.305/4 · -2.693/0.324/8 |
| Sleep | wet / far | 8.47 → 2.23 | -6.209/0.037/8 · -6.26/0.145/8 | -6.434/0.283/8 · -6.217/0.072/8 |
| Sleep | wet / frog | 79.38 → 78.96 | 1.768/1.898/3 · 0.762/0.961/3 | -0.201/1.219/4 · -0.34/2.266/4 |
| Sleep | forest / far | 4.74 → 0.76 | -4.002/0.131/8 · -3.998/0.082/8 | -3.959/0.064/8 · -3.965/0.041/8 |
| Sleep | forest / brown_bear | 28.22 → 28.38 | -0.404/0.615/5 · 0.686/1.098/2 | -0.105/0.352/4 · 0.467/1.059/3 |
| Pose guard | lake / mixed | 133.60 → 126.27 | -7.996/0.831/8 · -5.871/2.544/8 | -7.15/2.908/8 · -8.129/0.656/8 |
| Koi writer | lake / mixed | 133.09 → 125.15 | -8.667/2.121/8 · -9.033/1.375/8 | -8.669/1.388/8 · -8.246/1.294/8 |

Separate 1,440 one-call samples per lake arm and launch, P50/P95/P99 in µs. View check 129/178/291 → 122/165/245 and 129/174/232 → 122/164/218. Koi 129/172/312 → 121/170/292 and 129/169/269 → 122/162/273. The small reverse P99 increase did not appear in the other order. These observations concern callbacks only. Hold both routes fixed for the storage trial.

### C · Life and metabolism

Before edits, `./verify.ps1 nursery nursery_mat nursery_ride nursery_wake fire_damage heat_snapshot oil_digestion campfire_dinner slime_interactions home_berry_care companion_outing phase_three survival_journal` passed **13/13**. Keep the [registered actor](../../../scripts/slime_forms/companion.gd) as the direct individual owner on the current store. [Colony and the autonomous title nursery](../../../scripts/slime_forms/colony.gd#L175) use one resident pass. Advance [chewing and satiety](../../../scripts/slime_forms/companion.gd#L127) after sensing each member and before choosing a diner. Advance [play time, affection and energy](../../../scripts/slime_forms/nursery.gd#L36) only for this turn's participants, after choosing and before social coordination. Keep the hunger order, private random streams, actor phases, save records and growth latch. [OilReaction](../../../scripts/slime_forms/oil_reaction.gd#L36) owns one shared clock and contact operation after movement for both the player and residents. The player still checks body identity and form. A rinsing child rejects this sample. Preserve damage recording vs capped growth loss.

The [new feeding cases](../../../tests/test_nursery.gd#L201) failed on an empty bite starting meal clocks and a stale request feeding an adult after volume loss. Check the assigned actor and [successful nutrition withdrawal](../../../scripts/slime_forms/homestead.gd#L130) before committing bite timers. Check a stale turn, partial final bite, one burn payment, maturity and hidden time. [Paired nurseries](../../../tests/test_resident_life.gd) agree on all 959 observed steps including hide/show, activity and RNG state. The rolling digest of the first arm (satiety, chewing, volume, adulthood, energy, time, affection, activity, random state, choices, position, selected action and mood) was `531624393` before and after. A separate two-tick check pauses play for chewing and resumes on expiry. The first fixture lacked the required camera and attempted two manual calls on one physics tick. Reran with the camera and actual consecutive physics frames.

`./verify.ps1 resident_life heat_snapshot nursery nursery_ride nursery_wake nursery_mat fire_damage oil_digestion campfire_dinner slime_interactions home_berry_care companion_outing phase_three survival_transactions living_title survival_journal` passed **16/16**, then **1/1** in the fixed 60 Hz group for resident_life. No new flag, native field mirror or change to biological rates. Recheck these consumers at the store handoff and again during live control. If a future field layout replaces a writer, transfer only at a step boundary and rerun the same trace. Retain the two rejection fixes on any rollback.

[Callback replay](evidence/life-pair.gd.txt), seed 2485, engine `25997d60`, headless fixed 60. Measure a complete three-resident title update plus three independent post-movement reactions, with fixed contacts, ignition, digestion and rinsing. Exclude the initial probe that forced a fire behavior on a title actor without a foraging controller. [Check](evidence/life-check.json) compares every step. Timings check block ends only. A uses the pre-edit updates, B uses current updates. The subsequent `--control` option runs both with current code. Each launch has two warm and 16 measured groups of 96 ticks × two calls per side. The first call is slower in both the trial and the identical-code control. Pair each adjacent ABBA and BAAB group to balance this effect. Values in µs per call. Raw files also retain each group's callback samples, P50/P95/P99 and peak.

| Launch | ABBA · BAAB B−A / MAD / wins | Balanced A → B | Balanced B−A / MAD / wins | A → B P50/P95/P99 |
| --- | --- | --- | --- | --- |
| [First](evidence/life-f.json) | −6.187/2.411/8 · 5.367/1.661/0 | 148.33 → 147.79 | −0.570/1.148/5 | 138/198/308 → 138/199/310 |
| [Reverse](evidence/life-r.json) | −5.984/1.773/8 · 5.729/2.708/0 | 146.32 → 145.37 | −0.370/1.754/5 | 137/185/323 → 136/191/308 |
| [Control](evidence/life-control-f.json) | −5.883/0.729/8 · 6.742/1.505/1 | 145.72 → 145.82 | 0.678/1.500/3 | 136/193/273 → 136/190/277 |
| [Reverse control](evidence/life-control-r.json) | −6.102/1.508/8 · 5.240/0.904/0 | 145.24 → 145.20 | −0.688/1.081/5 | 136/186/302 → 136/186/250 |

Balanced differences fall within the same-code variation. No performance claim. Whole-world movement, mixed physics and transfer remain independent checks.

### C · Steering and action order

`./verify.ps1 slime_crowd slime_physics_lod slime_drivers ground_motion companion_outing slime_claims` passed **6/6** before edits. [A new reversed-insertion case](../../../tests/test_slime_physics_lod.gd#L190) failed `ordered_occupied_landing`. Admission already used actor order for ties, but a later actor could claim the first landing by registering earlier. Insert [members in action order](../../../scripts/slime_forms/physics_lod.gd#L147), then by handle. The published displacement immediately updates the same generation-checked occupancy. An impulse that hits an occupied segment leaves its actor stopped and does not repeat.

[Travel](../../../scripts/slime_forms/companion_outing.gd#L125) takes the current agent, leader center and measured self explicitly. The current decision retains sight, berry cadence and pickup priority. [The handoff](../../../tests/test_companion_outing.gd#L162) checks late actors, one-turn alerts, side choice without pose mutation and interrupted pursuit. [Live goals](../../../scripts/slime_forms/physics_lod.gd#L189) are valid on one driver for one tick, with an explicit interrupt before replacement. [Both paths](../../../tests/test_slime_physics_lod.gd#L211) read the same [neighbor candidates and passing sides](../../../scripts/slime/ground_motion.gd#L152). The full solver takes direction only. Ground motion checks support, slope, initial overlap, sweep and 3D clearance after any height change. [Ramp and wall](../../../tests/test_slime_crowd.gd#L36) cover an overhead neighbor reached only after adjusting Y, a gap, a wall and a steep face. Meadow retains its own visibility and separation rules.

`./verify.ps1 slime_crowd slime_physics_lod slime_drivers ground_motion companion_outing slime_claims food_index meadow_motion` passed **8/8**. Engine `25997d60`, headless, fixed 60 Hz, `SLIME_PROBE_TIMING=0`. [Seed 301 replay](../../../tests/test_slime_crowd.gd) with `-- count=N`, spacing 1.15. Before and after gave identical totals on the 60-step approach and 60-step return. A is straight, B steers.

| Count | Accepted A/B | Blocked A/B | Sweeps A/B | Approach m A/B | Returned A/B |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 56/56 | 0/0 | 56/56 | 2.000/2.000 | 1/1 |
| 48 | 1060/1198 | 2294/2181 | 3354/1198 | 19.917/21.171 | 48/48 |
| 200 | 6904/8027 | 8306/7476 | 15206/8027 | 152.899/162.870 | 200/200 |
| 500 | 24120/25679 | 18444/16823 | 42561/25679 | 560.865/567.701 | 500/500 |

[Recorded destinations](../../../tests/test_slime_physics_lod.gd) remain until changed in the isolated physical fixtures. Before and after, `-- crowd` and `-- contact` each advanced all 200. Traces 160498518 and 2500167932, contacts 0 and 22938. Eight AI plus player `-- full` and `-- mixed` hashes 3374085490 and 3590805413. These are behavior checks only. Keep production on its original movement path pending live binding, water, grouped fields and the matched three-route check.

### D · Component field and column boundaries

[Handoff](evidence/store-handoff.json) records the original executable, 27 working file hashes, the 28 caller checks and actual version-1 bytes. No lake, resident, steering or driver substitution in this interval. [Replay](evidence/legacy-restore.gd.txt) on the rebuilt editor (`79e78123`) passed with reordered definitions after 132 padding fields. The two keys and cyclic references, saved and transient tags, version 2 reference column, 40-bit score and transient velocity default all survived. Integration used the restored position. The old data has no numeric schema or row offsets.

[Registry](../../../engine/modules/slime_jolt/slime_ecs.h) keeps 63 membership bits. A tag has no payload, a scalar keeps its name, a transient group owns a contiguous range of qualified field IDs. [Publication](../../../engine/modules/slime_jolt/slime_ecs.cpp#L154) validates the whole descriptor before insertion. Group versions above zero are unsupported. Use the component for dependencies and removal, an explicit null group or any of its typed fields for attachment. Every omitted sibling starts at its declared default. Column indices belong to the current layout and extend with absence on late registration.

[Compiled access](../../../engine/modules/slime_jolt/slime_ecs.cpp#L680) distinguishes required, readable and writable fields. An explicit required field is necessary for writes. Membership alone exposes no siblings. Cache identity includes field permissions, component masks and the filter. Direct owner access keeps its old signature. A query passed to read, write or scatter checks both current membership and field permission. Snapshot's existing optional query selects whole keyed rows for persistence. Staging restores the registered defaults before key resolution and drops summaries and cached row ranges on success.

[Regression](../../../tests/test_native_ecs.gd) covers a two-row block, 134 fields in four components, f0/f64/f128 alias attempts, malformed late descriptors, dependent relocation and cross-block swap. It checks rejected scatter, row filters, projection isolation, due and countdown invalidation, integration, queued partial success, restore rollback, clock writes, flight and production. The remaining [actor mask](../../../engine/modules/slime_jolt/slime_activity_steps.cpp#L101) tests required membership. The [filter shifts](../../../engine/modules/slime_jolt/chunk_filter.h#L80) select rows within a 64-row word. Meadow and lake use typed query fields and current column indices.

[Before](evidence/storage-before.json) and [after](evidence/storage-after.json) each passed six sparse and 40 standard cases. At capacity 256 with 100,000 entities, both used 391 blocks, 3,203,072 allocated column and ID bytes and 3,318,120 slot bytes. Both encoded 10,000 keyed rows in 1,680,124 bytes. Four-sample medians in µs for spawn, 30 integrations, migration of one tenth, projection and destroy were 11328.5/2155/5326.5/1235.5/2624 → 11388.5/2382.5/5088/1265.5/2469. Different binaries, unpaired. These are compatibility observations only.

All **28/28** passed again with `SLIME_REQUIRE_ACTIVITY_STEPS=1`. Another 4/4 passed with actor clocks, regional probes and orders enabled, and 1/1 lake with native view checks and local food disabled. An isolated second run injected a 132-field padding group before world registration, reducing the remaining membership headroom by one. It exercised the same native suite, including four meadow filter policies and 100 schools.

An additional all-zero countdown followed by a native restart failed both clock and speed at `test_native_ecs.gd:487`. The [kernel](../../../engine/modules/slime_jolt/lake_processor.cpp) wrote doubles directly and retained another query's empty work mask. Invalidate the six affected float columns before taking writable pointers. Leave the independent pause filter on the action column. After rebuilding (`19330c4a`) both regular and padded checks passed, plus lake field, default and fallback lake replays. This is the fixed writer for the next comparison.

### D · Koi fields

[Freeze](evidence/lake-handoff.json) after the mask fix. [World registration](../../../scripts/activity/runtime.gd) selects one layout at creation. The region publishes its rows and bindings only after registration succeeds. Preview and failed setup still use the local actors. Keep the native school, indexed food at each origin, empty sensor selection, native pose guard and unfiltered active work identical for both arms. An interrupt changes action age and escape cooldown separately from swim time and formation phase. [Order repair](../../../scripts/biomes/lake/region.gd) changes batch order only.

| Definitions | Membership | Free of 63 | Typed fields | 3 fish | Mixed 11 | Dense 88 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Current 22 + 14 | 36 | 27 | 33 | 37,888 | 44,032 | 44,032 |
| Current 22 + 3 | 25 | 38 | 33 | 37,888 | 44,032 | 44,032 |

Last three columns count allocated column and ID bytes at capacity 256. Slot bytes 72, 312 and 2,256 respectively. Both layouts cost 140 B at capacity one with just the 14 values, region and handle. No duplicate scalar columns. The [field check](../../../tests/test_lake_fields.gd) adds 63 padding fields before region and 63 between motion position and speed, attempts a denied sibling write and still advances the complete native query against the serial actor. The [real lake](../../../tests/test_biome_lake.gd) compares two seeds, four pause filters, opposing store defaults and 900 steps. An additional 980 steps per seed remove the middle fish at tick 38 during another's pause. The original formation slot 2 becomes batch index 1. Trace actions, both clocks, pose, food, scatter, warning, repel and flight against the serial reference through resumption. `native_ecs lake_fields activity_runtime biome_lake` passed in both layouts.

#### Independent worlds and complete costs

Seed 2485, same editor `d3db1c05`, 60 Hz. [Driver](evidence/lake-layout.gd.txt) shares the fixed generated records, live player and food source. Every arm starts its own world root, store, region, controllers and views. No hot swap. Check every step in a separate launch before timing. [240-step traces](evidence/lake-group-check.json) match, as do the four 120-step removal and order repair traces (1431030483). In measured launches leave tracing off. Idle checks all 11 at distance. Small has three koi, mixed 11 animals, interrupt cancels for five ticks per 30, dense repeats the generated animal list eight times. The separate cycle starts a world, builds the lake, runs 120 steps including interruption, removal, retry and resumption, frees it and checks zero live entities. Switch is the maximum of the three affected callbacks.

Times in µs. Warm up one block. Each timing launch includes eight ABBA and eight BAAB groups of two observations per arm. 2,048 callbacks per idle block, 120 per active block, one whole cycle per lifetime observation. A → B is the median of four order medians. Differences give B−A / MAD / B wins out of eight. Last table gives P50/95/99 from 1,440 separate calls per arm per launch.

[First](evidence/lake-group-f.json) and [reverse](evidence/lake-group-r.json), scalar → grouped koi. All four dense median differences were positive but smaller than their MAD. Check the suspected regression with the same loads and reversed world creation as well as execution order below.

| Load | A → B | First ABBA · BAAB | Reverse ABBA · BAAB |
| --- | ---: | --- | --- |
| idle | 2.163 → 2.155 | -0.032/0.032/5 · -0.008/0.038/4 | -0.021/0.028/5 · -0.003/0.045/4 |
| small | 19.02 → 18.721 | 0.221/0.708/3 · -0.55/0.642/6 | -0.021/0.59/4 · -0.227/0.377/5 |
| mixed | 123.737 → 124.644 | 0.121/0.675/4 · 2.256/1.275/2 | -0.667/1.973/5 · -0.794/1.785/5 |
| interrupt | 115.048 → 114.619 | -1.415/2.275/5 · -1.058/1.298/6 | 0.581/2.154/2 · -1.36/3.044/5 |
| dense | 856.409 → 861.995 | 4.285/6.608/3 · 9.115/11.144/2 | 0.542/2.348/3 · 4.994/11.6/2 |
| setup | 93845 → 93773.625 | -284.75/586.75/5 · 248.5/646/3 | -180.75/584.75/5 · 297.5/1130.75/4 |
| work | 15004.625 → 14981.25 | -132/249.25/5 · -40.75/279/4 | 113.25/347.25/4 · 69.75/277.5/4 |
| release | 1163.125 → 1136.5 | 26/57.75/3 · -0.25/38.5/4 | -41.75/75.75/6 · -57.75/40.5/5 |
| switch | 200.25 → 201.5 | -6.25/23.5/4 · 2.5/8.5/4 | 1/14/3 · 2.25/12.5/3 |
| total | 110209.5 → 110085.25 | -150.25/979.5/4 · 80.25/972.25/4 | 234.75/621.75/3 · 579/1035.25/4 |

| Load | First A → B | Reverse A → B |
| --- | --- | --- |
| idle | 2/3/3 → 2/3/3 | 2/3/3 → 2/3/3 |
| small | 19/20/25 → 18/20/26 | 19/23/50 → 19/22/53 |
| mixed | 120/162/233 → 120/162/258 | 120/166/235 → 120/163/236 |
| interrupt | 113/144/215 → 113/142/193 | 114/162/255 → 114/151/239 |
| dense | 861/1028/1200 → 863/1035/1200 | 864/1099/1535 → 869/1111/1526 |

[Counterbalanced construction](evidence/lake-layout-balanced.gd.txt), [checks](evidence/lake-reorder-check.json), [first](evidence/lake-reorder-f.json), [reverse](evidence/lake-reorder-r.json). Dense callbacks split 16/32. [Direct isolation](evidence/lake-kernel.gd.txt) with [raw samples](evidence/lake-kernel-d1.json) shows 48-fish calculation differences of +0.179/−0.037 and −0.021/+0.109 µs. Three, six and 48 fish each won 32/32 for opening a store, compiling, spawning and retiring. The latter operation excludes building meshes and physics. Count the eleven freed membership bits. No claim of faster general movement or fewer column bytes.

| Load | A → B | First ABBA · BAAB | Reverse ABBA · BAAB |
| --- | ---: | --- | --- |
| idle | 2.173 → 2.169 | 0.015/0.04/3 · -0.003/0.035/5 | -0.004/0.039/4 · -0.064/0.094/5 |
| small | 19.44 → 19.067 | -0.077/0.229/6 · -0.033/0.292/4 | -0.512/1.206/4 · -0.479/1.529/6 |
| mixed | 124.99 → 125.385 | 0.65/2.2/4 · 0/1.06/4 | -1.202/2.304/5 · -0.358/1.898/4 |
| interrupt | 115.557 → 115.964 | -0.756/1.042/5 · 1.415/1.992/2 | 0.471/2.771/4 · 1.852/1.567/2 |
| dense | 863.753 → 864.199 | 0.315/7.808/4 · 0.623/3.033/4 | 4.45/3.623/2 · -2.467/6.373/6 |
| setup | 94521.375 → 94883.75 | -69.25/194.75/4 · 211.5/144/1 | 329.75/518.75/3 · -817.75/372.5/6 |
| work | 15115.5 → 15147.75 | -15.25/151.5/4 · 127.5/23.25/2 | -40/406/4 · 84.75/181.75/3 |
| release | 1171.25 → 1133.75 | 13.5/56/4 · 30.75/37.5/2 | -28.75/102/6 · -10.75/26.75/6 |
| switch | 197 → 200.5 | -0.75/4.5/4 · 7.5/6/1 | -2.75/23.75/5 · -2/6/6 |
| total | 110850.5 → 111190.75 | -176/343.75/5 · 395.75/270.25/2 | 465.25/561.25/2 · -464.75/612/5 |

| Load | First A → B | Reverse A → B |
| --- | --- | --- |
| idle | 2/3/3 → 2/3/3 | 2/3/3 → 2/3/3 |
| small | 19/22/34 → 19/22/39 | 19/22/45 → 19/22/46 |
| mixed | 120/156/213 → 120/162/213 | 120/163/263 → 120/170/270 |
| interrupt | 114/142/182 → 114/148/206 | 114/160/260 → 114/166/262 |
| dense | 864/1019/1186 → 866/1026/1189 | 879/1083/1318 → 876/1099/1346 |

#### Koi whole frames and decision

Separate hidden-desktop launches, `--real --seed=2485 --timed-steps`, original spawn and activity route at 3840×2160, 60 Hz, 4× MSAA (enum 2). Set `SLIME_ECS_GROUP_KOI=0` (A) or `1` (B) before generation. Frame, physics and GPU percentiles in ms average the two runs per arm per order. Frame counts and exceedances sum those runs. The route exceeds 12 ms on both paths. The inspection island target is a separate contract.

| Run | Arm | Frames | Frame P50/95/99 | Physics P50/95/99 | GPU P50/95/99 | FPS | >12 ms | >16⅔ ms |
| --- | --- | ---: | --- | --- | --- | ---: | ---: | ---: |
| [lake-group-spawn ABBA](evidence/lake-group-spawn-abba.json) | A | 1200 | 10.514/11.142/12.088 | 3.93/5.297/6.612 | 9.183/9.456/9.615 | 94.482 | 16 | 0 |
| [lake-group-spawn ABBA](evidence/lake-group-spawn-abba.json) | B | 1200 | 10.532/11.463/13.162 | 3.902/5.811/7.538 | 9.186/9.485/9.577 | 94.129 | 32 | 0 |
| [lake-group-spawn BAAB](evidence/lake-group-spawn-baab.json) | A | 1200 | 10.524/11.12/12.458 | 3.949/5.323/6.69 | 9.197/9.453/9.602 | 94.431 | 15 | 0 |
| [lake-group-spawn BAAB](evidence/lake-group-spawn-baab.json) | B | 1200 | 10.543/11.069/12.22 | 3.854/5.281/6.562 | 9.192/9.474/9.585 | 94.4 | 16 | 0 |
| [lake-group-route ABBA](evidence/lake-group-route-abba.json) | A | 9641 | 12.576/15.895/17.918 | 5.062/6.533/7.283 | 11.093/14.135/16.198 | 78.226 | 6071 | 210 |
| [lake-group-route ABBA](evidence/lake-group-route-abba.json) | B | 9657 | 12.527/15.817/17.72 | 5.054/6.511/7.4 | 11.048/14.102/15.973 | 78.427 | 6036 | 193 |
| [lake-group-route BAAB](evidence/lake-group-route-baab.json) | A | 9618 | 12.579/15.87/17.851 | 5.062/6.556/7.392 | 11.071/14.14/16.123 | 78.167 | 6055 | 213 |
| [lake-group-route BAAB](evidence/lake-group-route-baab.json) | B | 9673 | 12.555/15.833/17.831 | 5.059/6.538/7.258 | 11.104/14.113/16.161 | 78.372 | 6061 | 203 |

Median B−A / MAD / B wins (four adjacent opposite-arm pairs), ms.

| Run | Frame mean | Frame P95 | Frame P99 | Physics mean | Physics P95 | Physics P99 | GPU P95 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| spawn | 0.010 / 0.007 / 1 | 0.052 / 0.104 / 2 | 0.461 / 0.613 / 2 | 0.001 / 0.037 / 2 | 0.218 / 0.259 / 1 | 0.620 / 0.306 / 1 | 0.030 / 0.018 / 1 |
| route | -0.033 / 0.032 / 3 | -0.052 / 0.061 / 3 | -0.175 / 0.035 / 3 | -0.007 / 0.010 / 2 | -0.022 / 0.018 / 3 | -0.052 / 0.082 / 3 | -0.029 / 0.051 / 2 |

The first four spawn physics P99 pairs favored A three times. Repeat in the other launch order. Also use the existing `--repeat-spawn` with two separate 75-frame warmups and 600-frame samples per launch. Raw two-period results below retain the two GPU bursts, runs ABBA 4 and BAAB 3, confined to their second samples at frames 1165–1171 and 979–990 (zero based, seven and ten GPU samples above 12 ms). Exclude those second-period pairs from inference. In the other two full 1,200-frame comparisons, physics P99 deltas are −0.460 and +0.331 ms. No benefit attributed to those runs.

| Run | Arm | Frames | Frame P50/95/99 | Physics P50/95/99 | GPU P50/95/99 | FPS | >12 ms | >16⅔ ms |
| --- | --- | ---: | --- | --- | --- | ---: | ---: | ---: |
| [lake-group-repeat-spawn ABBA](evidence/lake-group-repeat-spawn-abba.json) | A | 1200 | 10.53/11.169/12.608 | 3.993/5.293/6.668 | 9.192/9.473/9.587 | 94.303 | 19 | 0 |
| [lake-group-repeat-spawn ABBA](evidence/lake-group-repeat-spawn-abba.json) | B | 1200 | 10.523/11.158/12.75 | 3.911/5.476/7.015 | 9.201/9.454/9.578 | 94.229 | 20 | 0 |
| [lake-group-repeat-spawn BAAB](evidence/lake-group-repeat-spawn-baab.json) | A | 1200 | 10.548/11.114/12.063 | 3.929/5.307/6.596 | 9.208/9.488/9.624 | 94.316 | 17 | 0 |
| [lake-group-repeat-spawn BAAB](evidence/lake-group-repeat-spawn-baab.json) | B | 1200 | 10.543/11.622/13.855 | 3.847/5.761/6.851 | 9.198/9.509/9.603 | 93.813 | 39 | 3 |
| [lake-group-two-spawn ABBA](evidence/lake-group-two-spawn-abba.json) | A | 2400 | 10.532/11.101/13.242 | 3.674/5.18/6.668 | 9.21/9.503/10.586 | 94.104 | 55 | 7 |
| [lake-group-two-spawn ABBA](evidence/lake-group-two-spawn-abba.json) | B | 2400 | 10.518/10.964/11.937 | 3.686/5.108/6.033 | 9.204/9.474/9.601 | 94.662 | 22 | 0 |
| [lake-group-two-spawn BAAB](evidence/lake-group-two-spawn-baab.json) | A | 2400 | 10.515/11.061/12.666 | 3.705/5.159/6.245 | 9.201/9.509/10.699 | 94.339 | 39 | 7 |
| [lake-group-two-spawn BAAB](evidence/lake-group-two-spawn-baab.json) | B | 2400 | 10.529/10.942/11.985 | 3.67/5.099/6.319 | 9.2/9.468/9.599 | 94.657 | 23 | 0 |

| Run | Frame mean | Frame P95 | Frame P99 | Physics mean | Physics P95 | Physics P99 | GPU P95 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Extra 600 | 0.008 / 0.029 / 1 | -0.010 / 0.116 / 2 | 0.142 / 0.385 / 2 | -0.004 / 0.081 / 2 | 0.183 / 0.272 / 1 | 0.347 / 0.833 / 1 | -0.010 / 0.010 / 3 |
| First 600 | -0.035 / 0.026 / 4 | -0.181 / 0.097 / 4 | -0.402 / 0.370 / 3 | -0.035 / 0.024 / 3 | -0.173 / 0.146 / 3 | -0.435 / 0.201 / 3 | -0.018 / 0.011 / 4 |

Across the twelve comparable first 600-frame pairs, median B−A / MAD in ms was 0.000/0.013 for frame mean, −0.068/0.116 and −0.057/0.385 for frame P95/P99, −0.023/0.038 and +0.025/0.261 and +0.077/0.582 for physics mean and P95/P99. Dropping both entire pairs with later GPU spikes changes physics P99 median to +0.345 ms. The two remaining pairs of that run have opposite signs. [Separate observation](evidence/lake-spawn-activity.json) places the closest animal 65.18 m away on both paths. Six fish, 11 animals, zero lake time before and after sampling. No native school step runs at this spawn. No repeatable regression in active callbacks, cycle or route. Adopt for signature headroom only. Set `SLIME_ECS_GROUP_KOI=0` before a fresh world for rollback. The default passed 6/6 and the scalar rollback passed 2/2. A separate `--lake-play` run included one turtle boarding and release, one pulse and successful unloading. Its invalid-filter fixture deliberately triggered the local-actor warning.

### D · Shared lake motion

[Handoff](evidence/swan-handoff.json) fixed grouped koi, ordered food, script sensors and native view checks. The candidate combines swan motion and the early-exit range read. [Replay](evidence/lake-motion.gd.txt) and [checked traces](evidence/lake-motion-check.json) agree, including the four cycle hashes 1431030483. The candidate passed lake_fields and biome_lake --lake-play with two 980-step mixed replays, removal and recovery, boarding and pulse interruption. Koi and swans own disjoint motion rows. Other species keep local positions.

[First](evidence/lake-motion-f.json) and [second](evidence/lake-motion-r.json) existing runs in µs show idle 2.279 → 0.886, active 11 members 128.480 → 129.362 and 88 members 888.072 → 894.437. Dense P99 rose 1343 → 1496 and 1312 → 1394. Complete cycle medians by order were 112122 → 112883 and 112637 → 112975, then 114520 → 114195 and 114580 → 114087. Mixed columns including IDs grew 44032 → 59392 B at 11 members, two chunks → three. Keep the script swan and ordered range check. No production reuse credit for swans. Reopen SLIME_ECS_SWAN_MOTION=1 only after reducing the extra chunk or active callback cost, or with a measured idle bottleneck. Set it to 0 before rebuilding the world to roll back.

### E · Control handoff

Freeze the [production outing](#c--single-actors-and-production) and [one-step steering](#c--steering-and-action-order). Before live edits, slime_crowd, slime_physics_lod and slime_drivers passed 3/3. The resident owns the original scheduler, identity, role, life and cargo. Bind a disposable motor to that same row. The original player's form, item owner and save key remain fixed. Only move the device after checking both active leases. Opt in per world and retain production movement by default.

### E · Mixed sizes

[Occupancy](../../../scripts/slime/ground_motion.gd) uses the scaled profile and volume, including the player's current form after rebuild. [Crowd](../../../tests/test_slime_crowd.gd) passed the mixed pass, radius sum outside the smaller search, size-dependent wall, ramp, gap, steep face and elevated final clearance. [LOD](../../../tests/test_slime_physics_lod.gd) passed 0.216 and 1.728 volumes, 0.1 and 0.2 kg loads, radius 0.3 and 0.6, loaded impulse and promotion velocity, control round trip, release and player radius 0.5 → 0.4 after resize.

### E · Ordered ground batch

[Seed 301](../../../tests/test_slime_crowd.gd) at spacing 1.15, fixed 60 Hz, one process per population, after terrain, passing and straight/steering warmup. All 120 ordered center arrays and accepted counts agreed for each pair. Total µs from registration, stride calculation, queue, support, crossing cells, occupancy updates and release. Trace copy and comparison excluded. P95/P99 are per step. Uniform radius 0.4 or alternating 0.45 and 0.28.

| Count | Sizes | Accepted | Individual total, P95/P99 | Batch total, P95/P99 |
|---|---|---:|---:|---:|
| 1 | Equal | 56 | 538, 9/12 | 674, 11/27 |
| 1 | Mixed | 56 | 550, 9/11 | 618, 10/12 |
| 48 | Equal | 1198 | 44745, 671/783 | 43697, 640/664 |
| 48 | Mixed | 1491 | 49418, 708/1175 | 51226, 780/819 |
| 200 | Equal | 8027 | 220516, 2969/3473 | 229035, 3381/3636 |
| 200 | Mixed | 9961 | 254741, 3412/3527 | 257483, 3482/3768 |
| 500 | Equal | 25679 | 625519, 7757/8334 | 625339, 7608/8502 |
| 500 | Mixed | 33520 | 744864, 8580/9014 | 746007, 8574/9063 |

Keep individual moves by default. The ordered script batch pays for gathering while every movement still needs an ordered collision test. Reconsider speed after reducing those checks or moving their execution boundary.

### E · Exact contact

[Forecast tests](../../../tests/test_slime_physics_lod.gd) passed bounded first intersection, receding and off-axis misses, two simultaneous arrivals at capacity two and one optional switch, earlier blocked target, expiry after residence, takeover before predictions and blocked takeover with the existing motor retained. The [owner](../../../scripts/slime_forms/physics_lod.gd) consumes fresh observations each boundary. Actual constraints have a separate protected path. No forecast for ordinary damage or heat.

### E · Sustained solver tails

F0d used the preserved steady and solve binaries with SLIME_PROBE_TIMING=0 and scalar lake fields on both. Discard the incompatible launches that stopped at runtime.gd:86 because the older store lacks define_group. [120 steps](../../../tests/test_slime_physics_lod.gd) after 45 + 5 setup ticks per process, fixed 60 Hz, nine cages and 192 ground actors. All 200 approached. Ordinary trace 160498518, no contacts, P50/P95/P99 µs 5668/6911/7385 → 5591/6705/7201. Reciprocal trace 2500167932, 22938 contacts, 5375/20101/26066 → 5284/7457/8693. Motion callback P95 3584 → 3973 and 3660 → 3767. Attribute the whole interval difference to the builds. Keep this isolated from generated-world costs.

### E · Live control

The [colony](../../../scripts/slime_forms/colony.gd) uses the existing Travel and Escape actions in [outing](../../../scripts/slime_forms/companion_outing.gd). The original player and resident keep their keys, scheduled lifetime and inventories. [ColonyMotion](../../../scripts/slime_forms/colony_motion.gd) attaches SlimeMotionIntent and SlimePhysics once on the existing resident. Physical leases occupy SlimePhysics.motor. There is no second scheduler on that row. Presentation consumes a read-only projection of the last step. No intent, body ID, request, budget or input device enters the save. Only a prepared current motor may take the device. A transferred player may move and drop the traveler's own cargo. Original inventory, form interactions, crafting and combat input are unavailable. Rebuild returns the device first.

[Generated control](../../../tests/test_colony_control.gd), seed 2485, fixed 60 Hz, passed admission denial with no transition budget, one logical row, acquisition, original inputs neutral, camera and energy bar, 0.07 kg cargo, isolated release, immediate velocity and cage identity on return, fresh AI goal, player form and separately keyed inventory restoration in a fresh scene. Both solver precisions were 5. The initial probe found stale player occupancy before first admission, a clipped energy bar and synchronous removal from an exiting parent. Refresh before admission, fit the companion volume and queue the exiting body. [Capture script](evidence/live-capture.gd.txt) used the same scene and input before and after. Hidden visual review is separate from every timing here.

Set SLIME_ECS_CROWD=mixed or full before creating the world. Leave unset for the original outing. This is a runtime API. No new key binding, home limit, extra world tick or save field.

### E · Generated comparison

[Replay](../../../tests/test_colony_crowd.gd) in play_test, seed 2485, fixed 60 Hz, headless, SLIME_PROBE_TIMING=0. Six adults alternating 1.45/1.20 volume with one player at the original campfire dinner point. Spaced on the same ring at radius 2.25, shared target at warming, 45 steps to warm after 48 player ticks, 60 steps approach and 60 retreat. Keep real world heat active. Drive the existing Travel movement action with these fixed goals. The test roster exceeds the optional budget without changing invitations or the home limit. The post-run harvest, control, removal and restoration checks are outside these timings.

Discard early setup attempts that admitted juveniles or unsupported terrain. A first production run lacked the second floor projection, giving a different home array. Match that setup before comparing. The accepted three have home hash 2921289529. A six-member mixed run lost a member on heat damage. Retain the row through size updates. A later mixed run stalled one mover after solver drift and the braking-only fix stalled two. Both failed the retreat check. Steer the solved cage out of an existing overlap. Never grant a ground landing through one. Only the corrected runs enter this table.

One segment per route. Microseconds, P50/P95/P99. Callback includes goals, hunger, thermal state, occupancy, body transitions and publication. Physics interval ends at the process signal, frame at the next physics signal. These are wall intervals with a dummy renderer. Peaks include setup switches. World setup and actor registration are separate.

| Route | World / registration | Callback | Physics interval | Frame | Switching peak | Max cages / simultaneous preparations / switches |
| --- | --- | --- | --- | --- | --- | --- |
| A · production | 16121738 / 6703 | 165/206/304 | 3864/4767/5041 | 4623/5718/5839 | none | 1/0/0 |
| B · full | 15732831 / 7685 | 346/7754/7868 | 6026/13380/13921 | 6802/14342/14863 | 20687 | 7/2/6 |
| C · mixed | 16480533 / 7018 | 373/579/1631 | 4783/5412/6115 | 5512/6293/6813 | 21622 | 3/2/4 |

All six moved in both intervals on each route. Four lightweight actors at C's capacity. No protected overrun. Player precision remained 5. C−B physics P95/P99 −7968/−7806 µs, frame −8049/−8050. C−A physics +645/+1074, frame +575/+974. C's switch peak exceeded B by 935 µs. Keep A as default. Reopen after reducing setup spikes, the packed-column handoff or active solver costs. No inference about production GPU, repeatability or a larger population. [Sustained solver results](#e--sustained-solver-tails) concern a different load.

[Slime crowd](../../../tests/test_slime_crowd.gd) checks entry with a swimming leader and exit at two radii, no ordinary landing in deep water and rejection of an unsupported edge. Full bodies keep the original water configuration. [Physics LOD](../../../tests/test_slime_physics_lod.gd) rechecks stepped goals, clearance and a same-row size change. The two generated checks and both isolated tests passed 4/4, including return on removal and fresh-world restore.

### D · Fixed processor fields

The [query cache](../../../engine/modules/slime_jolt/slime_ecs.cpp) computes [lake access](../../../engine/modules/slime_jolt/lake_processor.cpp) and [meadow access](../../../engine/modules/slime_jolt/meadow_processor.cpp) on misses. Cache identity still includes every field permission, including IDs beyond 63. Save only checked schema IDs, exclusion bits and eligibility. Each call resolves the current generation, group, owner and columns. A later school or behavior declaration extends existing swan exclusions. The optional range reader still falls back to the local position in actor order and exits at the first hit. Dynamic caller-selected fields in generic timers remain parameters.

[Focused test](../../../tests/test_lake_fields.gd) enabled SLIME_ECS_LAKE_LOOKUPS=1 and checked the same executable with SLIME_ECS_LAKE_RESOLVE=runtime as positive control. Scalar, grouped and padded koi each made 252 fixed lookups during execution on the dynamic path and zero on compiled queries, with compilation totals 21, 21 and 39. The swan plus range case went from 104 to zero after 21 at compilation. The test includes late declarations, swap, relocation, denied write, stale handle and broad writer. [Native store](../../../tests/test_native_ecs.gd) tests 1/10/100 regions, cached permissions, row movement and restore. [Mixed lake](../../../tests/test_biome_lake.gd) also checks sensor-independent wake, inclusive range, first-hit exit, wrong-region denial and swan relocation.

[Fixture](evidence/lake-fixed.gd.txt) and [raw segments](evidence/lake-fixed.json) used engine `C823667714D8`, seed 2485, headless fixed 60 Hz. Both counters and solver probes off. Keep grouped koi, native views, local food and script sensors. Warm a separate mount for 60 steps and the measured world for 120. Measure one 720-sample segment per path. Idle samples average 64 callbacks. Other samples are individual callbacks. Setup and teardown include the host and world. Dense repeats the animals eight times without the static trees. End hashes agreed across all five routes in each case.

K0 and K compare dynamic and compiled resolution with local swans. S uses the compiled swan writer with the ordered local range read. R0 and R compare dynamic and compiled resolution with both swan operations. K0/K allocate 44032 B for IDs and columns and 240 B for three inline lake plans. S/R0/R use 59392 B and 400 B for five plans. Each query reserves 80 B on this build, even in the dynamic control. This excludes container overhead. Times in µs.

| Load | Path | Setup | Callback mean | P50/P95/P99 | Teardown |
|---|---|---:|---:|---|---:|
| idle | K0 | 93931 | 2.288 | 2.203/2.547/4.281 | 1201 |
| idle | K | 93821 | 2.271 | 2.203/2.438/4.109 | 1175 |
| idle | S | 99702 | 2.259 | 2.203/2.359/3.625 | 1255 |
| idle | R0 | 93129 | 0.899 | 0.875/0.922/1.281 | 1116 |
| idle | R | 94751 | 0.893 | 0.859/0.938/1.500 | 1105 |
| mixed | K0 | 92728 | 126.218 | 121.000/153.000/231.000 | 1197 |
| mixed | K | 93584 | 122.200 | 120.000/132.000/187.000 | 1172 |
| mixed | S | 93703 | 133.657 | 121.000/211.000/230.000 | 1175 |
| mixed | R0 | 93336 | 123.267 | 121.000/135.000/174.000 | 1294 |
| mixed | R | 92699 | 124.097 | 121.000/138.000/195.000 | 1163 |
| dense | K0 | 14387 | 850.368 | 828.000/1000.000/1228.000 | 1667 |
| dense | K | 14771 | 855.746 | 829.000/1014.000/1297.000 | 1695 |
| dense | S | 14268 | 866.892 | 843.000/1015.000/1248.000 | 1665 |
| dense | R0 | 14584 | 866.239 | 840.000/1049.000/1327.000 | 1654 |
| dense | R | 14078 | 858.026 | 835.000/1003.000/1198.000 | 1800 |

Mean delta / median matched-step delta, later path minus earlier path in µs.

| Load | Resolution K−K0 | Resolution R−R0 | Writer S−K | Range R−S |
|---|---:|---:|---:|---:|
| idle | -0.017 / +0.000 | -0.006 / -0.016 | -0.012 / +0.000 | -1.366 / -1.344 |
| mixed | -4.018 / +0.000 | +0.831 / +0.000 | +11.457 / +1.000 | -9.560 / +0.000 |
| dense | +5.378 / -1.000 | -8.213 / -4.000 | +11.146 / +13.000 | -8.865 / -8.000 |

Resolution satisfies the fixed-access contract. Costs vary by load. No general time gain claimed. Keep swan motion off. The range reader saves idle work but the dense writer adds 13 µs at the median matched step and consumes another chunk. Require lower active writer and total storage cost with equivalent mixed traces before reconsidering it. Dynamic mode is a same-build diagnostic control only.

With SLIME_ECS_SWAN_MOTION=1 and the lookup counter enabled, `./verify.ps1 native_ecs lake_fields biome_meadow biome_lake` passed **4/4** on the rebuilt binary. A separate `test_biome_lake.gd -- --lake-play` passed both seeds, including the 980-step removal/recovery trace, boarding, release and jellyfish interruption. The invalid-filter case intentionally uses the local fallback. All timings above exclude instrumentation.

### F · Integrated handoff

Use the [compiled lake checks](#d--fixed-processor-fields) together with [koi parity](#d--koi-fields) and the [generated crowd](#e--generated-comparison). The timed six-adult movement uses fixed targets. In a separate part of the [mixed regression](../../../tests/test_colony_crowd.gd#L155) one adult executes its real Travel decision for the last fruit while five peers approach the lit fire. The retained handle becomes invalid after the player's successful claim. The failed packing action yields neither cargo nor a second deadline. The next AI call abandons the item. A hidden plot regrows exactly once and a departing member loses its cage, occupancy, row and query membership. The mixed rerun passed live_pursuit, one_harvest, lost_claim, empty_plot, single_yield and removal. [Role, return and restore](#e--live-control) use an independently generated resident to exercise both devices and save owners. The [capture](evidence/live-capture.gd.txt) shows the camera and HUD switch on the temporary Slime / 同行接管 board. Foreground overlap limits visibility near the switch. The two clips decode at 0, 0.6 and 1.4 s. The post-switch trajectories differ by design.

On takeover the AI stops submitting movement for that actor. A successful motor submission bypasses the old direct move. The active [resource owner](#b--checked-resource-transfers) commits membership once and the [five searches](#b--ordered-local-food) use its current index. The explicit comparison switch can still select the full scan in a fresh run. No parallel writer or reference scan runs on the normal path. See the [lean review](lean-review.md) for retained boundaries and the [generated regression](../../../tests/test_colony_control.gd) for release and failure behavior.

After replaying the affected cases, `openspec validate evolve-slime-ecs-v4 --strict` passed with the new processor requirement and the [six original findings and four follow-ups](lean-review.md).

### F · Ownership and reuse

Freeze the [original inventory](#2-module-integration) and compare the working tree at the [compiled-query handoff](#d--fixed-processor-fields) with [A](#a--before-changing-resource-callers). Use the same pair keys on both sides. No module retired. The [owner, trigger and release map](#5-frozen-ownership-scope) remains current except for M16. The original 55 production owners are covered by A, [B](#b--checked-resource-transfers), [actor handoff](#c--actor-phase-and-delivery-clocks), [family decisions](#c--animal-family-decisions) and the [remaining owners](#c--underground-flight-crops-and-the-world). M50's route gate is tracked independently below. Management concerns authority and lifetime, including who recovers from failure.

M16 now has a real caller, [Colony](../../../scripts/slime_forms/colony.gd). On an enabled outing the resident keeps identity, schedule, life, bag and saved role. [ColonyMotion](../../../scripts/slime_forms/colony_motion.gd) binds its current motor before decisions, runs admission and movement after decisions and returns the device without replacing the cage and invalidates the binding on detachment, exit or world replacement. Only [ControlTransfer](../../../scripts/slime_forms/control_transfer.gd) moves device authority after validating both bindings. Failure leaves the current device in place. [Generated handoff](#f--integrated-handoff) covers the additional owner. This gives **55/55** on the unchanged production roster and **56/56** across supported live configurations. The default still runs 55. Carry all nine newly in-scope M16 pairs as uncredited in the expanded reuse figures. The original fixture received no production credit.

#### Fragmented writes and searches

[Transfers](#b--checked-resource-transfers) moved **22/22** sites to Resources. Sixteen ordinary edits, five restore edits and one rollback across eleven scripts now leave **zero external writes**. The [alias and mutation guard](../../../tests/test_pickup_ownership.py) passed again 2/2 including the scan of current scripts, tools and tests. This covers the specified syntactic forms. Arbitrarily computed dynamic property writes remain a static-analysis limit.

| Flags | Removed work and remaining owner | Evidence and reason to reopen |
| --- | --- | --- |
| D2 M10, M11 | Outing and home care no longer edit membership. They decide private cargo, meal turns and effect order. | [Dinner and both claim orders](#b--checked-resource-transfers). Recheck if a new holder can preempt a turn. |
| D2 M13, M18, M20, M21 | Foraging, meadow, forest and wetland commit through one checked holder. Keep burrow recovery, catch, bear reach and beaver leases local. | [Current-generation claims](#b--occupancy-and-action-order) and [wetland](../../../tests/test_biome_wetland.gd). Reopen for new transports, reach changes or interrupted claims. |
| D2 M37, M38 | Mill and craft actions delegate withdrawal and publication. Recipes and worker handoffs remain site-specific. | [Regional jobs and crafts](#a--before-changing-resource-callers). Reopen if production starts settling through another owner. |
| B1 + B3 M10 | Replace traversal and ad hoc availability with ordered candidate collection and current eligibility. Outing keeps player origin, last equal, ripe fruit and two sight lines. | [Food index](../../../tests/test_food_index.gd) and [live harvest](#f--integrated-handoff). Recheck on cadence, cargo or leader changes. |
| B1 + B3 M13 | Same provider. Foraging keeps local burrow bounds, rabbit distance, cover and clear path. | [Foraging](../../../tests/test_foraging.gd). Recheck if den space or cover changes. |
| B1 + B3 M18 | Same provider. Meadow preserves protected berries, height, burrow separation and ray. | [Food index](../../../tests/test_food_index.gd). Recheck on new protections or terrain tests. |
| B1 + B3 M20 | Same provider. Bear uses shared edible fruit filtering, first nearest and a current claim before contact. | [Occupancy and action order](#b--occupancy-and-action-order). Recheck if diet or sight changes. |
| B1 + B3 M22 | Same provider per active school origin. Lake keeps floating eligibility, 1.25 m range and first equal. Reuse ends with the update, including repair. | [Mixed lake](#d--fixed-processor-fields). Recheck for a new school origin, range or sample phase. |

This accounts for **8 + 5 + 5 = 18/18**. The five B1 operations enumerate cells and order local hits. The five B3 operations validate membership and availability for selection. Each call may perform both. This counts **five** retired searches, never ten time savings. [Scaling and retention](#b--ordered-local-food) verified **5/5** on the active path, with zero scanned rows at up to 2,048 distant pickups. A retained handle must pass generation and ownership again. Restore M05 and rollback M15 share the contract without adding flags. Global quota, physics, load and save traversals serve separate questions.

#### Counting rules and limits

Each cell is a module/capability pair. Use the inventory codes below as a compact, reproducible lower bound. For the baseline, include only the **bare** occurrences of the listed codes for the specific common fact or operation named here. Verify against [public service entry points](#1-public-systems), [caller map](#5-frozen-ownership-scope) and the running handoffs above. An unlisted bare use alone proves neither uniqueness nor removal. Keep partial, conditional and unclassified observations in the denominator unless explicitly excluded. A qualified fact gives no credit to the consumer's other computations.

| Area | Authoritative facts credited at A | Shared operations credited at A |
| --- | --- | --- |
| Lifetime | A1 A2 A3 A5 A6 A7 A8 · handles, leases, owning region, due state, deadline, journal record and counters | A1 A2 A5 A6 A7 A8 · identity validation, release, schedule, deadline dispatch, save boundary and accounting |
| Decisions and bodies | B1 B4 B5 C5 · indexed position, perception sample, surface and current body | B1 B4 B5 C1 C2 · candidate query, perception, surface query, selector and action dispatch |
| Resources | D1 D3 D5 D6 · item, capacity, site order and plot | D3 D5 · capacity checks and site delivery |
| Environment | E1 E2 E3 E5 · emitted segment, exposure, water sample and weather | No baseline credit for local responses |
| Presentation | F1 F3 F4 · view lease, pose lease and residency | F1 F3 F4 F5 F6 · binding, pose scheduling, residency, particle and voice allocation |

For both measures add the 18 flags plus D2 M05/15/32/34. These four additional relationships cover restore, rollback, the resource provider itself and [seated plot membership](#b--crop-notifications). D1 item identity was already shared. D2 requires a single membership writer. B1 uses the owner's current indexed population and B3 its current eligible order. For computation alone add E1 M41 for the [combined heat read](#b--heat-snapshot) and E4 M09/41 for the [common oil reaction step](#c--life-and-metabolism). Do not count the heat sample twice for ignition or the notification twice for growth.

| Measured lower bound | Frozen 55 before | Same 55 after | Expanded 56 after | Expanded uncredited |
| --- | ---: | ---: | ---: | ---: |
| Shared data | 187/426 | 209/426 | 209/435 | 226 |
| Shared computation | 150/365 | 175/365 | 175/374 | 199 |

Data retains every observed dependency, including those used by dedicated decisions. Computation excludes exactly the 61 original `=` operations in both periods. The following keys expand **only** to their marked rows in section 2. No unobserved cross-product is inferred.

| Dedicated operation keys | Distinct contract | Reopen when |
| --- | --- | --- |
| B2 B3 B4 B6 | Site, home and territory constraints, station or stick selection, species senses and action-specific ray origins | An identical space, ordered predicate and sample phase are required twice |
| C1 C2 C3 C4 C7 | Alerts, attack or play phases, flight or swimming, formations and player life rules | Inputs, interruption order and clocks become interchangeable |
| D4 D5 D6 | Local permission, recipe, digestion, bush, tree or fire supply semantics | A second consumer needs the same permission or due event |
| E1 E4 | Volcanic contact and regional environmental responses | Source exclusions, geometry and timers agree |
| F2 F3 | Specialized follower visibility and mounted or species pose cadence | Lease, wake and delivery rules converge |

Residuals are the exact complement of the lists above. They include seven historic conditional pairs, nine new M16 pairs and remaining partial uses such as independent phase, steering, visibility and occupancy rules. Their unverified common portions earn zero. Dynamic registration, packed transport, dormant sensors, proposed order clocks, full-body batch proposals and disabled swan writes add nothing. Position projections expire at the next step or detach, heat bounds at the next field, pose leases on release, saved keys on reconstruction and plot seats on committed withdrawal or thaw. Keep [earlier negative results and restart conditions](design.md#optional-experiments).

#### Independent execution checks

For **native simulation batches**, assess four multi-member or multi-order updates on their active paths. Registered [M22 koi](#d--koi-fields) and [M32 loose pickups](#a--before-changing-resource-callers) execute in batches. [M23 swan motion](#d--shared-lake-motion) and [M36 detached order settlement](#c--single-actors-and-production) retain their local processors. **2/4**. For **simulation without a bound view**, assess three lifetimes requiring a release test. [M13 burrow replenishment](../../../tests/test_meadow_hunt.gd#L42) releases the rabbit and [M36 orders](../../../tests/test_region_jobs.gd) progress across worker replacement. [M22 koi](#d--fixed-processor-fields) still require current bindings. **2/3**. Hidden plots and invisible rigs alone confer no release credit. Other paths remain outside these two sampled denominators.

### F · Full verification

The first gameplay batch containing [bridge_camera](../../../tests/test_bridge_camera.gd#L142) failed after space_slime. The two-case batch and an isolated diagnosis both found **12** snow conifers with World alone. All bridge contacts, sight lines, stair turns and headings passed. The previous [historical camera fix](integration.md#L68) covered different owners. The newly populated highland exposed a missing layer at [regional mount](../../../scripts/biomes/snow/region.gd#L34), independent of control transfer. The new [snow assertion](../../../tests/test_biome_snow.gd#L178) failed first. Apply SOLID_WORLD on mount, matching forest and wetland. Keep all transforms, geometry, world contacts and camera tuning. `./verify.ps1 biome_snow highland_entry space_slime bridge_camera tunnel_camera tunnel_side primitive_guard` passed **7/7**.

[Visual replay](evidence/snow-camera.gd.txt) uses the first generated conifer in play_test, seed 2485, fixed 60 Hz and an identical 108-step orbit. Tree blocking the center ray fell from 40 steps to zero. The four sampled player centers matched. At tick 54 the camera arm contracted from 4.568 to 2.119 m. Both versions of the [temporary review](../../../screenshots/temporary/ECS/20261230-101913-雪区树干镜头) show the same three orbit angles. The player is visible after correction. Both clips have 36 frames at 20 Hz. Seeking to frames 0, 9, 18, 27 and 34 matched sequential decoding. Visual check only.

[Abbey return](../../../tests/test_abbey.gd#L21) and [first market leg](../../../tests/test_kingdom_depths.gd#L34) reproduced the [pre-edit endpoints](#existing-integration-failures) exactly in a diagnostic copy. Added observations only to _walk before its unchanged 0.16 m check. Same clock, controls, endpoints and 1,100-tick cap. Both commands failed. Walk and surface multipliers remained 1.0 and stride size −0.25. Neither actor stopped moving.

| Leg | Remaining m at zero-based tick 700 / 800 / 900 / 1000 / 1099 | Final city-local XYZ | Last 99 steps gained |
| --- | --- | --- | ---: |
| Abbey ascent | 7.335 / 6.116 / 4.908 / 3.698 / 2.493 | (−11.30743, 2.202265, −12.50766) | 1.205 m |
| Market descent | 14.853 / 12.666 / 9.686 / 6.616 / 3.578 | (−0.055283, −2.636043, −13.88263) | 3.038 m |

Abbey reached all seven preceding goals, including descent in 546/900 ticks. Market starts 29.72 m away. The current profile does not cover these two distances within the allotted steps. Later checks in each route remain unverified after early return. No extra run action, altered gait, different initial position or raised timeout.

The user confirmed on 2026-12-30 that the current gait and input must stay in place. Record abbey and kingdom_depths as technical acceptance blockers. Retain the two failures and leave 6.4 open.

#### Full suite result

`./verify.ps1` on the rebuilt engine, with SLIME_REQUIRE_ACTIVITY_STEPS=1 and SLIME_PROBE_TIMING=0, exited **1**. Python ran 228 tests with 4 skipped. Localization, resource, documentation and both scene checks passed. Godot passed **216/220** in 115 launches over 2,945.55 s. [Settlement routes](../../../tests/test_settlement_routes.gd) passed with the original camera limits. Colony control, generated crowd, physics LOD, drivers, native ECS and lake fields passed in the suite.

| Failed case | Disposition |
| --- | --- |
| bridge_camera | Confirmed layer defect, repaired during the run and verified on the original route in the 7/7 group above. |
| abbey, kingdom_depths | Pre-existing failures reproduced both in the full run and with position sampling above. Both block acceptance. |
| water_menu | The full runner retained only PASS_water_menu=false. An instrumented copy passed including a jump delta of (0.112039, 0.261671, −0.000762) m. Unmodified water_menu and world_occlusion passed 2/2. The [menu regression](../../../tests/test_water_menu.gd) now labels stone switch, pickup, water switch, menu handoff, jump page and motion separately. It passed 1/1 with those diagnostics. Keep the original wall clock, 1280×720, inputs and displacement limits. Initial cause unresolved. |

These focused results do not convert the original run into a clean pass. No combined corrected total. Keep technical and user acceptance open.

Final `./verify.ps1 -Quick` after the layer fix and menu diagnostics passed. Python ran 228 tests in 74.248 s with four skips. Localization reported 18 keys without static references and zero errors. No documentation drift. Both scenes current. The [strict OpenSpec check](tasks.md) remains a separate gate from the required clean full run.
