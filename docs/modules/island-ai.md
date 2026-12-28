---
owner_files:
  - scripts/ai/island_brain.gd
  - scripts/ai/actor_lod.gd
  - scripts/activity/schedule.gd
  - scripts/activity/runtime.gd
  - scripts/activity/audit.gd
  - scripts/activity/changes.gd
  - scripts/activity/presets.gd
  - scripts/activity/view_batch.gd
  - scripts/activity/pose_pool.gd
  - scripts/ai/patrol_routes.gd
  - scripts/activity/distance_batch.gd
  - scripts/activity/physics_batch.gd
  - tests/test_physics_batch.gd
  - tests/test_world_activity.gd
  - tests/test_actor_lod.gd
  - tools/profile_ai_lod.gd
  - scripts/ai/utility_selector.gd
  - scripts/ai/utility_branch.gd
  - scripts/ai/encounter.gd
  - tests/test_wildlife_encounters.gd
  - scripts/ai/thermal_response.gd
  - scripts/slime_forms/home_social.gd
  - tests/test_slime_interactions.gd
  - scripts/ai/meadow_animal.gd
  - scripts/ai/meadow_branch.gd
  - scripts/ai/action_motion.gd
  - scripts/ai/meadow_action.gd
  - scripts/ai/meadow.tres
  - scripts/ai/forage_rabbit.tres
  - scripts/environment/meadow_pose.gd
  - scripts/environment/meadow_model.gd
  - scripts/environment/quadruped_gait.gd
  - scripts/environment/quadruped_leg.gd
  - scripts/slime_forms/forage_view.gd
  - assets/models/make_meadow_animals.py
  - data/meadow_animals.json
  - tools/bake_meadow_animals.gd
  - tools/build-meadow-animals.ps1
  - tests/test_meadow_animals.gd
  - tests/test_meadow_motion.gd
  - tests/test_quadruped.gd
  - tests/test_meadow_hunt.gd
  - tests/test_action_motion.gd
  - tests/test_ground_motion.gd
  - scripts/ai/depths.tres
  - scripts/ai/depths_action.gd
  - scripts/gen/depths_encounters.gd
  - scripts/ai/companion.tres
  - scripts/slime_forms/companion_outing.gd
  - scripts/slime_forms/home_care.gd
  - tests/test_home_berry_care.gd
  - scripts/slime_forms/nursery.gd
  - scripts/slime_forms/head_contact.gd
  - scripts/slime_forms/head_play.gd
  - scripts/ai/companion_action.gd
  - scripts/ai/companion_condition.gd
  - scripts/ai/resident.tres
  - scripts/ai/resident_action.gd
  - scripts/ai/resident_condition.gd
  - scripts/ai/human_routine.gd
  - scripts/ai/settlement_life.gd
  - scripts/pcg/resident_navigation.gd
  - scripts/ui/overhead_text.gd
  - scripts/ai/night_route.gd
  - scripts/ai/settlement_housing.gd
  - scripts/ai/settlement_watch.gd
  - tests/test_settlement_life.gd
  - scripts/gen/outpost_contact.gd
---

# Island behavior trees

## Actor visibility and encounters

Visual residency belongs to [WorldLoad](../design/world/loading.md). Keep each actor's target area, encounter state and transforms alive independently of its meshes. The pilgrim's worker always references the same anchor. AI decisions and hit queries must continue to work while its visual is absent.

Resting humans keep their attack area. The capsule follows the sleeping pose while the solid leaves the bedside clear. A direct strike raises the local watch's alarm without a witness. Outpost guards can react outside the gate but retain their original combat boundary. Incapacitated guards keep their recovery protection. Verify with `./verify.ps1 guard_contact mill_neighbors depths_encounters pounce water_combat`.

[Actor LOD](../../scripts/ai/actor_lod.gd) uses the [shared schedule](../../scripts/activity/schedule.gd). Set a stable gameplay identity before attaching the notifier. Residents, guards and meadow animals use separate simulation (`level`) and presentation (`visual_level`) decisions. Within 24 m of either player or camera, or during urgent actions, retain normal updates. Otherwise the player sets routine cadence (15 Hz through 64 m, then 5 Hz) and the camera sets pose cadence (30 Hz through 64 m, then 10 Hz). Active movement keeps the original fixed step. The nearest observer still drives both channels for legacy callers.

The SlimeActivityQuery actor step evaluates both rates at the existing per-actor interrupt boundary. An earlier actor can still alert a later one in the same tick. The notifier owns the elapsed time and delivery history. Activity auditing uses the script path. Set `SLIME_NATIVE_ACTOR_LOD=0` to force that path. The gait step handles a complete set of legs per call, using the existing terrain callback and skeleton solver. Initialization and pivot group changes stay in QuadrupedGait. Set `SLIME_NATIVE_GAIT=0` to use the script gait. Run `./verify.ps1 actor_lod quadruped` with `SLIME_REQUIRE_ACTIVITY_STEPS=1` to require native comparisons.

Confirmed offscreen actors suppress pose work and normally recheck decisions at 1 Hz. Beyond 64 m from both observers, eligible quiet routines may also suspend selection and movement. Preserve collision, clocks and interrupt checks. A cut, approach, regained visibility or relevant event resumes work without replay. Shared mill visits, rabbit interactions, hunters and bed transitions stay active. Visibility never determines AI sight. Dragon flight always advances along the route, even when its presentation is culled. See [split LOD measurements](../../openspec/changes/split-actor-lod/measurements.md).

GM decision timing includes action execution on selection ticks only. Run `./verify.ps1 actor_lod world_activity wildlife water_menu settlement_life outpost meadow_animals mainland_dragon`. See [AI measurements](../../openspec/changes/share-ai-lod/measurements.md) and [habitat measurements](../../openspec/changes/unify-world-activity/measurements.md).

[Encounters](../../scripts/ai/encounter.gd) sample nearby visible actors of other kinds in the same physics world. Keep social attention separate from animal danger. Reuse the species' existing alert and safe distances for humans and burning companions. A visit must never consume a pickup, renew the guard alarm or redirect a worker. See [cross-species interactions](../design/phase4/creature-ai.md#跨物种相遇). Run `./verify.ps1 wildlife_encounters meadow_animals wildlife outpost mill_croft companion_outing slime_interactions`.

Habitat activation checks the player's cell and its eight neighbors against the original 64 m circle each tick. Hidden habitat hosts leave the encounter candidate groups. Camera occlusion only affects presentation and routine scheduling. Growing plots use the same 24 m near distance for intermediate mesh updates. Their clocks and harvests remain live. Run `./verify.ps1 background_simulation wildlife`.

## Wildlife movement and foraging

All eight species use the same manual utility composite as the companions and guards. Roaming animals share [one tree](../../scripts/ai/meadow.tres), including wild rabbits. The [contested rabbit](../../scripts/ai/forage_rabbit.tres) runs its own tree on the existing pose node. The [meadow branch](../../scripts/ai/meadow_branch.gd) binds each runtime leaf to the owner’s callbacks in tree order. Set the base score on the leaf. The species recipe names the actual reaction and rest actions. A distance bonus raises danger by up to 20 points. See the [creature production guide](../design/creature-production.md) for turning, starting, stopping and short companionship. Run `./verify.ps1 meadow_motion meadow_animals wildlife foraging meadow_hunt`.

All eight species use [procedural gait retargeting](../design/creature-production.md#程序化步态重定向). Select the support pattern in the species recipe. Apply ground contacts after movement, crouch and landing. Keep skin weights shared and contact anchors per actor. Release only the limbs used by each gesture. Both rabbit controllers must call `finish_step()` after `hop()`. Run `./verify.ps1 quadruped meadow_motion meadow_animals meadow_hunt foraging`.

The rabbit shares the [pose system](../../scripts/environment/meadow_pose.gd) with the fox, hedgehog, spotted fawn, red squirrel, hen, tortoise and raccoon. Foraging drives its hops from horizontal distance and its eating pose from bite progress. Each roaming [animal](../../scripts/ai/meadow_animal.gd) owns its selector, random stream and pose. All sense the same positions before moving, then check their next steps against occupied space. A new approach briefly interrupts a routine. Danger takes priority, and fleeing animals try to increase distance from both the player and fox. The terrace fox can interrupt the rabbit by hunting. Only the rabbit can consume the contested fruit among meadow animals. See [models and reactions](../design/phase4/creature-ai.md#草甸动物) and run `./verify.ps1 meadow_animals foraging`.

Rabbit decisions live in [Foraging](../../scripts/slime_forms/foraging.gd). Add a named leaf with its score to the rabbit tree and bind its action and optional read-only condition in `bind_behaviors()`. A failed condition skips scoring. The first highest finite positive score wins. Use `evaluate()` to preview the next action without changing `current`. The rabbit chooses the nearest visible berry on the contested bush or resting on the ground near its burrow. Recheck ownership before consuming. Foraging supplies hunt callbacks to the terrace fox before its brain is attached. Player danger outranks pursuit. A catch hides the rabbit and leaves food untouched. See [rabbit decisions](../design/phase4/creature-ai.md) and run `./verify.ps1 meadow_hunt foraging`.

[Action motion](../../scripts/ai/action_motion.gd) holds phase, elapsed time, speed and heading per actor. Start a motion once on entry and advance it from the winning action. Keep score conditions read-only. Use `steer()` for a proposed planar step in meters, with speed in m/s, acceleration in m/s² and turn rate in rad/s. The owner still checks clearance and contact, and cancels the motion on interruption. The terrace fox reuses its chase state for a short search after losing sight. The rabbit uses a separate instance for approach and escape. Run `./verify.ps1 action_motion meadow_hunt`.

Ordinary movement uses `travel()` to advance preparation, active travel and settling once per step. Meadow actors use `steer()` with the resulting pace. AI slimes use `Companion.ground_step()` and the same `stride()` budget along a checked segment. Keep turning and deformation in the slime pose. On outings, check the proposed step against obstacles and ground before applying it once. Cancel unused motion when a ride, jump, handoff or blocked route takes over. Run `./verify.ps1 ground_motion meadow_motion companion_outing home_berry_care slime_interactions`.

## Kingdom depths

In the playable kingdom depths, [the dungeon tree](../../scripts/ai/depths.tres) checks fear before pursuit and falls back to returning home. Each blackboard binds `system` to the encounter controller and `actor` to one inhabitant. The controller checks sight and elevation, cancels windup on a body change and stops aggression at cleared sites.

Rats and mud fear Water and hunt Primitive and Armor respectively. Spiders fear Fire and hunt Water. Guards fear Armor and hunt Fire. Against preferred prey the chase runs at 1.45× speed, windup falls from 0.48 to 0.24 seconds and a hit removes 0.08 volume instead of 0.04. All six share a 1.4 second damage cooldown. Verify with `./verify.ps1 depths_encounters`.

## Behavior tree resources

Edit the shared [companion](../../scripts/ai/companion.tres) and [resident](../../scripts/ai/resident.tres) trees in LimboAI. The [utility composite](../../scripts/ai/utility_branch.gd) registers the runtime leaves on each actor’s own meadow selector. Give each action a unique name, a score and a read-only eligibility check. The highest finite positive score wins. Child order breaks ties. Inspect `ai.current` for the last action or call `ai.evaluate()` for a read-only preview. See the [decision tables](../design/phase4/behavior-trees.md).

## Settlement routines and housing

[Settlement life](../../scripts/ai/settlement_life.gd) binds playable figures to independent selectors and their generated workstations. The [shared clock](../../scripts/ai/human_routine.gd) schedules work, meals and rest. A conversation needs two available neighbors within earshot. Noise interrupts it. A call must reach a local guard before the guard investigates the incident. Guard breaks yield to recovery, alert and return. Run `./verify.ps1 settlement_life outpost guard_contact depths_encounters`.

Human walkability checks pass two clearance rays and a floor ray to [the synchronous query batch](../../scripts/activity/physics_batch.gd). The first hit ends the scan. Only the floor can accept a step. Camera turns and slides use the same service for ordered ray and sphere sweeps. Exclusions and results never persist across calls. The script path remains available when the engine lacks native support.

Workers walking to work or meals wait if their route crosses the player’s footprint on the same floor. The courier pauses the current delivery until the way clears. Collision stays active. Run `./verify.ps1 poi_regions` to check the 205-tick walk through the old valley gate with the courier stationary and on duty, including the delivery resuming after the player passes.

The mill householder and seller register their own actions on separate utility selectors. The croft coordinates the afternoon greeting. Each person can interrupt it. A noise prompts investigation. An attack or a nearby unobstructed cry prompts a report at the porch. The guard walks to the reported location, even if the player is gone. The porch guard uses the resident tree. Only executing alert renews the guard’s alarm after sight is confirmed. Verify with `./verify.ps1 mill_neighbors mill_croft outpost guard_contact`.

[Settlement housing](../../scripts/ai/settlement_housing.gd) assigns beds in the site frame. During loading, [PCG navigation](../../scripts/pcg/resident_navigation.gd) builds ground-floor polygons from collision geometry and decks. The world cache stores those polygons and the assigned paths. Authored routes take precedence. Workers and local watches use furnished beds or bunks inside rooms approved by the building generator. Provide reachable housing at generation time even for solitary jobs. The pilgrim uses a cabin beside the camp and the fisher uses a room on the pier. Missing beds are generation errors. Never assign bare ground. Verify the south arch after allocation with settlement_life. Keep the aisle, other workstations and patrol stops clear. [Night routes](../../scripts/ai/night_route.gd) reverse on waking. Show the sleep label only after arrival. Deck guards use the patrol grid up to the porch and a private lane inside. The prison guard sleeps outside the locked bars and wakes on detection. Check settlement_routes and settlement_world after changing bed footprints.

At the mill, the baker, stallholder, porter and miller have separate beds in the east cottage. The porch guard rests from 21:00 to 01:15 and the market guard from 01:45 to 05:45. They use the upper bunks. The householder keeps the kitchen bed.

## Companions and home care

Each companion owns a [thermal response](../../scripts/ai/thermal_response.gd) with the same selector as meadow creatures. The late heat pass records a nearby sustained flame separately from damage. A cautious slime senses a 0.15 m gap. Bold slimes respond at contact. The selector ranks escape above cold and normal behavior. The tree moves the actor once. Juveniles still seek safe seats at 8 °C or colder.

[Home interactions](../../scripts/slime_forms/home_social.gd) borrow available nursery members for one shared activity. A worker, sleeper or dazed visitor remains in its original routine. Releasing a participant returns control to the nursery. Run `./verify.ps1 slime_interactions nursery fire_damage home_berry_care`.

Only the invited adult travels, after checking for dangerous heat. The original den cycles adults by birth order and skips home deliveries in progress. The outing owns field cargo, checks sight before picking fruit and releases cargo on dismissal or death. An active outpost supplies alert targets after updating its residents. The companion uses the existing guard damage and rest rules. Check with `./verify.ps1 companion_outing foraging outpost nursery`.

Each actor has a manually updated BTPlayer and private blackboard. Bind `system` to Colony or IslandOutpost and `person` to the resident record when applicable. The owner ticks the tree and holds growth, food ownership, path, caster and timer state.

With a home sac, [HomeCare](../../scripts/slime_forms/home_care.gd) selects nearby free adults before nursery play. One harvest and one delivery may run together. Deliveries prioritize empty dishes with a growing resident, then move the leaf reserve into storage. A lone adult can do both. Without a sac the oldest adult still brings one berry to the leaf. Check with `./verify.ps1 home_berry_care foraging companion_outing`.

Each tree executes one winning action and returns its status. No winner returns FAILURE. Up to three residents remain at home. The least recently fed growing child gets the next serving. After ten seconds hunger ties break in birth order. Each free resident owns an activity timer, energy, interest in visiting the player and a private random stream. A nap or meal does not restart a sibling’s activity. Towers and shared games have their own clocks. One visitor may nuzzle the player, jump to the sampled upper body extent, ride and hop down. A rider transfers load through the upper contact patch. Free flight removes the load. A jump can launch the rider and rapid acceleration can break grip. Count a toss only after recapture. A playful rider asks again after two catches, a cautious rider after three and a sleepy rider after four. The two invitation hops do not count. A quiet rider can keep sleeping during a walk. A natural wake includes two sleepy blinks and a stretch before dismount. Sudden launches and slips take priority. A slipped child blinks and may retry once. On a nap mat, the sleepy child has a one-in-three chance to turn once and sleep for another 3.2 seconds. All mat sleepers share the head rider’s wake pose before choosing their next activity. See [nursery interactions](../design/nursery.md). Verify with ./verify.ps1 head_contact head_play nursery_ride nursery_wake nursery_mat nursery. Leaving the den or becoming hot ends a visit. A return can wait for an awake visitor. Waiting, blocking or losing a cast still completes the step with SUCCESS.

Home priority is escape, brief reunion, feeding, assigned work, warming or nursery play, loaded delivery, fire visit, berry gathering and return. `Companion.grow()` latches adulthood at the growth cap. Diner selection is read-only. Nursery preparation and the tree share `Colony.in_nursery()`. Burn loss reduces volume down to the child floor and later oil meals can restore it. The late campfire pass advances `home.oil_reaction` after movement and spark travel. Ignition interrupts the visit and starts escape on the next eligible tick. After burnout the adult approaches the nearby parent or returns to the den before resuming work.

The first lit visit is clean warming. Later visits prefer leftovers. At the plot, only frozen oil fruit still in `resources.loose` can enter `dinner_cargo`. Delivery returns the same pickups to `resources.loose` and tracks them in `leftovers`. A blocked trip releases each unit once and shares the berry retry delay. The first presentation needs a nearby parent with a clear sight line. Timeout leaves dinner available. Recheck ownership before eating one unit. Hold at dinner through film onset and the intervention interval before approaching warmth. Dousing cancels the visit while digestion continues. Visits use the catalog cooldown across toggles. Verify with `./verify.ps1 campfire_dinner foraging phase_three`.

Preserve the form-switch guard. Update pickups, fruit, home companions in birth order and rabbits in order. Fruit and rabbits still advance without adults. Update residents after the shared cooldown, then advance any detached arrow and resolve the active attack. Only a hit on the current player body RID deals damage.

## Runtime and verification

The project includes the Windows and Linux x86-64 editor and release libraries, icons and licenses from [LimboAI v1.8.1](https://github.com/limbonaut/limboai/releases/tag/v1.8.1). The official GDExtension 4.6 archive has SHA-256 `0910411f8dbc0da8920f6c8bbbb6397c347cd9f2f193942468a702dfb11d5f0e`. Other targets need their matching libraries. Do not import demo scenes.

The launch and verification scripts run Godot import if the extension is unregistered. For direct CLI runs on a new checkout, run the console executable with `--headless --path . --import` first. Verify with `./verify.ps1 phase_three homestead foraging outpost guard_contact phase_three_loop`.
