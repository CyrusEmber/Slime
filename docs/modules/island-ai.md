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

Use [Runtime.attach_actor](../../scripts/activity/runtime.gd) to bind a scheduled actor. On each entry the LOD notifier resolves the current world once and registers the original parent with that runtime. Exit or release retires the entity. A view-only notifier attached directly with `ActorLOD.attach` leaves entity ownership to the existing logical slot. The scheduled component identifies the notifier for world-local diagnostics. The LOD notifier controls timing and visibility. Player form changes keep the same player entity.

Meadow animals and the play regions share the world's `agent` and `view` query. Region-owned animals use `Runtime.animals_for` and keep their ordered handles until the region is released. The handle on each WorldObject identifies the same row. Koi use LakeMotion, KoiSchoolMember and a behavior component by default. Set `SLIME_ECS_GROUP_KOI=0` before world creation for scalar fields. With grouped koi, `SLIME_ECS_SWAN_MOTION=1` opts swans into the same motion schema and ordered range read. Keep it off for play because dense callback tails and column storage increased. The school writes only its koi rows. Swans retain their own behavior and other species use local positions. Preview creates no animal rows.

Forest and wetland call `register_ranges` to add a live position probe. The original ordered loop is the default. Set `SLIME_ECS_ANIMAL_RANGES=1` for comparisons. The candidate can skip an idle group only while every member remains hidden and beyond FAR_M. Use each forest actor’s live world position and each wetland encounter’s child position, matching the ordered checks. A visible, near, displaced or invalid member restores the loop. At exactly 64 m the actor wakes. Run `./verify.ps1 native_ecs actor_lod biome_entry biome_forest biome_wetland biome_lake` to check these boundaries.

[Actor LOD](../../scripts/ai/actor_lod.gd) uses the [shared schedule](../../scripts/activity/schedule.gd). Set a stable gameplay identity before attaching the notifier. Residents, guards and meadow animals use separate simulation (`level`) and presentation (`visual_level`) decisions. Within 24 m of either player or camera, or during urgent actions, retain normal updates. Otherwise the player sets routine cadence (15 Hz through 64 m, then 5 Hz) and the camera sets pose cadence (30 Hz through 64 m, then 10 Hz). Active movement keeps the original fixed step. The nearest observer still drives both channels for legacy callers.

MeadowAnimal enables `prefer_near` and `use_ecs_phase`. After a near result, the notifier checks current world-space player distance at the next action. Within 24 m it can deliver FULL directly. Other registered meadow decisions use `SlimeECS.step_actor` with the current binding and the entity's `actor_phase`. Runtime attaches the query and rates to its own store and refreshes them when a profile is published. Rejected queries fall back to `SlimeActivityQuery.actor_step` at the same action point. Both entries share the scheduling algorithm. An earlier actor can still alert a later one in the same tick.

The notifier owns elapsed time and actual delivery history by default. For meadow comparisons, `SLIME_ECS_ACTOR_CLOCKS=1` lets native scheduling accumulate pose time and records a decision only when selection runs. This path skips the near shortcut. A rejected query or script scheduling returns the clocks to the notifier for the rest of the attachment. Activity auditing uses the script path. Set `SLIME_NATIVE_ACTOR_LOD=0` to force script scheduling.

Edit lake targets, interrupts and species behavior in [actor.gd](../../scripts/biomes/lake/actor.gd). [School](../../scripts/biomes/lake/school.gd) runs the same script decisions for ECS members. The native store validates ordered regional rows on read and again before committing the entire batch. The committed rows supply the pose. Run `./verify.ps1 native_ecs lake_fields biome_lake` for field permissions, replay, interruption and recovery.

Native lake queries resolve typed fields and koi exclusions on compilation. They retain schema IDs across relocation. Use `SLIME_ECS_LAKE_LOOKUPS=1` for name-count checks and `SLIME_ECS_LAKE_RESOLVE=runtime` for the diagnostic control. Leave both unset in play.

Lake poses require both the current region and the matching view column. The default native check also validates the binding object. Set `SLIME_ECS_LAKE_VIEWS=0` for the equivalent script checks. Both wetland paths use the same member order captured at mount.

Set `SLIME_ECS_ACTOR_PHASE` to one of `companion`, `resident`, `guard` or `depths` to compare only that family's scheduling with the existing meadow entity path. Selection happens at attachment and keeps each actor's original identity. The family still owns its decision and pose clocks. Run `./verify.ps1 actor_lod companion_outing settlement_life mill_neighbors guard_contact depths_encounters` with the matching selector and with it unset.

The dragon's separate `SLIME_ECS_FLIGHT=1` comparison advances flight time and samples the route. The controller still commits poses, lands and wakes. Run `./verify.ps1 mainland_dragon` for both modes.

The gait step handles a complete set of legs per call, using the existing terrain callback and skeleton solver. Initialization and pivot group changes stay in QuadrupedGait. Set `SLIME_NATIVE_GAIT=0` to use the script gait. Run `./verify.ps1 native_ecs actor_lod meadow_motion quadruped biome_lake` with `SLIME_REQUIRE_ACTIVITY_STEPS=1` to require native comparisons.

The meadow group senses once, shares direct warnings and acts in roster order. At each turn, convert the player center through the current parent. A nested group update cannot deliver the pending turn again. Leaving the tree cancels the turn even if the same node returns immediately. After a brain callback, check the attachment before moving. Publish each visible occupant’s position before the next landing check. A replacement takes its first turn with the next sensed group. Keep other owners’ positions, including the den rabbit.

The script checks terrain, range, occupancy policy and the body probe. Set `SLIME_NATIVE_ANIMAL_LANDING=1` to compare only the clearance calculation. It stays off during play. Run `./verify.ps1 meadow_motion` with `SLIME_REQUIRE_ACTIVITY_NATIVE=1` to check both implementations.

Confirmed offscreen actors suppress pose work and normally recheck decisions at 1 Hz. Beyond 64 m from both observers, eligible quiet routines may also suspend selection and movement. Preserve collision, clocks and interrupt checks. A cut, approach, regained visibility or relevant event resumes work without replay. Shared mill visits, rabbit interactions, hunters and bed transitions stay active. Visibility never determines AI sight. Dragon flight always advances along the route, even when its presentation is culled. See [split LOD measurements](../../openspec/changes/split-actor-lod/measurements.md).

GM decision timing includes action execution on selection ticks only. Run `./verify.ps1 actor_lod world_activity wildlife water_menu settlement_life outpost meadow_animals mainland_dragon`. See [AI measurements](../../openspec/changes/share-ai-lod/measurements.md) and [habitat measurements](../../openspec/changes/unify-world-activity/measurements.md).

### 相遇与栖息地

[Encounters](../../scripts/ai/encounter.gd) sample nearby visible actors of other kinds in the same physics world. Keep social attention separate from animal danger. Reuse the species' existing alert and safe distances for humans and burning companions. A visit must never consume a pickup, renew the guard alarm or redirect a worker. See [cross-species interactions](../design/world/creature-ai.md#跨物种相遇). Run `./verify.ps1 wildlife_encounters meadow_animals wildlife outpost mill_croft companion_outing slime_interactions`.

Habitat activation checks the player's cell and its eight neighbors against the original 64 m circle each tick. Hidden habitat hosts leave the encounter candidate groups. Camera occlusion only affects presentation and routine scheduling. Growing plots use the same 24 m near distance for intermediate mesh updates. Their clocks and harvests remain live. Run `./verify.ps1 background_simulation wildlife`.

## Wildlife movement and foraging

All eight species use the same manual utility composite as the companions and guards. Roaming animals share [one tree](../../scripts/ai/meadow.tres), including wild rabbits. The [contested rabbit](../../scripts/ai/forage_rabbit.tres) runs its own tree on the existing pose node. The [meadow branch](../../scripts/ai/meadow_branch.gd) binds each runtime leaf to the owner’s callbacks in tree order. Set the base score on the leaf. The species recipe names the actual reaction and rest actions. A distance bonus raises danger by up to 20 points. See the [creature production guide](../design/creature-production.md) for turning, starting, stopping and short companionship. Run `./verify.ps1 meadow_motion meadow_animals wildlife foraging meadow_hunt`.

All eight species use [procedural gait retargeting](../design/creature-production.md#程序化步态重定向). Select the support pattern in the species recipe. Apply ground contacts after movement, crouch and landing. Keep skin weights shared and contact anchors per actor. Release only the limbs used by each gesture. Both rabbit controllers must call `finish_step()` after `hop()`. Run `./verify.ps1 quadruped meadow_motion meadow_animals meadow_hunt foraging`.

The rabbit shares the [pose system](../../scripts/environment/meadow_pose.gd) with the fox, hedgehog, spotted fawn, red squirrel, hen, tortoise and raccoon. Foraging drives its hops from horizontal distance and its eating pose from bite progress. Each roaming [animal](../../scripts/ai/meadow_animal.gd) owns its selector, random stream and pose. All sense the same positions before moving, then check their next steps against occupied space. A new approach briefly interrupts a routine. Danger takes priority, and fleeing animals try to increase distance from both the player and fox. The terrace fox can interrupt the rabbit by hunting. Only the rabbit can consume the contested fruit among meadow animals. See [models and reactions](../design/world/creature-ai.md#草甸动物) and run `./verify.ps1 meadow_animals foraging`.

Rabbit decisions live in [Foraging](../../scripts/slime_forms/foraging.gd). Add a named leaf with its score to the rabbit tree and bind its action and optional read-only condition in `bind_behaviors()`. A failed condition skips scoring. The first highest finite positive score wins. Use `evaluate()` to preview the next action without changing `current`. The rabbit chooses the nearest visible berry on the contested bush or resting on the ground near its burrow. Recheck ownership before consuming. Foraging supplies hunt callbacks to the terrace fox before its brain is attached. Player danger outranks pursuit. See [rabbit decisions](../design/world/creature-ai.md) and run `./verify.ps1 meadow_hunt foraging`.

The burrow owns one logical slot for the current world. A catch leaves food untouched and frees the rabbit's pose, brain, encounter and LOD nodes. Foraging advances the original timers while the slot has no view. It checks food availability before peeking and mounts the next rabbit on the same slot for the first peek or departure. Player distance is read on the wake step. A visitor who has already left cannot scare the new rabbit. Ordinary retreats keep the existing rabbit. See the [lifecycle checks and local measurements](../../openspec/changes/evolve-slime-ecs-v4/burrow-measurements.md).

[Action motion](../../scripts/ai/action_motion.gd) holds phase, elapsed time, speed and heading per actor. Start a motion once on entry and advance it from the winning action. Keep score conditions read-only. Use `steer()` for a proposed planar step in meters, with speed in m/s, acceleration in m/s² and turn rate in rad/s. The owner still checks clearance and contact, and cancels the motion on interruption. The terrace fox reuses its chase state for a short search after losing sight. The rabbit uses a separate instance for approach and escape. Run `./verify.ps1 action_motion meadow_hunt`.

Ordinary movement uses `travel()` to advance preparation, active travel and settling once per step. Meadow actors use `steer()` with the resulting pace. AI slimes use `Companion.ground_step()` and the same `stride()` budget along a checked segment. Keep turning and deformation in the slime pose. On outings, check the proposed step against obstacles and ground before applying it once. Cancel unused motion when a ride, jump, handoff or blocked route takes over. Run `./verify.ps1 ground_motion meadow_motion companion_outing home_berry_care slime_interactions`.

## Kingdom depths

In the playable kingdom depths, [the dungeon tree](../../scripts/ai/depths.tres) checks fear before pursuit and falls back to returning home. Each blackboard binds `system` to the encounter controller and `actor` to one inhabitant. The controller checks sight and elevation, cancels windup on a body change and stops aggression at cleared sites. Each physics tick belongs to one encounter update. A form change during a decision ends the current pass before the next inhabitant can act on the old player position.

Rats and mud fear Water and hunt Primitive and Armor respectively. Spiders fear Fire and hunt Water. Guards fear Armor and hunt Fire. Against preferred prey the chase runs at 1.45× speed, windup falls from 0.48 to 0.24 seconds and a hit removes 0.08 volume instead of 0.04. All six share a 1.4 second damage cooldown. Verify with `./verify.ps1 depths_encounters`.

## Behavior tree resources

Edit the shared [companion](../../scripts/ai/companion.tres) and [resident](../../scripts/ai/resident.tres) trees in LimboAI. The [utility composite](../../scripts/ai/utility_branch.gd) registers the runtime leaves on each actor’s own meadow selector. Give each action a unique name, a score and a read-only eligibility check. The highest finite positive score wins. Child order breaks ties. Inspect `ai.current` for the last action or call `ai.evaluate()` for a read-only preview. See the [decision tables](../design/world/behavior-trees.md).

## Settlement routines and housing

[Settlement life](../../scripts/ai/settlement_life.gd) binds playable figures to independent selectors and their generated workstations. The [shared clock](../../scripts/ai/human_routine.gd) schedules work, meals and rest. A conversation needs two available neighbors within earshot. Noise interrupts it. A call must reach a local guard before the guard investigates the incident. Guard breaks yield to recovery, alert and return. Run `./verify.ps1 settlement_life outpost guard_contact depths_encounters`.

Stationary residents still update their clocks, choose actions, turn, and refresh captions. Reuse the last body and pose only after publishing zero velocity and checking the current transform, activity, collision posture and pose visibility. The independent pilgrim keeps its own presentation. Set `SLIME_WORKER_COMMIT=0` for the full submission path. See [paired measurements](../../openspec/changes/evolve-slime-ecs-v4/worker-measurements.md).

Human walkability checks pass two clearance rays and a floor ray to [the synchronous query batch](../../scripts/activity/physics_batch.gd). The first hit ends the scan. Only the floor can accept a step. Camera turns and slides use the same service for ordered ray and sphere sweeps. Exclusions and results never persist across calls. The script path remains available when the engine lacks native support.

Workers walking to work or meals wait if their route crosses the player’s footprint on the same floor. The courier pauses the current delivery until the way clears. Collision stays active. Run `./verify.ps1 poi_regions` to check the 205-tick walk through the old valley gate with the courier stationary and on duty, including the delivery resuming after the player passes.

The mill householder and seller register their own actions on separate utility selectors. The croft coordinates the afternoon greeting. Each person can interrupt it. A noise prompts investigation. An attack or a nearby unobstructed cry prompts a report at the porch. The guard walks to the reported location, even if the player is gone. The porch guard uses the resident tree. Only executing alert renews the guard’s alarm after sight is confirmed. Verify with `./verify.ps1 mill_neighbors mill_croft outpost guard_contact`.

[Settlement housing](../../scripts/ai/settlement_housing.gd) assigns beds in the site frame. During loading, [PCG navigation](../../scripts/pcg/resident_navigation.gd) builds ground-floor polygons from collision geometry and decks. The world cache stores those polygons and the assigned paths. Authored routes take precedence. Workers and local watches use furnished beds or bunks inside rooms approved by the building generator. Provide reachable housing at generation time even for solitary jobs. The pilgrim uses a cabin beside the camp and the fisher uses a room on the pier. Missing beds are generation errors. Never assign bare ground. Verify the south arch after allocation with settlement_life. Keep the aisle, other workstations and patrol stops clear. [Night routes](../../scripts/ai/night_route.gd) reverse on waking. Show the sleep label only after arrival. Deck guards use the patrol grid up to the porch and a private lane inside. The prison guard sleeps outside the locked bars and wakes on detection. Check settlement_routes and settlement_world after changing bed footprints.

At the mill, the baker, stallholder, porter and miller have separate beds in the east cottage. The porch guard rests from 21:00 to 01:15 and the market guard from 01:45 to 05:45. They use the upper bunks. The householder keeps the kitchen bed.

## Companions and home care

- 每名角色有独立黑板和手动更新的 BTPlayer。`system` 绑定 Colony 或 IslandOutpost，`person` 指向居民记录。所有者持有成长、物权、路径、施法与计时。只执行获胜动作，无胜者返回 FAILURE。等待、阻塞或失去施法机会仍以 SUCCESS 完成该步。
- [热反应](../../scripts/ai/thermal_response.gd)独立于持续火伤。谨慎个体提前 0.15 米感知，大胆个体接触才响应。逃生优先，幼体在 8°C 及以下寻找安全座位。[家园社交](../../scripts/slime_forms/home_social.gd)只借用空闲成员，结束归还控制。`./verify.ps1 slime_interactions nursery fire_damage home_berry_care`。
- 随行按出生顺序邀请一名成年个体，跳过送货者并先查热危险。出行系统持有货物，采果前验视线，解散或死亡时释放。岗哨更新居民后才提供警报目标。同伴复用守卫伤害与休息规则。`./verify.ps1 companion_outing foraging outpost nursery`。
- [HomeCare](../../scripts/slime_forms/home_care.gd)先于玩耍选空闲成人。可并行一次采收和一次投送，独居成人也能完成两项。优先喂养，再收叶面存粮。库存与取消见[家园事务](inventory.md#home-workers-and-foraging)。`./verify.ps1 home_berry_care foraging companion_outing`。

### 育幼与骑乘

每名居民独立计时、能量、来访意愿与随机流，叠塔和共享游戏另计时。最多三名居家居民，优先最久未进食且仍在成长的幼体，十秒后同等饥饿按出生顺序。`Companion.grow()` 达上限后锁定成年。选餐只读，育幼判定共用 `Colony.in_nursery()`。

每个有效步在感知后、选餐前推进咀嚼和饱腹。只有当前用餐的幼体实际吃到一口才更新进餐计时。离开育幼组时暂停活动体力，隐藏模型不暂停模拟。移动后玩家和居民用 `OilReaction.step_in_field()` 各结算一次消化与热接触。运行 `./verify.ps1 resident_life nursery fire_damage oil_digestion`。

骑乘按头顶采样位置着陆，接触片传递载荷，离体即卸载。起跳可抛起，急加速可脱手。接回才计数，邀请的两次小跳不算。活泼、谨慎、困倦个体分别在 2、3、4 次后再邀请。自然醒先眨眼两次再伸展，被抛起和滑落优先，滑落后最多重试一次。睡垫上有三分之一概率翻身续睡 3.2 秒。离巢或发热结束来访，回巢可等待清醒个体。见[育幼互动](../design/nursery.md)，运行 `./verify.ps1 head_contact head_play nursery_ride nursery_wake nursery_mat nursery`。

### 营火与更新顺序

家园优先级依次为逃生、短暂团聚、进食、工作、取暖或玩耍、带货投送、营火访问、采果、回巢。火伤不低于幼体下限，后续油餐可恢复。移动与火星之后推进 `home.oil_reaction`。点燃中断来访，下个有效步逃离。熄灭后先靠近亲体或回巢。

首次只取暖，之后优先剩饭。只能从 `resources.loose` 取冻结的油果到 `dinner_cargo`，送达后原物退回并记入 `leftovers`。阻塞时逐件释放一次，复用浆果重试延迟。首次展示需亲体在附近且可见，超时仍可吃。进食前重验所有权，等油膜和干预期后再靠近火源。浇灭取消访问，消化继续，开关营火不重置冷却。`./verify.ps1 campfire_dinner foraging phase_three`。

Preserve the form-switch guard. Update pickups, fruit, home companions in birth order and rabbits in order. Fruit and rabbits still advance without adults. Update residents after the shared cooldown, then advance any detached arrow and resolve the active attack. Only a hit on the current player body RID deals damage.

## Runtime and verification

The project includes the Windows and Linux x86-64 editor and release libraries, icons and licenses from [LimboAI v1.8.1](https://github.com/limbonaut/limboai/releases/tag/v1.8.1). The official GDExtension 4.6 archive has SHA-256 `0910411f8dbc0da8920f6c8bbbb6397c347cd9f2f193942468a702dfb11d5f0e`. Other targets need their matching libraries. Do not import demo scenes.

The launch and verification scripts run Godot import if the extension is unregistered. For direct CLI runs on a new checkout, run the console executable with `--headless --path . --import` first. Verify with `./verify.ps1 phase_three homestead foraging outpost guard_contact phase_three_loop`.
