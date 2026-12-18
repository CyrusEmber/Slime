## Context

The [player experience](../../../docs/design/slime/forms/water.md) uses one trip to the stream twice. On the first walk back the body leaks. After eating the soaked seed the player can retain enough water to reshape the gel. On a later trip an empty bag is sufficient to refill the learned Water body.

`data/items/gel.tres` already supplies the build material. `data/tables/recipes.json` converts one `chia_seed` into one `gel` in Water and uses gel with mycelium for substrate. Both seed and gel carry zero nutrition. The existing survival inventory uses a berry food override. The campfire change adds Primitive and deliberate food selection. This change extends those interfaces and owns Water learning in survival.

## Goals / Non-Goals

- Make both the discovery and its retry possible from a fresh Primitive start. Preserve the value of gel as a building material.
- Give one visible effect to carrying, eating and assimilating respectively. A whole item moves with cargo, digestion slows water loss, and a learned body can refill and redistribute water by itself.
- Keep the existing water solver, gap geometry, life volume, split rules, ordinary food rules and Water attacks. Defer independent hunger, inheritance, organ trees and a general form economy.

## Decisions

### 1. Bootstrap the first gel in the world

Use survival layout validation in `scripts/gen/island_course.gd` and crop placement in `scripts/slime_forms/survival_crops.gd`. Ensure a seed source, reachable shallows, renewable ordinary food and space to form a Water body on the den side of the gap. Keep an accessible way to replenish water and obtain the return cost on either side if a player switches away. Exercise this with the actual generator, including the return from the clay side. Maintain two generated scenes and the separate PCG review entry.

Let a naturally fallen seed demonstrate the same soak as a seed the player drops. Count it against a real harvest. Keep at least one dry seed available through renewal. Use the existing water contact data for loose pickups, including floating seeds touching the surface. A loose seed must be wet and reachable from the bank during the demonstration. Check actual contact within the water region to avoid soaking dry ground at a similar elevation.

Track uninterrupted wet time on each loose pickup. Use the existing `hydrate` input, output and `required_work` value, currently three simulation seconds. Pause freezes time. Leaving water or retrieving the seed clears world progress. After player pickup resolution, recheck ownership, wet contact and instance identity before replacing the seed with a single gel at its position. Carry over velocity and use the gel's collision and presentation properties. Keep the existing `body_processing.gd` batch path for learned Water. An item has only one processing owner per tick.

### 2. Edible material and inventory

Update the label, description and edible tag on `data/items/gel.tres` and give the seed a clue about soaking in natural water. Use `gel` throughout. Preserve its mass, displacement, visual binding, material tag, recipe uses and zero nutrition. Keep the pool, bowl and growth checks unchanged.

Use the survival eat target in `scripts/slime_forms/resources.gd` and show its name before input. An edible gel is eligible in Primitive from the parent's bag or a reachable, edible loose pickup. Resolve the same instance on confirmation. Exclude `collect_only`, storage, the space bag and unavailable slots. If the displayed target disappears, consume nothing. Reuse the normal ownership removal and inventory signal so pending substrate work is discarded and the load updates once. Full life volume permits this meal. An active gel serving cannot be stacked or refreshed. Keep the oil digestion and surface contact rules independent.

### 3. Retention and movement

Keep `water_amount`, `gel_time_left` and `water_learned` on the survival player across body replacement. Use simulation time. Retained water has a bounded capacity and stays separate from life volume, cargo slots and the growth cap. Sample immersion from the body rather than the camera. Apply absorption in water and loss on land in the same update, with distinct rates for these states.

| Body state | Feedback | What the player can do |
|---|---|---|
| Primitive | Slight swelling and a short trail of drips on land | Absorb water, return to the bank and watch it drain |
| Primitive digesting gel | The gel breaks into water pockets, fewer drips remain | Compress the middle briefly, inspect the core and refill before the effect ends |
| Learned Water | Stable blue gel and coordinated movement of retained water | Refill without gel, fully narrow the middle and cross the gap |

Store capacities, rates, digestion time, minimum retained water and costs in survival data. Validate finite values, positive duration, reachable thresholds and lower loss during digestion. Derive the first duration from a measured bank-to-gap walk with time to inspect the core. At equal initial water, walking time and load the temporary state must retain more than untreated Primitive. Report the actual comparison. Use the existing crawl input and tune Primitive's own deformation response. Preserve the original passage, collision resolution and Water acceptance thresholds. Check both directions and the free exit from a failed squeeze.

### 4. Explicit core confirmation

Expose the fixed core in `scripts/slime_forms/inventory_hud.gd` as a selectable control while preserving its drag restrictions and the separate split preview. Show remaining digestion, stored water, the required minimum and the exact available cost. The player may postpone and resume. Keep digestion and water changes live during inspection. On confirmation resolve the choice on the next eligible physics tick before new food input or processing. Prevent repeated submissions. Avoid charging twice when the pending request and inventory signals run on the same tick.

For the first trial, use a carried berry as the organic energy source and a configurable portion of retained water. Preview one berry initially. Tune these costs after observing the first return trip. The gel was spent at mealtime. A core action never consumes a second gel. Treat berry payment as a construction cost with no extra growth. Require enough water to cover the quoted cost and retain enough for the initial crossing. Use the same cost preview when reconstructing learned Water. Refilling while already in Water requires only contact with water.

Revalidate Primitive, the active meal, the selected berry instance, water amount, learning state and `player.gd` placement before the first change. Reuse the existing placement and fit checks with no yield between checks and commit. Commit the resource deductions, learned flag and body replacement together, then refresh the inventory and selector. On success replace the temporary effect with stable storage. A failed change preserves the current state and shows the missing condition. Transitions out of Primitive clear temporary gel digestion. Respawn clears temporary water and digestion while preserving learning. A split does not assign the parent's learning to the child.

### 5. Water selection and other systems

Register the Water profile at startup for physics and menu binding. Check learning and resource availability in both `scripts/slime_gm.gd` and the survival form request path in `scripts/slime_forms/player.gd`. Keep Water-specific controls inaccessible to an unlearned body. The first assimilation uses the same placement path with explicit authorization from the core decision. Rebuilding the same body during growth, damage or respawn does not charge a switch. Earlier courses and their tests retain their own starting profiles.

Use the campfire proposal's selector hint to explain the current missing condition. Before learning Water the player can still put out the site. After learning Water the existing whip and marble can rescue a companion. Preserve the Fire preview as a visual tool. Verify no alternate selector or preview circumvents the first physical traversal.

## Risks / Trade-offs

- Earliest gel can be spent on the home. The renewable seed and the natural soaking example must survive that choice. Test with no grants or teleportation.
- A form cost can strand the player. Check both sides after spending all cargo or changing form. If the return resources are unreachable, adjust the generated resource route before accepting the cost.
- Equal soft-body presets may allow Primitive through the gap. Compare actual contact shapes and controls at the existing starting size. Keep the gate physical.
- The exact core interaction, organic cost and retention tuning are first-playtest choices. Record player understanding separately from mechanical success.
