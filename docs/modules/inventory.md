---
owner_files:
  - scripts/slime_forms/resources.gd
  - scripts/activity/spatial_index.gd
  - scripts/activity/dense_cell.gd
  - scripts/activity/production.gd
  - scripts/activity/remote.gd
  - scripts/activity/deadlines.gd
  - scripts/activity/environment.gd
  - scripts/slime_forms/crop_plot.gd
  - tests/test_activity_services.gd
  - tests/test_background_simulation.gd
  - scripts/slime_forms/pickup_card.gd
  - scripts/slime_forms/pickup_light.gd
  - scripts/slime_forms/pickup_prompt.gd
  - scripts/slime_forms/world_guide.gd
  - scripts/slime_forms/oil_reaction.gd
  - scripts/slime_forms/oil_settings.gd
  - scripts/slime_forms/oil_view.gd
  - scripts/slime_forms/campfire.gd
  - scripts/slime_forms/build_menu.gd
  - scripts/slime_forms/storage_menu.gd
  - scripts/slime_forms/build_sites.gd
  - scripts/slime_forms/family_heat.gd
  - scripts/slime_forms/heat_field.gd
  - scripts/slime_forms/cargo_physics.gd
  - scripts/slime_forms/cargo_view.gd
  - scripts/slime_forms/fall_damage.gd
  - scripts/slime_forms/inventory_hud.gd
  - scripts/slime_forms/inventory_slot.gd
  - scripts/slime_forms/item_data.gd
  - scripts/slime_forms/item_table.gd
  - scripts/slime_forms/colony.gd
  - scripts/slime_forms/colony_view.gd
  - scripts/slime_forms/companion.gd
  - scripts/slime_forms/foraging.gd
  - scripts/slime_forms/forage_view.gd
  - scripts/slime_forms/survival_catalog.gd
  - scripts/slime_forms/survival_crops.gd
  - scripts/slime_forms/survival_journal.gd
  - scripts/slime_forms/survival_snapshot.gd
  - scripts/slime_forms/survival_slot.gd
  - scripts/slime_forms/start_menu.gd
  - scripts/slime_forms/menu_island.gd
  - scripts/slime_forms/ember_coast.gd
  - scripts/slime_forms/ember_family.gd
  - scripts/slime_forms/ember_type.gd
  - scripts/slime_forms/survival_world.gd
  - scripts/slime_forms/saved_weather.gd
  - scripts/slime_forms/body_processing.gd
  - scripts/slime_forms/homestead.gd
  - scripts/slime_forms/garden_view.gd
  - scripts/gen/slime_kiln.gd
  - data/gameplay/carry.tres
  - data/gameplay/den.tres
  - data/gameplay/growth.tres
  - data/tables/plants.tres
  - data/tables/harvests.tres
  - data/tables/habitats.tres
  - data/tables/recipes.tres
  - data/tables/structures.tres
  - data/visuals/models.json
---

# Course inventory

F3 → Audio groups interface, inventory, gathering, growing and crafting sounds separately. UI and bag feedback stays centered. Collection plays at the pickup, processing at the body or soaking seed, and cultivation at the planted bed. Only successful transactions play acquisition or product sounds. See [audio controls and recordings](../../assets/audio/README.md). Run `./verify.ps1 action_audio space_bag homestead`.

`resources.gd` owns pickup, consumption and release. After a transaction it updates the player's load and emits `inventory_changed(summary)` with the same read-only snapshot. The HUD calls `inventory_summary()` once at startup. The kiln uses `consume_carried` to take a complete recipe or leave inventory untouched.

The pickup grid stores local positions in dense rows. Always resolve the current handle after a move or swap. Reach and highlights share the same distance sample. Recheck loose ownership and line of sight before taking an item. A tie still goes to the last eligible item in `loose`. Only the highlight channel sleeps outside its 6 m radius. Preserve water contact and soaking in the physics step.

The native pickup pass processes the selected indices in order after input. It refreshes existing water centre requests only. Registration, rest transitions, offset meshes and hydration retain their script handlers. The nearby query retests membership and world rays against the current body. Set `SLIME_NATIVE_PICKUP_STEP=0` for the reference path. Run `./verify.ps1 floater_batch floater_sleep survival_transactions` with `SLIME_REQUIRE_ACTIVITY_STEPS=1` to require the native pickup checks.

Live plots use [CropPlot](../../scripts/slime_forms/crop_plot.gd). Reading `wait` computes remaining work from the game clock. Setting it replaces the event in the [deadline queue](../../scripts/activity/deadlines.gd). Save only work and duration, then rebuild deadlines when loading. An empty bed reference is null. Visual sampling shares a read-only gameplay snapshot with pickup lighting. Run `./verify.ps1 activity_services background_simulation survival_journal companion_outing phase_two_inventory campfire_dinner`.

`data/gameplay/carry.tres#carry_slots` allows eight items from Phase 2. Phase 1 retains its five-item limit from `data/world/training_course.tres#carry_slots`. All courses still check `data/gameplay/carry.tres#capacity_ratio`. Cargo physics includes every item. The gel shader draws up to eight individual items or one backpack. Fall damage retries a blocked resize. Death drops the load. In survival, reaching zero volume revives the player at the checkpoint with 20 volume and the current cap.

In Phase 2 and survival, Tab opens the transparent 3×3 grid. Hover over an item for its details and direct recipe outputs. Drag between outer slots to move or swap. The life core stays fixed. Tab or Esc cancels a drag and closes the inventory. The grid packs in pickup order until the first manual move. The HUD then tracks positions using `summary.ids` until the bag empties. New pickups fill the first gap. The original pickup order still governs processing, release and storage. E uses the kiln. Energy is current and maximum volume multiplied by 100. Run `./verify.ps1 phase_one_resources phase_two_inventory phase_two_kiln`.

The [island cargo prototype](slime.md) has its own single-ball interaction.

The [form table](forms.md) supplies the outer slots' background color and
slot limit. The lower of the course and form limits wins. Existing overflow
stays accessible. Empty slots beyond the limit are dimmed and reject drops.
Cargo volume counts against storage space. Only its mass affects displacement
physics because the cargo is inside the body.

## Island survival

The survival course enables eight fixed positions in `resources.space_bag` before building the HUD. Tab shows these silver slots next to the player grid. Each item stays in exactly one bag. `exchange_space_item` checks incoming capacity after accounting for the outgoing item, then updates the load once. Only `carried` feeds player physics, recipes and death drops. Run `./verify.ps1 space_bag form_inventory phase_two_inventory survival_transactions`.

F5 in the editor opened by `run-slime.bat` starts `play_test`. In survival the teleport and test drop shortcuts are disabled.

### Survival journal

The playable title and window display **Slime** in both languages. The internal project identifier stays unchanged to preserve `user://`. A separate viewport runs a fixed nursery island with the gameplay terrain, Crest sea and Ember sunset renderer. The sun stays at dusk while the wind, clouds and waves advance. The island has no player or storage. Its juveniles use the same household limit, companion materials, behaviour tree, social invitations and play decisions as survival. Their actions are independent of save progress.

In normal survival play the selector opens before constructing the world. It checks the envelope, version and summary to display slots and prioritize the landing. Selecting a slot releases the title island and its viewports. A static loading page keeps gameplay 3D rendering disabled while the world loads. The window draws once and refreshes on resize or language change. The loading scheduler keeps running without a menu frame cap. Water queries can submit GPU work with the window viewport disabled. Retry and exit restore normal drawing. After construction the journal reopens the slots with the full snapshot validator, including backup recovery. A failed restore rebuilds the title island and reopens the selector. The validated landing determines which nearby models and water support must be ready before unpausing. Entry restores gameplay rendering, the sun and cloud shadows. Run `./verify.ps1 living_title nursery island_lighting survival_journal` to observe the nursery and check the handoff.

The start menu holds gameplay paused. Continue selects the newest readable slot. Select save opens any available slot. New game creates a checkpoint in the chosen slot and requires confirmation before replacing existing data. Exiting the menu leaves all slots untouched. Language, game volume and camera sensitivity are shared across slots.

F9 pauses survival and opens the journal. Save now writes the active slot, as do the 60-second active play timer, normal window close and return to the menu or region editor. The nine goals can be met in any order. Taking a delivered berry does not undo that milestone. Completing every goal leaves the island playable.

The three files are `user://survival.save`, `user://survival_2.save` and `user://survival_3.save`. Each holds a versioned JSON checkpoint with an integrity digest. Save validates a temporary file before rotating the prior valid copy to `.bak`. Slot 1 can read the original journal, using file modification time for sorting and fresh defaults for missing world state.

Continue rebuilds both bags and their slot order, player location and view, den and placed facilities, supplies, crops, kiln, residents, traveling cargo, learned forms, mill culture and resonance progress. The world record includes time and weather, wild resources, drops, harvested plots, site visits, production and guard progress. Destruction, ongoing body processing and transient effects reset. No offline growth is simulated.

Region trials, scripted replays and headless checks skip the live slot. Run `./verify.ps1 survival_journal` for an isolated round trip, corruption recovery, language switching and replacement.

### First crossing and first birth

Before the first crossing, take a Sunberry on the left. Look for chia near the lake on the right. Q releases a carried seed. Three uninterrupted simulation seconds in water turn a loose seed into one edible chia gel. Picking it up early resets soaking. C eats the displayed gel even at full volume. Carrying or building with it leaves digestion inactive. For first Water evolution, carry one uneaten gel to the home station and press E. E also controls splitting at the den. See [Water learning](forms.md) for costs.

1. Cross the narrow gap as Water with W and Ctrl. E gathers clay on the left and sunberries on the right. C digests one nearby or carried berry. Return with S and Ctrl. The left lane beyond the breakable wall also has berries.
2. Near the kiln press E to fire clay and E to take the shell. Use E at the nest to install it, then E to leave one carried berry. The resident feeds itself.
3. Start at 80/100. At 100 volume press E at the den to raise the limit to 180. E previews a split, E confirms and N postpones. The leader can raise three residents. Each split requires at least 100 volume. The child receives 35 and the parent keeps at least 65.
4. I cycles [adult companions](../design/civilization.md#第一次分裂与同伴分工) at the original den. E prioritizes nearby loot and passes ordinary overflow to a nearby companion. With no pickup in reach, E retrieves the last item subject to normal capacity. All ordinary adults have one slot. The space bag remains separate.

Guidance ends after the first birth. Press E for subsequent births. Children take turns at the bowl. The one that just ate yields to hungry siblings for ten seconds. A meal already in the pool is eaten in small bites. Once all residents reach their growth limit, the bowl shows “Fully grown” and E leaves carried berries untouched.

Snapshots store the traveling adult's birth index and up to one item. Verify with `./verify.ps1 companion_outing survival_journal`.

### Home workers and foraging

On the survival terrace, turn left from spawn and look past the nest. The bush grows one berry every 30 seconds after harvest. A nearby rabbit alternates late and early starts. It can also eat ordinary loose berries settled near the burrow. A pursuing fox can interrupt its bite without consuming the fruit. Approach before it finishes eating to scare it back into its burrow. Without a sac, the oldest adult brings one berry to the empty leaf. E collects it through normal bag checks, then C can eat it. A full bag leaves the reserve untouched.

Home workers prefer the original sac and dish, otherwise the closest placed sac or dish within six metres of the den. Storage limits apply. A delivery keeps the same pickup in its source until arrival. Taking it or filling the dish cancels service. Only berries from the sac supply the empty bowl or nutrient pool while juveniles remain. The player’s bags are never used. Verify with `./verify.ps1 home_berry_care homestead`.

Tune rabbit movement under `data/gameplay/companions.tres#foraging`. The two original patches refill every 12 seconds up to six loose berries including releases and death drops. Exclude the contested fruit, transport, leaf and fruit still on independently regrowing plants. Pod delivery follows the harvest through storage, milling and mixing. Entering the den or successfully depositing the harvest in the bowl or pool grants credit once.

### Oil fruit

For [vegetation contact](islet-environment.md#vegetation-contact), use `field.add_flame` for direct contact with a steady flame. `field.add_segment` contributes only to actor damage. This keeps the dinner spark out of vegetation and lets burning grass harm actors without bypassing the plant spread delay.

C uses the displayed target. Primitive keeps chia gel priority. For berries and oil fruit, the nearest reachable loose food wins, then the most recently carried eligible item. Collect-only fruit requires E first. A changed target or owner cancels the press. Transport and storage have no digestive effect. Oil fruit grants its nutrition once up to the volume cap, even if growth is zero. A blocked required resize or active oil meal keeps the fruit intact.

The late pass in `family_heat.gd` snapshots all flames before resolving contact. Register sources with `HeatField.GROUP` and implement `emit_heat(field)`. Independent targets join `HeatField.RECEIVERS` and implement `sample_heat(field, delta)`. Call `field.sample(self, center, radius)`, then pass the strongest external power to a persistent `HeatField.Exposure.step(delta, field.power, field.settings)` and apply the returned loss. Zero power cools the target. Submersion alone leaves oil and fire intact. Run `./verify.ps1 fire_damage`.

Each actor owns one `oil_reaction.gd` instance configured from `catalog.oil_reaction`. The late survival pass calls `resources.step_oil(delta)` once per eligible physics step, adding the local contact point and sampled body RID for live contact. It advances digestion and existing burns before checking ignition. The player takes damage through the normal pending damage queue. Only exposed film ignites, once per meal. Leaving Primitive spends the film and ends burning. Resizing preserves progress. Burnout leaves scorch until death or reset. A direct Water whip or marble hit rinses an exposed or burning home companion before damage. Run `./verify.ps1 oil_digestion chia_gel water_combat`.

### Settlement discovery

The six valley sites, including the harbour pier, share one world-space key in play. Preview creates no key. Survival play omits automatic objectives, control lists and instructional banners everywhere, including trials. Keep player-requested confirmations, action errors, save failures and vital status. Valley interactions other than pickups show only the current keyboard binding. The mechanics below are implementation notes.

In play, the name follows the eligible pickup while its current keyboard binding and action stay fixed below and right of center. This includes pickups an accompanying adult can take. The prompt fades in over 0.15 s and out over 0.10 s. Target changes preserve opacity. A fading prompt no longer claims the valley key. Station interaction retains priority. Personal collection commits immediately, then the mesh travels inward and the jelly surface rebounds.

Tab opens the backpack. Select the World guide tab to see the latest discovery. Switching tabs keeps the guide filters and selection until the panel closes. Successful pickups and body processing outputs record one `item/<kind>` entry per kind in the save's visited list, including released and consumed items. The first acquisition shows a four-second card on the right with the item's use and any newly learned buildings. The guide numbers the active catalog by sorted item ID. Food and drink, crops, materials, equipment and treasures each show discovery counts. Filter a category by discovery status. Undiscovered entries hide the icon, name, description and products. Tab or Esc closes the guide.

The nearest reachable pickup takes priority only if it fits. Use the same range, sight line and capacity checks as collection. For a kiln or mill, preview the last cargo item’s actual release path and velocity and check the receiver. Show the jump key only on the seam and the back key only while hooked at the pier facing the crane. Contact and stepping interactions need no key. The workshop animations convey progress. Keep ingredient descriptions free of instructions.

### Mill village

Push the banded roller between the two fields to its stop. Pick up the oats with E. Face the grinding stone under the shed beside the windmill and spit the oats with Q from just outside the stone. The miller turns toward the mill and the runner spins for 2.4 seconds. Pick up the oatcake with E or eat it with C in primitive form. Walking past the stone preserves cargo. The roller resets after the oats are removed from the ground and the slime spends 45 seconds away from the field.

The covered drain between the two grain stores contains mill amber. It occupies a cargo slot and is a collectible with no recipe.

### Valley workshops

Each workshop leaves one physical treasure for E to collect. An uncollected reward blocks further output. Once collected, the log, seam, net and seals reset after 45 seconds spent more than six metres away. The kiln can take another clay after collection. These five treasures have no crafting or feeding uses.

| Site | Action | Pickup |
| --- | --- | --- |
| Timber | Push the log along its rails into the saw and wait for the cut. | Pine resin |
| Pottery | Collect clay by the basin, face the burning kiln and use Q to spit it into the opening. This consumes one clay. | Glazed ring |
| Mine | Jump on the copper seam between the rails and land on it. | Native copper |
| Harbour | Stand on the gold line at the pier head, face the crane and back away along the deck. | River pearl |
| Ruins | Walk from the single diamond to the double diamond on the dry ledge without leaving it. | Lock token |

### Harvest, processing and home

Use E to take one ripe item. Wheat grows by the ramp, chia near the return route and fungi on the sheltered side. Wild fungi supply a mushroom and mycelium separately. Both must be picked before renewal. Approach from the side of the item you want.

| In water form | Result |
|---|---|
| Roll with a stone and three berries or a grain | Pulp (30 points) or flour (10). The stone stays in the bag. Switch to stone to transport ingredients intact to the ramp. |
| Carry a chia seed for three simulation seconds | Gel, including during travel |
| Turn or tumble with pulp and flour, or gel and mycelium | Mash (40 points) or substrate |

Processing uses relative cargo motion. While rolling on the ground, grinding combines surface roll with sliding between the stone and its ingredients. Only the strongest pair counts per step, capped by horizontal travel and weighted by proximity. Each mixing batch measures turns during continuous travel, capped at one revolution per second. Slowing to 0.45 m/s or less resets its heading. No processing action is required. Processing and digestion continue in the bag and build menus and pause in the survival journal. A different form suspends work. Losing a selected ingredient or tool cancels its batch.

- E installs a fired shell or deposits food at the bowl.
- B opens the building list for nests, storage, pools and mushroom beds. Use E at a sac to store or retrieve items through its panel. Use E to harvest mature mushrooms.

### Controls and local map

Open [PlayerBindings.tres](../../data/PlayerBindings.tres) in the Inspector. Bindings apply at launch. M toggles a north-up 48 m terrain map. The arrow shows camera direction and the house marks the original den when in range. E handles the station, split confirmation, pickups and resonance tasks, then the nearest eligible kiln or home facility. Scripted actions for individual facilities have no default keys.

### Free placement

B opens Build while simulation continues. Build, inventory, the form station and F3 menus are mutually exclusive. They reserve the pointer for UI without stopping movement, fire damage or AI. Click a row or press 1–8 to select a campfire, gel nest, storage sac, mushroom bed, feeding bowl, nutrient pool, bounce pad or nap mat.

Only learned recipes appear. Their original number keys stay fixed. Build sites record `build/<id>` in the world's visited list once all distinct cost items are known and prerequisite facilities have been built. The free campfire starts learned. Original home installations and placed facilities both count. Restore silently reconciles facilities and items after loading the backpack, space bag, home and site storage, and the traveling companion’s cargo. This includes legacy slots without pickup records. See [building discovery](../design/civilization.md#建筑配方的发现).

The panel shows the selected facility's use and updates the carried / required count from the backpack. Placement still checks full costs. The pool upgrades a placed bowl. Both nursery items cost one gel each and must be within 6 m of the original den. Children use them on their own. Run `./verify.ps1 build_menu survival_journal nursery` for discovery, persistence and a three-child replay.

Point at dry, flat ground within 6 m of the player. The preview turns green for valid placement and red otherwise. The panel shows only the learned buildings, use and cost. A single line beside the visible preview shows the mouse controls. Left click places, right click cancels. B and Esc still close Build. Payment occurs only on successful placement.

E operates the form station or collects the highlighted pickup first, including mature mushrooms. Otherwise E uses the closest reachable facility before retrieving companion cargo. E toggles a fire, starts or confirms splitting at a nest, feeds a bowl or pool, or opens a storage sac. Click to store the last carried item or retrieve the last stored item. Right click or walk out of range to close storage. The original shortcuts remain available. Point the pool preview at a placed bowl to upgrade it in place and retain its food. Each placed facility keeps its own state across saves. The family dinner still uses the original campsite. Run `./verify.ps1 build_menu homestead survival_transactions`.

### Catalog ownership

Duplicate [berry.tres](../../data/items/berry.tres) or create a `SlimeItemData` Resource in Godot. Save it under `data/items/` with a unique ASCII ID. Set the label, category, description, positive physical values and nutrition in the Inspector. The optional icon overrides the generated bag icon. Model IDs refer to `data/visuals/models.json`. For pickup models, keep the mesh key when reusing a model. A transparent tint inherits the model color. The four basic course assets under `data/items/shared/` supply their own tint and also work without the survival catalog.

On island startup `item_table.gd` recursively collects the item resources. `survival_catalog.gd` validates the item rows together with the model, plant, harvest, habitat, recipe and structure tables, derives direct recipe outputs for hover cards and publishes read-only definitions keyed by ID. Adding a definition does not place it on the island. Reference its ID in a harvest or recipe to make it obtainable. Run `./verify.ps1 survival_catalog survival_transactions phase_two_inventory`.

### High-poly pickup preview

Intact pickups share native mesh LOD indices generated at first use. Close views retain the full mesh, and the atlas tile and physical bounds stay fixed. The four plant bindings use the [original high-poly meshes](procedural-props.md#survival-demo-source-meshes) up close and the three reduced harvest levels at distance. The shared bushes hide decorative fruit and use their sockets to display the actual quota berries. Picking a mushroom removes the visible cluster. Picking mycelium first leaves the cluster available. Harvest markers keep their interaction positions while the visible piles sit on the soil. Low piles and stored items receive light without casting shadows. Each pile occupies one slot.

Inside the water body, small soft-edged patches of color follow the simulated items. The five-cell atlas contributes pigment only. Stone has three visible cube faces. Grinding brings the berries together and the resulting pulp inherits their mean display offset. The maximum displayed radius is 0.078 m and the trail is limited to 0.8 displayed radii. Set `cargo_sway` in `data/gameplay/carry.tres` before starting play. Zero holds the settled arrangement, 1 follows the full filtered motion and 0.55 is the default. This setting does not change mass, collisions or recipe progress.

Rebuild from the existing `production/models/pickups/model.blend` with `blender --factory-startup -b --python-exit-code 1 -P assets/models/export_pickups.py`, then use the Godot console with `--headless --path . --script res://tools/bake_pickups.gd`. The intermediate binary and atlas are under `screenshots/harvest/pickups/`. Ship the resulting six `.res` files together. After changing a source mesh, check the triangle counts, pivot and contact before updating the expected values in `test_survival_transactions.gd`.

For matched survival views run the Godot console with `--path . --fixed-fps 60 --script res://tools/probe_pickups.gd -- <fresh_label>`. This captures the follow camera, ripe items, cargo, release, storage and bowl under `screenshots/islet/<fresh_label>/` with per-view render counters. The probe uses controlled inventory transactions.

A habitat can override the plant harvest or interval. Anchors use island course coordinates. Each output count is individually collectible. Harvests with multiple outputs must name one of them in `primary_item_id` for the plant display. Single outputs supply their own ID by default.

Recipe priorities are unique, highest first. Inputs and retained tools use item IDs and positive integer counts. Their combined count and each facility's total cost must fit `data/gameplay/carry.tres#carry_slots`. Outputs preserve the nutrition of consumed inputs. Colony capacity changes still emit `capacity_changed`.

Run `./verify.ps1 survival_catalog survival_transactions homestead foraging phase_three phase_three_loop phase_two_inventory phase_one_resources`. Use the console executable with `--path . --fixed-fps 60 --script res://tests/test_homestead.gd -- --capture --round=<fresh_label>` for a matched replay. Tests isolate mechanics using controlled starts. Player acceptance requires independent play.

For an input-only Water replay, run the Godot console executable with `--headless --path . --fixed-fps 60 --script res://tools/probe_water_evolution.gd`. It starts at the den, collects food and naturally soaked gel, confirms assimilation, returns with a berry, refills empty and rebuilds Water on the clay side. It uses no grants, manual timer edits or teleportation. Append `-- --build-first` to spend the first gel on the nest, collect a dry seed and release it into the lake before learning Water.

For the longer home replay, run `--headless --path . --fixed-fps 60 --script res://tools/probe_survival.gd`. It learns Water through the same core interaction, then covers the kiln, splitting, storage, cultivation and feeding. To keep ingredients intact on the climb, it moves the grinding stone into the space bag and retrieves it at the top.
