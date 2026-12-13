# First playable content plan

One model per type. A model can serve several types. A new instance, growth stage, inventory view or processing step costs zero additional models. The IDs below are interface references. [Art direction, concept review and 3D production](../produce-survival-models/design.md) have their own change. Refer to the [review index](../../../ref/art-direction/survival-models/README.md) for the current decision on each subject.

## Crops and harvesting

| Plant ID | Single model ID | Proposed location | Harvest | State shown by the same model |
|---|---|---|---|---|
| berry_bush | plant_berry_bush | Existing two patches and den-side competition | berry | Show only the ripe fruit anchors. Retain the two patch yields and one contested fruit. |
| wheat | plant_wheat | Open strip by the existing slope | grain | Stalk height and visible grain heads |
| chia | plant_chia | Sunny terrace near the return route | chia_seed | Seed heads and maturity tint |
| fungi | plant_fungi | Sheltered ground and cultivated bed | mushroom, wild source also supplies mycelium | Cap scale and visible cluster count |

The existing sealed pod grants the same berry after resonance. Return with it, its pulp or the resulting mash for a single delivery credit. It remains a special harvest source with its current unlock and cooldown. Keep the same berry model. Wild mycelium must be reachable before the player builds a bed.

## Items, tools and products

| Gameplay IDs | Model binding for each ID | Use |
|---|---|---|
| berry | item_berry | One orange fruit on the branch, ground, in transit, inside the body, on the leaf and in the bowl |
| stone | Existing stone pickup | Reusable grinding tool |
| clay, fired_shell | Existing clay and shell pickups respectively | Existing kiln and feeding bowl |
| grain, chia_seed | item_seed shared with per-item tint and scale | Flour or gel |
| mushroom | item_mushroom | Food and reusable cap geometry on the fungal patch |
| mycelium | item_mycelium | Planting material |
| pulp, mash, gel | material_blob shared with per-item tint and movement | Orange pulp, mixed food or building gel |
| flour | item_flour | Ground grain |
| substrate | item_mycelium reused with a different fill amount | Bed starter |

A logical model ID can refer to an existing mesh, a primitive or a shader-based volume. Distinct colors and amounts are parameters. Never create additional IDs such as `berry_in_body`, `berry_on_leaf` or `berry_ripe_02`.

## Natural processing

These provisional batches fit the current five-slot backpack. Outputs replace consumed inputs atomically. Retained tools contribute load but supply no nutrition.

| Process | Inputs | Condition | Output and value |
|---|---|---|---|
| Grind | 3 berry and 1 retained stone | Repeated stone-to-fruit motion during rolling | 1 pulp with 3 berry servings |
| Grind | 1 grain and 1 retained stone | Repeated stone-to-grain motion | 1 flour |
| Soak | 1 chia_seed | Time immersed in a compatible water body, including during travel | 1 gel |
| Mix | 1 pulp and 1 flour | Sustained relative motion from turning or tumbling | 1 mash with the combined food value |
| Mix | 1 gel and 1 mycelium | Sustained relative motion | 1 substrate |

One berry supplies 10 points, grain and flour 10 each, pulp 30, mash 40 and a mushroom 10. A point grants 0.01 volume. The raw berry still supports direct eating and feeding. The ordinary shell takes one berry or one batch of pulp at a time. Food processing preserves the edible value of the inputs. Tune the downhill trial so the trip across the island ramp can finish one batch. Observe intact fruit, partial breakdown and a single wobbling orange mass after stopping. A second hill, tool model or manual process command is unnecessary.

## Home facilities

| Facility ID | Single model ID | Proposed first cost | Behavior and visible feedback |
|---|---|---|---|
| gel_nest | home_gel_nest | 1 gel at the existing den | Line the nest and enable home improvements. Keep the base den, core and split available. Show coverage on the same nest. |
| nutrient_pool | home_nutrient_pool | 1 gel plus the installed shell bowl | Upgrade the bowl in place. Accept edible products, show fill and tint, feed a hungry juvenile. Capacity 60 nutrition points (six berries). |
| storage_sac | home_storage_sac | 1 gel | Store up to 3 items. Show contents and swelling. Stored ingredients do not process. |
| mycelium_bed | home_mycelium_bed | 1 substrate | Grow mushrooms, harvest and repeat. Use the same fungal crop on the bed and in the wild. |

Each improvement can be built independently after lining the nest. Already placed shells and existing meals carry over once. Repeated interaction cannot bill the same construction twice. The bed does not need its own harvest-specific mushroom model.

## Playtest paths

1. **Slope to bowl.** Split and install the shell. Gather berries and stone. Roll, inspect the pulp and return to feed the juvenile. Compare the food value with the raw route.
2. **Field to storage.** Carry seeds in water form. Use gel to line the den and build a sac. Store ingredients together, leave and take them back unchanged.
3. **Wild to cultivated.** Line the nest. Mix gel with wild mycelium, start the bed and harvest twice. Check that the wild patch keeps its own timer.
4. **Second use of the same slope.** Install the pool on a lined nest with a ceramic bowl. Grind grain, mix the flour with pulp and transfer the result to the nutrient pool. Confirm that the juvenile consumes only what it needs.

The routes are independent playtest goals. The player can still split early, contest fruit with the rabbit or raid the outpost in any order.
