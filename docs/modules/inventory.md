---
owner_files:
  - scripts/slime_forms/resources.gd
  - scripts/slime_forms/cargo_physics.gd
  - scripts/slime_forms/cargo_view.gd
  - scripts/slime_forms/fall_damage.gd
  - scripts/slime_forms/inventory_hud.gd
  - scripts/slime_forms/inventory_slot.gd
  - scripts/slime_forms/colony.gd
  - scripts/slime_forms/colony_view.gd
  - scripts/slime_forms/companion.gd
  - scripts/slime_forms/foraging.gd
  - scripts/slime_forms/forage_view.gd
  - scripts/slime_forms/survival_catalog.gd
  - scripts/slime_forms/survival_crops.gd
  - scripts/slime_forms/body_processing.gd
  - scripts/slime_forms/homestead.gd
  - scripts/slime_forms/garden_view.gd
  - scripts/gen/slime_kiln.gd
  - data/slime_resources.json
  - data/phase_two.json
  - data/phase_three.json
  - data/tables/items.json
  - data/tables/plants.json
  - data/tables/harvests.json
  - data/tables/habitats.json
  - data/tables/recipes.json
  - data/tables/structures.json
  - data/visuals/models.json
---

# Course inventory

`resources.gd` owns pickup, consumption and release. After a transaction it updates the player's load and emits `inventory_changed(summary)` with the same read-only snapshot. The HUD calls `inventory_summary()` once at startup. The kiln uses `consume_carried` to take a complete recipe or leave inventory untouched.

`data/slime_resources.json#carry_slots` allows eight items from Phase 2. Phase 1 retains its five-item limit from `data/phase_one.json#carry_slots`. All courses still check `data/slime_resources.json#capacity_ratio`. Cargo physics includes every item. The gel shader draws up to eight individual items or one backpack. Fall damage retries a blocked resize. Death drops the load and restores the default volume at the checkpoint.

In the Phase 2 inventory fixture, B pauses play and opens the transparent 3×3 grid. B or Esc resumes play. The center is the life core. The other eight cells show one icon per item in pickup order from the read-only `summary.kinds` array. Placement has no effect on processing. G uses the kiln. Energy is current and maximum volume multiplied by 100. Run `./verify.ps1 phase_one_resources phase_two_inventory phase_two_kiln`.

The [island cargo prototype](slime.md) has its own single-ball interaction.

## Island survival

F5 or `./run-slime.ps1` starts at the west terrace den in `play_test`. In survival the teleport and test drop shortcuts are disabled.

1. Cross the narrow gap with W and Ctrl. E gathers clay on the left and sunberries on the right. C digests one nearby or carried berry. Return with S and Ctrl. The left lane beyond the breakable wall also has berries.
2. Near the kiln press G to fire clay and E to take the shell. Use V at the nest to install it, then V to leave one carried berry. The resident feeds itself.
3. At 120 volume press X at the den to raise the limit to 180. X previews a split, X confirms and N postpones. The first child stays home. The second follows the player's trail. Each receives 35 volume and must leave at least 75 for the parent.

Guidance ends after the first birth. Press X to check the optional second split. Once the resident reaches its growth limit, the bowl shows “Fully grown” and V leaves carried berries untouched.

On the survival terrace, turn left from spawn and look past the nest. The bush grows one berry every 30 seconds after harvest. A nearby rabbit alternates late and early starts. Approach before it finishes eating to scare it back into its burrow. A grown resident automatically brings a berry to the empty leaf. E collects it through normal bag checks, then C can eat it. A full bag leaves the reserve untouched.

Tune rabbit movement under `data/phase_three.json#foraging`. The two original patches refill every 12 seconds up to six loose berries including releases and death drops. Exclude the contested fruit, transport, leaf and fruit still on independently regrowing plants. Pod delivery follows the harvest through storage, milling and mixing. Entering the den or successfully depositing the harvest in the bowl or pool grants credit once.

### Harvest, processing and home

Use E to take one ripe item. Wheat grows by the ramp, chia near the return route and fungi on the sheltered side. Wild fungi supply a mushroom and mycelium separately. Both must be picked before renewal. Approach from the side of the item you want.

| In water form | Result |
|---|---|
| Roll with a stone and three berries or a grain | Pulp (30 points) or flour (10). The stone stays in the bag. Switch to stone to transport ingredients intact to the ramp. |
| Carry a chia seed for three simulation seconds | Gel, including during travel |
| Turn or tumble with pulp and flour, or gel and mycelium | Mash (40 points) or substrate |

Processing uses relative cargo motion. Each mixing batch measures turns during continuous travel, capped at one revolution per second. Slowing to 0.45 m/s or less resets its heading. No processing action is required. B pauses the simulation. A different form suspends work. Losing a selected ingredient or tool cancels its batch.

- V installs a fired shell. V deposits one whole berry or one pulp batch in an empty shell, even before lining the nest.
- H at the den spends one gel to line the nest. The following improvements are independent.
- H spends one gel to build the sac. H then stores the last item and Y takes the last stored item. Capacity is three. Stored items never process.
- U spends one gel to upgrade the installed shell in place. The pool keeps the meal. V deposits the last compatible food. Overfill keeps the whole batch. One nutrition point adds 0.01 volume. The 60-point pool retains excess at the juvenile cap.
- K spends one substrate to start a mushroom bed. E harvests at maturity. It regrows independently every 35 seconds.

### Catalog ownership

Before the island is generated, `survival_catalog.gd` validates the seven JSON arrays and freezes the resolved definitions. Use `data/tables/` for items, plants, harvests, habitats, recipes and structures. Model IDs refer to `data/visuals/models.json`. Each `pickup` binding maps its item IDs to native meshes under `assets/models/pickups/`. Grain and chia share `item_seed` with different piles. Substrate tints the mycelium mesh. Shared stone, clay and fired shell physical values come from `data/slime_resources.json`. Survival installs the item adapter before pickups and HUD creation. Earlier courses keep their food and display rules.

### High-poly pickup preview

The survival island uses the five full meshes for intact items. The four plant bindings use the [original high-poly meshes](procedural-props.md#survival-demo-source-meshes) at all distances. The shared bushes hide decorative fruit and use their sockets to display the actual quota berries. Picking a mushroom removes the visible cluster. Picking mycelium first leaves the cluster available. Harvest markers keep their interaction positions while the visible piles sit on the soil. Low piles and stored items receive light without casting shadows. Inside the opaque gel, a five-cell atlas rendered from the same models follows the simulated cargo until processing replaces it. Each pile occupies one slot.

Rebuild from the existing `assets/models/source/pickups.blend` with `blender --factory-startup -b --python-exit-code 1 -P assets/models/export_pickups.py`, then use the Godot console with `--headless --path . --script res://tools/bake_pickups.gd`. The intermediate binary and atlas are under `screenshots/harvest/pickups/`. Ship the resulting six `.res` files together. After changing a source mesh, check the triangle counts, pivot and contact before updating the expected values in `test_survival_transactions.gd`.

For matched survival views run the Godot console with `--path . --fixed-fps 60 --script res://tools/probe_pickups.gd -- <fresh_label>`. This captures the follow camera, ripe items, cargo, release, storage and bowl under `screenshots/islet/<fresh_label>/` with per-view render counters. The probe uses controlled inventory transactions.

A habitat can override the plant harvest or interval. Anchors use island course coordinates. Each output count is individually collectible. Harvests with multiple outputs must name one of them in `primary_item_id` for the plant display. Single outputs supply their own ID by default.

Recipe priorities are unique, highest first. Inputs and retained tools use item IDs and positive integer counts. Their combined count and each facility's total cost must fit `data/slime_resources.json#carry_slots`. Outputs preserve the nutrition of consumed inputs. Colony capacity changes still emit `capacity_changed`.

Run `./verify.ps1 survival_catalog survival_transactions homestead foraging phase_three phase_three_loop phase_two_inventory phase_one_resources`. Use the console executable with `--path . --fixed-fps 60 --script res://tests/test_homestead.gd -- --capture --round=<fresh_label>` for a matched replay. Tests isolate mechanics using controlled starts. Player acceptance requires independent play.

For an input-only replay, run the Godot console executable with `--headless --path . --fixed-fps 60 --script res://tools/probe_survival.gd`. It starts at the den, fires clay, splits, mills both crops on the existing ramp, uses the sac and pool, and waits for two real growth cycles. It uses no grants, manual timer edits or teleportation.
