---
owner_files:
  - scripts/ai/island_brain.gd
  - scripts/ai/utility_selector.gd
  - scripts/ai/depths.tres
  - scripts/ai/depths_action.gd
  - scripts/gen/depths_encounters.gd
  - scripts/ai/companion.tres
  - scripts/slime_forms/nursery.gd
  - scripts/slime_forms/head_contact.gd
  - scripts/slime_forms/head_play.gd
  - scripts/ai/companion_action.gd
  - scripts/ai/companion_condition.gd
  - scripts/ai/resident.tres
  - scripts/ai/resident_action.gd
  - scripts/ai/resident_condition.gd
  - scripts/gen/outpost_contact.gd
---

# Island behavior trees

Rabbit decisions live in [Foraging](../../scripts/slime_forms/foraging.gd). Register one name, a read-only score and an action taking delta. The first highest positive score wins. Keep search restricted to the contested bush and move on discovery. See [rabbit decisions](../design/phase4/creature-ai.md) and run `./verify.ps1 foraging`.

In the playable kingdom depths, [the dungeon tree](../../scripts/ai/depths.tres) checks fear before pursuit and falls back to returning home. Each blackboard binds `system` to the encounter controller and `actor` to one inhabitant. The controller checks sight and elevation, cancels windup on a body change and stops aggression at cleared sites.

Rats and mud fear Water and hunt Primitive and Armor respectively. Spiders fear Fire and hunt Water. Guards fear Armor and hunt Fire. Against preferred prey the chase runs at 1.45× speed, windup falls from 0.48 to 0.24 seconds and a hit removes 0.08 volume instead of 0.04. All six share a 1.4 second damage cooldown. Verify with `./verify.ps1 depths_encounters`.

Edit the shared [companion](../../scripts/ai/companion.tres) and [resident](../../scripts/ai/resident.tres) trees in LimboAI. Follow the [decision tables](../design/phase4/behavior-trees.md) and keep the fallback last.

Each actor has a manually updated BTPlayer and private blackboard. Bind `system` to Colony or IslandOutpost and `person` to the resident record when applicable. The owner ticks the tree and holds growth, food ownership, path, caster and timer state.

Each sequence tests a condition and advances one step. A failed condition or role mismatch returns FAILURE. Up to three residents remain at home. Only the oldest resident can gather after adulthood. The least recently fed growing child gets the next serving. After ten seconds hunger ties break in birth order. Each free resident owns an activity timer, energy, interest in visiting the player and a private random stream. A nap or meal does not restart a sibling’s activity. Only volunteers for a tower share a clock. One visitor may nuzzle the player, jump to the sampled upper body extent, ride and hop down. A rider transfers load through the upper contact patch. Free flight removes the load. A jump can launch the rider and rapid acceleration can break grip. Count a toss only after recapture. A playful rider asks again after two catches, a cautious rider after three and a sleepy rider after four. The two invitation hops do not count. A quiet rider can keep sleeping during a walk. A natural wake includes two sleepy blinks and a stretch before dismount. Sudden launches and slips take priority. A slipped child blinks and may retry once. On a nap mat, the sleepy child has a one-in-three chance to turn once and sleep for another 3.2 seconds. All mat sleepers share the head rider’s wake pose before choosing their next activity. See [nursery interactions](../design/nursery.md). Verify with ./verify.ps1 head_contact head_play nursery_ride nursery_wake nursery_mat nursery. Leaving the den or becoming hot ends a visit. A return can wait for an awake visitor. Waiting, blocking or losing a cast still completes the step with SUCCESS.

Home priority is escape, brief reunion, feeding, warming or nursery play, loaded delivery, fire visit, berry gathering and return. Reaching the growth cap latches adulthood. Burn loss reduces volume down to the child floor and later oil meals can restore it. The late campfire pass advances `home.oil_reaction` after movement and spark travel. Ignition interrupts the visit and starts escape on the next eligible tick. After burnout the adult approaches the nearby parent or returns to the den before resuming work.

The first lit visit is clean warming. Later visits prefer leftovers. At the plot, only frozen oil fruit still in `resources.loose` can enter `dinner_cargo`. Delivery returns the same pickups to `resources.loose` and tracks them in `leftovers`. A blocked trip releases each unit once and shares the berry retry delay. The first presentation needs a nearby parent with a clear sight line. Timeout leaves dinner available. Recheck ownership before eating one unit. Hold at dinner through film onset and the intervention interval before approaching warmth. Dousing cancels the visit while digestion continues. Visits use the catalog cooldown across toggles. Verify with `./verify.ps1 campfire_dinner foraging phase_three`.

Preserve the form-switch guard. Update pickups, fruit, home companions in birth order and rabbits in order. Fruit and rabbits still advance without adults. Update residents after the shared cooldown, then advance any detached arrow and resolve the active attack. Only a hit on the current player body RID deals damage.

The project includes the Windows and Linux x86-64 editor and release libraries, icons and licenses from [LimboAI v1.8.1](https://github.com/limbonaut/limboai/releases/tag/v1.8.1). The official GDExtension 4.6 archive has SHA-256 `0910411f8dbc0da8920f6c8bbbb6397c347cd9f2f193942468a702dfb11d5f0e`. Other targets need their matching libraries. Do not import demo scenes.

The launch and verification scripts run Godot import if the extension is unregistered. For direct CLI runs on a new checkout, run the console executable with `--headless --path . --import` first. Verify with `./verify.ps1 phase_three homestead foraging outpost guard_contact phase_three_loop`.
