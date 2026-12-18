## Context

The [family dinner](../../../docs/design/slime/campfire.md) and [personal experiment](../../../docs/design/slime/evolution.md) share one observable rule. During a meal, oil droplets appear inside primitive gel. Only exposed oil can catch. A player can recognize the sheen on a second body and intervene before anyone takes damage.

In the current survival entry `phase_one.gd` spawns `config.forms[0]`. `colony.gd` sets the food override to berry, `resources.gd` grants growth immediately on successful resize, and a full-size home companion only gathers contested berries. The meal needs a separate timed reaction and real food ownership. A player resize replaces its body. A companion uses a procedural mesh and its own movement and volume.

## Goals / Non-Goals

- Make both discovery orders possible in ordinary play. Keep a safe comparison and a way to repeat the experiment from renewable food.
- Keep the signal readable while moving. Seeing the sheen must give the player time to act.
- Preserve the existing Water route, inventory, juvenile feeding and berry competition. Keep the one-home, one-follower limit.
- Leave permanent evolution, genetics, form costs, generalized hunger, NPC fire spread and world time simulation to separate decisions.

## Decisions

### 1. Primitive starts survival

Add a real `primitive` row to `data/SlimeFormTable.tres` using the soft body path in `scripts/slime_forms/water.gd`. Start with the existing movement preset, cargo capacity and buoyancy values in an isolated profile. Give it neutral translucent gel. Water keeps its blue appearance, squeeze guidance, water attacks and existing recipe gates. Keep water tuning controls scoped to Water.

In `scripts/gen/island_course.gd` prepend Primitive to a survival-only copy of the form list before `_start_course`. Preserve the Water profile for `scripts/slime_physics_menu.gd`. Add Primitive to `scripts/slime_gm.gd` and use the current Tab selector and `pending_form` request path. Show the bound selector and Water hint at the first Water-specific obstacle. Preserve placement checks, same-form respawn and the original non-survival lists. Keep the Fire preview and its `burn_intensity` independent from surface burning.

### 2. Food, site and controls

Use `oil_fruit` as the first oily food. Register it through the existing item resources and model, plant, harvest and habitat tables. Use an individual renewable plot with two distinct collectible fruit units and a regrowth period from data. Keep this harvest separate from shared berry quotas and the rabbit bush. Reuse a catalog shape and an existing palette group. Validate IDs, outputs, timed reaction settings and model binding with the active survival catalog. Keep prototype bindings separate from production art approval.

Generate one unlit fire site from a valid home layout in the survival generator. Require a walkable approach from spawn, fruit and dinner, a safe interaction edge and room to flee the heat. Exclude the bowl, leaf, bed, kiln, spawn, tunnel and travel lanes. Check the chosen layout in both generated entries. Keep the PCG review entry free of survival interactions. Use existing presets and procedural nodes without adding scenes.

The proposed first interaction uses the bound `campfire_toggle` action at the site to build and light the fire on first use, then to put it out or relight it. Give it a distinct free binding and show the current verb at the safe edge. No fuel economy is required in this slice. Route one press through `homestead.gd` outside inventory pause and split preview. Keep kiln use, bowl, storage and harvest inputs independent. A lit fire defines a dinner opportunity even during daylight. This allows evening behavior to be tested without a new clock.

### 3. Commit the meal once

Use `cargo_collect` for the plant and `cargo_eat` for the player. Extend the survival food selection in `resources.gd` only. Preserve chia gel priority. For berries and oil fruit, choose the nearest reachable loose item first, then search carried items in reverse pickup order. Keep the `collect_only` restriction, display the prospective food name and never silently substitute a second meal after rejection. Allow oil fruit only in Primitive. An intact stored fruit has no reaction. Ordinary berries retain the existing path and cap checks.

For oil fruit, validate ownership, the free reaction slot and any needed resize before consuming. Use the catalog nutrition divided by 100, clamped to available growth space. Commit nutrition at meal start to preserve current growth accounting. At the cap allow a zero-growth oil meal, including for a grown home companion. A blocked required resize leaves the fruit and reaction unchanged. Remove exactly one actual pickup, update the player's load once if applicable and start the actor's timer. Nutrition never runs again on exposure, extinction or completion. The time-dependent part models oil release throughout digestion. Oil fruit stays out of the anonymous bowl and pool balance, which cannot retain its identity.

### 4. One reaction per individual

Use a small shared `RefCounted` reaction in `scripts/slime_forms/`, instantiated separately by the player inventory and the home companion. It holds elapsed meal time, whether this meal can still expose oil, the first contact point, elapsed burn time and the next damage tick. It has no input, rendering or AI dependencies. Keep reaction state off the disposable soft body, shared form profile, item definition and shared behavior tree.

| Simulation event | Result |
|---|---|
| Successful meal | Start the digestion clock and show moving internal droplets. |
| Film onset before digestion ends | Show sheen and accept live flame or spark contact while exposed. |
| First valid contact | Latch this meal as spent, retain the local contact point and begin a finite surface burn. Digestion continues independently. |
| Digestion ends | Remove droplets and any unlit film. A burn already in progress uses its remaining finite fuel. |
| Submersion | Leave film, ignition, fuel and damage unchanged. |
| Direct Water hit on an exposed or burning home companion | Spend the film and stop the burn before charging damage. Digestion continues. |
| Burn expires | Apply the final completed damage interval and leave visible scorch. The next meal is eligible once both clocks have ended. |
| Successful switch away from Primitive | Suppress exposure for this meal and keep digestion running. End any active burn immediately with scorch. A failed switch changes nothing. |
| Death or reset | Clear the affected actor's reaction and scorch. Normal death drops handle remaining cargo. |

Bind views on `form_changed`. Compare old and new IDs to retain state across resize. Clear the player's state explicitly in `resources.gd` on death, since respawn and other repositioning can both emit `spawned`. Split offspring start with a clean reaction. Do not duplicate a partially digested meal when volume is split.

### 5. Simulation, fire contact and prevention

Use simulation seconds from eligible physics steps. Keep input and food claims in their existing owners. After movement, run one late survival contact pass for both actors. Resolve site toggles and expiry before ignition, then charge any due damage once. Keep the current Jolt body-replacement guard and discard contact samples tied to stale body RIDs. A new ignition requests an escape action on the next eligible home brain tick. Inventory pause freezes all action, spark, reaction and damage clocks.

The fire owns a visible flame volume, a larger warm area and bounded live spark trajectories. Test the actor surface against the flame or a swept spark segment up to its first obstruction. Use the current body extent for the player and the growth-scaled companion radius. Sample the same trajectories for display. Only the home fire registers live contacts in this slice. Decorative kiln light, the outpost hearth, warmth and ambient particles have no live contact channel. Extinguishing the site clears its live sparks immediately. Use `campfire_toggle` before contact to prevent ignition. Once an actor catches fire, the site toggle cannot stop its burn. Submersion leaves oil and fire unchanged. A direct Water whip or marble hit on the home companion queues a rinse without attack damage or knockback. Resolve it before the next burn tick. Scorch survives resizing, later meals and form changes until death or reset.

Apply player loss through `resources.take_damage()` so blocked resizes, thresholds, dropping cargo and death keep their existing owner. Use the companion's own growth and display path to reduce volume. Clamp companion loss above its minimum viable size. Record adulthood once the juvenile reaches its established cap so a temporarily smaller adult retains dinner and gathering behavior. A future dinner can recover missing volume through normal meal nutrition. Test the recovery path without changing juvenile thresholds.

### 6. Family routine and reliable observation

Use `scripts/ai/companion.tres`, its conditions and actions, and the existing per-agent blackboard. `colony.gd` owns visit eligibility and the fire state. `foraging.gd` keeps berry delivery intact. Give dinner its own temporary list of real pickup references. Preserve player claims before the home tick, rabbit processing after it, and the follower's independent update. The [AI delta](specs/island-ai/spec.md) defines priority.

1. A free adult first makes a short ordinary warming visit. Start the next dinner opportunity after the visit cooldown. Do not reset the visit history on every toggle. Allow routine gathering between visits.
2. On a later visit target a ripe oil plot. At arrival revalidate its unclaimed frozen pickups in `resources.loose`. Remove up to two from public pickup ownership. `survival_crops.gd` already prunes departed units. Drop the original instances if the return path is blocked. Never borrow a contested berry or reserve the oil crop on departure.
3. Set down the actual units at the dinner spot in pickup reach. Show the first unfamiliar food to the nearby parent before eating. If the parent is away or the view is obstructed, leave the food accessible, release the action after a bounded wait and revisit it later. Recheck ownership before eating. A player can take either unit. Prefer leftovers over collecting more. A single leftover remains a real pickup until claimed.
4. After the meal, move toward the warm area. Show the developing film before a visible spark can cross the warming position. Give the player time to douse the fire. A spark follows a world trajectory even if the companion moves away. Camera direction and prior discoveries never set ignition. Leaving the fire unlit prevents the encounter without disabling future visits.
5. On burning, break off warming and flee the heat without seeking water. After burnout, approach the nearby parent briefly or return to the den, then resume normal activity. Keep the fallback wait last.

### 7. Initial tuning and presentation

Proposed starting values belong in a survival section of `data/phase_three.json`. Review them in play. Use positive finite settings with `0 < film_onset_s < digestion_s`, a distinct intervention interval and bounded damage. Derive hazard sizes from the visible fire and ensure the interaction reach extends beyond spark range.

| Setting | First trial |
|---|---|
| `digestion_s`, `film_onset_s` | 18 s, 3 s |
| `presentation_s`, `visit_cooldown_s` | 3 s near parent, 30 s between visits |
| `intervention_s` | At least 3 s from visible sheen to the companion entering the spark path |
| `burn_s`, `damage_tick_s`, `loss_per_tick` | 4 s, 1 s, 0.02 volume per completed interval, at most four ticks |

Use a predictable spark path across part of the warm area with a period shorter than the companion's dwell there. The safe edge stays outside that path. Verify an unattended ignition under the standard unobstructed layout without forcing a hit. Determine final reach, escape time and readability from matched play views.

Inspect the existing Water gel, cargo, kiln, Fire and steam effects in play before visual work. Compare reuse options. Drive the player material and companion's procedural mesh from the same reaction readout. Separate swaying drops, surface highlights, the first small flame, spread, shrinkage and persistent scorch from the face, life core and carried items. Keep the burn independent of the Fire form slider. Follow the [visual rounds](../../../docs/playbook.md#visual-rounds) workflow for changes to significant effects.

## Risks / Trade-offs

- Existing tests that assume Water at startup could hide a broken first trip. Assert Primitive on launch, then select Water explicitly where a test requires it. Preserve numerical thresholds.
- Full-size actors need a way to discover the reaction. The exception spends one oil fruit for a visible effect. Show that choice before use and keep standard food protected at the cap.
- A missed chance to toggle the fire off can reflect route geometry or camera occlusion. Record the first hidden cue and time available to react separately from whether the player understood the cause.
- This proposal depends on the current survival table interfaces. Reconcile any simultaneous changes to catalog validation, model bindings and crop ownership before implementation. No save migration or scene fork is required for the current session-based entry.
