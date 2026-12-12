---
owner_files:
  - scripts/slime_forms/resources.gd
  - scripts/slime_forms/cargo_physics.gd
  - scripts/slime_forms/cargo_view.gd
  - scripts/slime_forms/fall_damage.gd
  - scripts/slime_forms/inventory_hud.gd
  - scripts/slime_forms/colony.gd
  - scripts/slime_forms/colony_view.gd
  - scripts/slime_forms/companion.gd
  - scripts/gen/slime_kiln.gd
  - data/slime_resources.json
  - data/phase_two.json
  - data/phase_three.json
---

# Course inventory

`resources.gd` owns pickup, consumption and release. After a transaction it updates the player's load and emits `inventory_changed(summary)` with the same read-only snapshot. The HUD calls `inventory_summary()` once at startup. The kiln uses `consume_carried` to take a complete recipe or leave inventory untouched.

`data/slime_resources.json#carry_slots` and `data/slime_resources.json#capacity_ratio` limit collection. Cargo physics includes every item. The gel shader draws up to five individual items or one backpack. Fall damage retries a blocked resize. Death drops the load and restores the default volume at the checkpoint.

Use `./run-slime.ps1 -Phase2`. Tab pauses play and opens inventory, G uses the kiln. Energy is current and maximum volume multiplied by 100. Run `./verify.ps1 phase_one_resources phase_two_inventory phase_two_kiln`.

The [island cargo prototype](slime.md) has its own single-ball interaction.

## Island survival

Use `./run-slime.ps1 -Phase3` or press P from the island shore. Both use the west terrace in `play_test`. The 9 key still starts the original course from shore. In survival the teleport and test drop shortcuts are disabled.

1. Cross the narrow gap with W and Ctrl. E gathers clay on the left and sunberries on the right. C digests one nearby or carried berry. Return with S and Ctrl. The left lane beyond the breakable wall also has berries.
2. Near the kiln press G to fire clay and E to take the shell. Use V at the nest to install it, then V to leave one carried berry. The resident feeds itself.
3. At 120 volume press X at the den to raise the limit to 180. X previews a split, X confirms and N postpones. The first child stays home. The second follows the player's trail. Each receives 35 volume and must leave at least 75 for the parent.

Guidance ends after the first birth. Press X to check the optional second split. Once the resident reaches its growth limit, the bowl shows “Fully grown” and V leaves carried berries untouched.

`colony.gd` adds the berry definition and overrides digestion on this route's inventory before HUD creation. It emits `capacity_changed` on that inventory when the volume limit changes. Normal form changes and resizing keep the companions. The two original courses keep their own food rules. Tune the prototype in `data/phase_three.json`. Run `./verify.ps1 phase_three island_cycle phase_two_inventory phase_two_kiln phase_one_resources`.
