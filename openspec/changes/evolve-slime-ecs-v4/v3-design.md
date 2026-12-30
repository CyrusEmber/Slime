# Slime ECS 3.0 design

> Historical 3.0 record. [4.0 design](design.md) and [4.0 tasks](tasks.md) supersede the rollout and version dependencies below. Prior measurements keep their original scope.

## Decision and baseline

**Build on [2.0 execution](specs/entity-execution/spec.md).** Reuse the world store, generational handles, roster, activity scheduler, [ActorLOD](../../../scripts/ai/actor_lod.gd) profiles and phases, native batches and traces. Keep one clock and one commit at each existing action point. Use whichever path the [module handoff](v3-tasks.md#parallel-work-with-20) verified, including the fallback when a candidate stays disabled. Keep discarded roster copies and duplicate clock experiments out of 3.0.

**Use one signature bit per independently attachable component.** The [store](../../../engine/modules/slime_jolt/slime_ecs.h) has 63 usable membership bits. The [lake pilot](#lake-pilot) targets N + 3 definitions in place of N + 14 for N other definitions in [world registration](../../../scripts/activity/runtime.gd). The grouping follows lifetime and actual consumers. Recount all enabled definitions, including Slime components, before switching layouts. Report signature use and allocated column bytes separately. All 14 koi values remain.

## Storage and query boundary

Extend the existing registry, Query, Chunk and row masks in place.

| Identifier | Scope | Use |
| --- | --- | --- |
| `ComponentID` | Store | Membership, dependencies and required, any, excluded and optional query terms. Only component IDs consume signature bits. |
| `FieldID` | Store | A qualified field such as `LakeMotion.speed`. Compile read and write sets by field, including IDs above 63. Include permissions and the existing filter strategy in query cache identity. |
| `ColumnIndex` | Layout | Resolve each present field to a packed column for that layout. Missing optional components yield no column. Re-resolve after relocation. |

Keep tags column-free and map each legacy scalar to one field with its existing name. Validate the complete descriptor, types, defaults and dependencies before publication. Add, remove and relocate all fields together, including swap removal. An individual field write keeps membership stable. Preserve failure isolation, structural safe points, deadline invalidation and row mask invalidation on writes, moves and restore.

Audit every field-indexed mask shift in [the store](../../../engine/modules/slime_jolt/slime_ecs.cpp), [activity steps](../../../engine/modules/slime_jolt/slime_activity_steps.cpp) and native consumers, including actor, production, flight, lake, filtering, integration, projection and persistence. Keep component masks only for membership. Extend the existing native test with a field above 63 and a denied sibling write to catch truncation or permission aliasing.

## Slime body and control

**Keep the individual and its physical body alive when the controller changes.** Start the crowd run with a player and an AI companion each driving a native cage. Prepare a lightweight companion for full physics before the player takes it over and returns it to AI. No spawn, teleport, form rebuild or fidelity switch occurs during handoff.

### Ownership and interface

Keep the existing player key and one world entity per individual. Use [logical_actor](../../../scripts/world/world_object.gd) and [Runtime.attach_view](../../../scripts/activity/runtime.gd) for individuals that outlive a view. A disposable view can detach while the individual survives. Check world, entity, attachment and physical binding generation before accepting callbacks. Keep temporary actors on `register_actor` and its retirement path. Preserve [player exit](../../../scripts/slime_forms/player.gd) cleanup and [lifetime checks](../../../tests/test_activity_runtime.gd). Retire a persistent individual only on actual removal or world teardown.

Translate device input and camera direction, or a companion goal and measured position, to one typed motion sample. Deliver direction, strength, held actions and ordered press/release edges once per physics step. Preserve soft normalization, stone analog strength and solver timing. Only the active driver can submit actions for that individual.

Validate the new assignments together at a step boundary. Give the previous body its own AI or neutral input. Invalidate old samples and uncommitted charges, require a fresh press for held actions and preserve committed effects. Resume AI from current observations. Resolve camera, HUD, load and interactions through the controlled handle. Check its capabilities and reject unavailable actions without falling back to the original player's bag.

**Temporary control and saves.** Keep original gameplay roles and ownership throughout takeover. After gameplay commits, project authoritative state through [survival_world](../../../scripts/slime_forms/survival_world.gd) into the existing [snapshot](../../../scripts/slime_forms/survival_snapshot.gd) by original player, resident order or traveler identity, including each owner's cargo. During takeover restrict actions to states those records can represent. On load rebuild transient ECS fields from those records and return control to the original player. Never persist driver, binding or LOD handles.

### Slime physics LOD

**Bound the number of active soft-body solves even when every AI is nearby.** Keep physical representation independent of controller, AI decision rate and visual LOD. Reuse [world activity](../../../docs/design/world/world-activity.md) for world ownership, candidates and urgent wakes. Slime physics owns admission and safe changes of representation. Keep existing activity thresholds, step duration, solver precision and gameplay rules.

| Representation | When to use it | Motion authority |
| --- | --- | --- |
| Full body | The controlled Slime, a prepared takeover target and interactions requiring deformation or exact body contact. Other eligible AI can use spare capacity. | Existing [XPBD cage](../../../engine/modules/slime_jolt/slime_cage_3d.h) or the form's regular rigid body. Sample the solved center and velocity. |
| Lightweight body | Ordinary AI following, approaching food or moving in a crowd, including excess near AI. | A regional ECS batch consumes movement goals and applies checked ground movement, clearance, occupancy and stopping. Retain required collision and interaction queries. No live XPBD solve for this individual. |
| Inactive region | Only where existing simulation rules already allow sleep with a reliable wake source. | The logical owner keeps identity and due events. Wake before interaction. Active Slimes lacking a safe sleep path remain simulated. |

**Movement.** Start with a volume-scaled body shape swept from the last committed center to the proposed position. Check slope, support, walls, braking, clearance and occupied landings. Use existing hit and reach rules. Try a simple Jolt sphere or capsule body only if the sweep cannot meet collision or cost requirements. Keep stone on its rigid path and defer reduced cages.

For a mixed-size group, obtain each resting radius from the same form and volume used to build its cage. Refresh the player's radius on rebuild. Include the largest neighbor in the search bounds, then use the sum of each pair's radii for clearance in 3D. Preserve action order within the movement batch, including moves across cell boundaries. Earlier accepted centers block later moves in the same step. Full bodies only supply obstacles.

**Crowd data.** Group intent (direction, pace, step and actions) and physics state (representation, request, protection, last switch and solved motion) in `SlimeMotionIntent` and `SlimePhysics`. Keep membership stable across mode changes. Full bodies publish read-only motion snapshots. Lightweight rows alone accept batch displacement. Deliver each input once and preserve ordered observations. Avoid individual field round trips through GDScript.

**Capacity.** Expose only `max_full_soft_bodies`, `full_body_distance` and `max_transitions_per_tick` per world. Tune internal takeover reserve, wider exit distance and minimum residence time from measured costs. Pin the player. Count prepared cages against capacity and rank protected interactions before imminent contacts and nearby AI, breaking ties by stable individual order. Limit optional switches per tick. Stop optional admissions at capacity, including when the entire crowd is nearby. Never drive gameplay from live frame time.

**Creation cost.** Reuse [validated tetrahedral geometry](../../../engine/README.md#explicit-tetrahedra-and-gpu-skinning-on-2026-12-19) before tree attachment. Keep one [rest template](../../../engine/native/cage_template.h) per Jolt space for the player and AI using the same tetrahedral body. Copy the optimized constraints and solver order only for an exact match of the local surface, volume topology, edge compliance and shrink factor. Bypass pinned or offset input geometry. Keep the mesh mapping, motion, contacts and forces private to each body. The first build and changes of shape still pay the construction cost. During promotion flush the initial transform before applying launch velocity because Jolt clears vertex velocities on placement.

**Surface data.** The [shared controller](../../../scripts/slime/slime_controller.gd) keeps the last welded rest surface. Equal vertex count and ordered triangle indices allow read-only neighbor and hinge reuse across sizes. Area weights and volume also require equal positions. Each cage owns its weight copy and bending impulses. Unwelded meshes and the script fallback still build their own data.

**Pressure.** Ordinary proximity, threats, fire and damage stay on the current representation. Resolve supported jumps and knockback there too. Use bounded approach speed and preparation time to prewarm for exact deformation, squeezing, rider support, constrained cargo or unsupported impacts. Retain a full body through airborne motion, charges, unresolved impacts and constraints. Demote only on stable, clear support. If a required interaction exceeds capacity, honor it, record the reason and peak overrun and suspend optional promotions. A shared hazard alone cannot promote a whole group.

Only an interaction owner anticipating exact contact supplies a target sphere and velocity for the current step. Predict the first intersection along relative motion within the preparation window. Discard missed or receding approaches. Rank valid forecasts by arrival time ahead of ordinary distance admissions, within both optional budgets. Check support before releasing another cage. The owner still signals actual constraints separately.

**Transition.** At a physics boundary validate identity and binding. Carry center, velocity, heading, volume, mass, form, load, action timers and any unconsumed impulse in `BodyTransferState`. Apply the impulse exactly once. Prepare without a second active collider or solver. Recompute support, ground, water and contact state from the initialized body. Discard old solver caches. Respect form initialization and first-step handling. Transfer authority once ready, retire the old binding and ignore its late callbacks. Blend visuals only. Preserve inventory, exposure and goals. On failure continue on the original path. Complete promotion before changing drivers. Failed preparation leaves both assignments intact.

**One crowd comparison.** Use a configurable test population in the existing generated world, keeping the home companion limit unchanged. Fix seed, density, goals and actor count. Toggle full versus mixed for a feasible identical workload. Start with a few actors and increase past capacity, for example 30–50 or 100–200. Larger stress samples are optional. Logical-only counts cannot establish physics savings. Include dense approach, harvest near fire, takeover, save and retreat in one fixture. Check restored roles off the timed path. Record active and prepared cages, lightweight count, switches, protected overruns, physics-step P95/P99 and activation peaks. Use [existing cage metrics](../../../tests/test_xpbd_player.gd) to confirm released cages stop solving. Keep the player baseline and adopt defaults only after a repeatable crowd improvement without a player regression.

### Reuse assessment

| Existing path | Available reuse | Boundary to preserve |
| --- | --- | --- |
| [Soft](../../../scripts/slime_forms/water.gd) and [rigid](../../../scripts/slime_forms/stone.gd) wrappers | Share the form factory and existing center, velocity, extent, support, water, RID and cargo calls. Use the same profile for either source. | A soft root may sit at the origin. Use `body_center()`. Keep form-specific support and collision rules. |
| [Colony](../../../scripts/slime_forms/colony.gd), [encounter](../../../scripts/ai/encounter.gd) and [outing](../../../scripts/slime_forms/companion_outing.gd) | Reuse sensing, threat priority, follow and berry selection. Split goal selection from movement. Pass the leader and self explicitly, recheck reach and visibility from measured positions before pickup. | Avoid self-follow after takeover. Keep sensing before movement. Direct pose writes, recovery teleport and [stride approximation](../../../scripts/ai/action_motion.gd) belong to the lightweight path only. |
| [Guard](../../../scripts/slime_forms/primitive_guard.gd), [pounce and water combat](../../../scripts/slime_forms/water_combat.gd) and [cargo](../../../scripts/slime_forms/resources.gd) | Route authorized requests to existing capability checks and outcomes. Bind effects to the acting individual. | Preserve hit windows, valid targets, capacity and item ownership. Do not copy player UI or grant AI every player action. |
| [Oil reaction](../../../scripts/slime_forms/oil_reaction.gd) and [family heat](../../../scripts/slime_forms/family_heat.gd) | Reuse existing per-individual reaction state as a handoff test. | One reaction update per eligible step. Keep exposure and washing with the original body, including rebuild protection. |
| [Replay and physical tests](../../../tests/test_xpbd_player.gd) | A future replay or editor preview can supply the same sample directly. | No new editor or autonomous rules engine. Keep the existing player input tests as an independent reference. |

The [actor contract](../../specs/actor-contracts/spec.md) keeps capabilities optional. Apply this motor only to compatible Slimes. Lake motion remains a separate integration. The [Slime acceptance scenarios](specs/slime-control/spec.md) require actual AI movement and a real transfer before claiming reuse.

## World simulation

Use the same world handles across all six systems. Each owner below commits its state at the existing gameplay point. Replace the old writer when migrating a value. Count new grouped definitions against the signature budget before registration.

### 1. Spatial perception and target search

Share a world-space query interface over [the pickup grid](../../../scripts/activity/spatial_index.gd), [encounter observers](../../../scripts/ai/encounter.gd) and the existing heat snapshot. Keep their distinct storage and update times. Convert world bounds to local grid coordinates at the adapter and preserve provider ordering. Reuse native candidate batches without building a second per-tick index of all entities.

Use `body_center()` for a soft body's location, committed centers for lightweight bodies and the actual support point, sensing point or physical radius required by each check. Validate world and generation and recheck movement, membership, ownership and eligibility before committing an action.

Start with [companion berries](../../../scripts/slime_forms/companion_outing.gd), [meadow food](../../../scripts/biomes/meadow/encounter.gd) and [floating lake food](../../../scripts/biomes/lake/region.gd). Cover all active feeding areas. Preserve each consumer's height, diet, line of sight, range and tie rules. Recheck eligibility at the action point.

### 2. Life and metabolism

The individual owns health or volume, growth and maturity, satiety, chewing and activity energy where supported. Group existing timers and growth by writer and update cadence in typed ECS fields, starting with [residents](../../../scripts/slime_forms/colony.gd) and [nursery activity](../../../scripts/slime_forms/nursery.gd). Preserve species rules, random streams and meal order. Apply each committed meal, heat loss or growth event once. A mature companion stays mature after volume loss.

Use game time and retain the order of sensing, decisions and feeding. Deliver due changes before the next dependent read. Hidden models, controller changes and physics LOD transitions cannot reset these values. Keep the existing needs and rates. Add a group only when its first batch consumes it.

### 3. Heat, burning and environmental reactions

[FamilyHeat](../../../scripts/slime_forms/family_heat.gd) captures emitters before resolving receivers. Use segment bounds including radius for candidate filtering within that snapshot. Query nearby sources, then use [HeatField](../../../scripts/slime_forms/heat_field.gd) for exact reach and source exclusion. Preserve both the strongest contact and the nearest sustained flame for avoidance. Sparks cannot become warning sources. New ignitions contribute on the next snapshot.

Keep [OilReaction](../../../scripts/slime_forms/oil_reaction.gd) as the sole writer of reaction timers. Batch exposure inputs and retain ignition, washing, damage and rebuild protection at their existing times. Visibility never suppresses exposure.

### 4. Item state and ownership

Keep the pickup entity and stable item key. Add a small `ItemTransfer` operation to the [resource owner](../../../scripts/slime_forms/resources.gd) for ground, body, backpack, companion cargo, storage, processing and consumption. Targets and proximity lists never claim an item. Preserve [home delivery](../../../scripts/slime_forms/home_care.gd) ownership until handover and [outing cargo](../../../scripts/slime_forms/companion_outing.gd) ownership during travel.

Validate generation, expected holder, eligibility, reach, capacity and recipe inputs. Reserve outputs before mutation. In current action order commit source, destination, lookup eligibility and outputs together or leave them unchanged. The first successful transfer immediately excludes later claimants. Notify after success. Route release, death drops, harvest and [restore](../../../scripts/slime_forms/survival_world.gd) through these rules without replaying rewards.

Keep item atomicity local to that operation. Deferred ECS structure changes run at the existing safe point after readers exit. `flush_changes()` can partially succeed. Never rely on it as a transaction, flush the whole world per pickup or undo unrelated work.
### 5. Group movement and avoidance

Reuse [Slime physics LOD](#slime-physics-lod) motion rows and the neighbor query above. Share [meadow](../../../scripts/ai/meadow_animal.gd) neighbor and landing checks only where support and clearance semantics match. Carry leader, offset, pace and clearance only where needed. Batch local steering candidates. Recheck occupied space, support and obstacles in action order. Publish accepted displacement before a later actor tests the same landing. Interruptions invalidate old goals immediately.

Full bodies receive steering intent and report solved positions. Lightweight bodies use checked displacement. Keep one position writer per actor. Avoidance cannot introduce a second movement tick. Prevent self-follow on takeover and retain species-specific movement constraints.

### 6. Crops and resource regrowth

Connect ownership commits to plot entities and the [crop deadline queue](../../../scripts/slime_forms/crop_plot.gd). Preserve partial harvests. When the last pickup leaves a plot, start regrowth once without consuming the detachment step. Rate changes preserve remaining work. Hidden views cannot create yields. Revalidate plot identity and generation on wake.

Mark the plot dirty on committed detachment. Keep `_sync_seats()` as a guard until direct loose-item edits and in-place unfreezing also notify the plot. Then remove the redundant scan. Keep planted items and the current plot queue authoritative.

Keep [quota refills](../../../scripts/slime_forms/survival_crops.gd), [contested fruit](../../../scripts/slime_forms/foraging.gd) and [meadow tree regrowth](../../../scripts/biomes/meadow/runtime.gd) distinct. Maintain quota eligibility from committed transfers, including released fruit and death drops wherever the current quota counts them. A local radius search would miss those. Preserve independent bush exclusions and the existing meadow tree `regrow` column. Keep one clock per source. Restore remaining work under the [existing save rules](../../../docs/modules/inventory.md) without offline advancement or duplicate harvests.

## Lake pilot

The table maps every current `koi_` suffix exactly once. The proposed names describe the first trial. Group fields that attach and retire together. Split a group when a real consumer needs an independent lifetime or dependency.

| Component | Current suffixes | Owner and meaning |
| --- | --- | --- |
| `KoiSchoolMember` | `order`, `member`, `origin`, `surface` | The region sets the habitat and formation slot at registration. Only the region repairs batch order. Removing a fish must preserve survivor formation slots. |
| `LakeMotion` | `position`, `speed`, `yaw`, `phase` | The active species controller owns position in the lake simulation frame, speed in m/s, heading and travel phase in radians. Pose delivery reads the result. |
| `KoiBehavior` | `action`, `elapsed`, `clock`, `cooldown`, `flee`, `fed` | The koi kernel owns the action, its age, simulation time, escape cooldown, escape direction and feeding latch. Preserve the existing interrupt and resume writes between steps. |

Require region membership for school data. Koi behavior requires school data and motion. Motion has no koi dependency. Keep the proposed groups transient as in the current lake. Preserve the separate pause filter on the action field. The original order index guards event delivery, while the member index determines formation and jump timing. The two clocks also differ. Entering an action resets its age while swimming time continues.

## Proof of reuse

[Lake actors](../../../scripts/biomes/lake/actor.gd) already share movement, turning and distance-based phase advancement. Use koi and swans as the first pair. Check coordinate frame, units, precision, update point, reset behavior, source of truth and persistence before sharing a field. A shared schema permits different writers on disjoint rows. Each entity has one motion writer per step.

1. Migrate koi alone. Change the field mapping in [the native kernel](../../../engine/modules/slime_jolt/lake_processor.cpp). Retain region-local handle lookup, whole-batch validation, math and event order. Preserve the current batch output and the serial reference for replay.
2. With koi fixed, add motion to swans. Hold the 2.0 sensing and pose paths constant. Consume the same motion schema at the existing swan action point. Keep nest selection, warning, peck, repel and flight in the swan controller. Retain each species' phase multiplier. Avoid a second mutable copy and per-field script round trips.
3. Exercise a real shared read in the lake's existing range check, with the current fallback for actors without motion. Preserve the original observation point and early exit. A mixed read must not advance any actor. Restrict koi writes by the school and behavior components and current regional handles.

A swan cooldown controls defensive behavior. A koi cooldown gates escape. Equal types and units alone do not justify merging them. A second species must actually consume the component before claiming reuse. If the shared read or writer regresses, keep the previous path and record the failed boundary.

## Compatibility and rollout

Preserve the [persistence contract](../introduce-native-ecs/specs/entity-persistence/spec.md). Legacy names, versions, stable keys and reference resolution survive registration reordering. Never serialize field IDs, column offsets or row numbers. No new persistent multi-field data is needed for this pilot. Reject unsupported persistent declarations before registration until their versioned restore path exists. Rebuild transient lake state through existing registration.

Compare one change at a time. First compare the existing native koi path with grouped koi. Then keep the accepted koi implementation constant while evaluating swans. Use separate world starts for lake A/B comparisons. Never register both sets of koi columns in the same production world or switch a live school using a partial pose snapshot.

Reuse affected movement, control and interaction regressions with the original thresholds. For each affected default, reuse the [2.0 measurement protocol](v2-design.md#每次接入怎样比较) and existing budgets. Do not repeat unrelated 2.0 gates. Signature savings alone establish no speedup. Keep the verified default on insufficient evidence or repeatable regression.
