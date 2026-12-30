# ECS 4.0 design

## Context

The [audit](audit.md) shows a concrete first slice. Five consumers search the same loose-item collection with different selection rules. Eleven scripts outside the resource owner edit that collection. A new spatial index alone would leave its membership stale. Start with the write boundary and ordered read contract, then replace searches and drive deadline notifications from successful changes.

This design and the five capability deltas take precedence over the [execution notes](v2-design.md) and [storage, control and simulation notes](v3-design.md). Use those notes for implementation details and reproducible evidence. The [single backlog](tasks.md) owns status. Transferred IDs identify historical work only.

## Goals and non-goals

Give every audited module an accountable owner, trigger, lifecycle and rollback path. Reuse common data and computations where semantics match. Retain small direct calls, dedicated queues, species logic and authored interactions where appropriate. Native batching and view-free simulation are separate outcomes.

Preserve the generated scenes, save schema, physics precision, simulation frequency and gameplay thresholds. The one intentional timing change is [koi food freshness](#food-observation). Avoid a second universal store, a generic transaction engine, an ability framework and an extra world tick. Keep rates and filters in data and multi-step choices and interrupts in local controllers.

## Coverage and evidence

Freeze the revision, scope and applicable pairs before comparing counts. Use the [completion checks](audit.md#4-completion-checks) for acceptance. Retain the 435 observations as a baseline. Maintain a short record of changes, exceptions and evidence links. Avoid a runtime registry, a mandatory interface or a new report for every possible pair. State numerator, denominator, exclusions and unclassified work. Report an empty denominator as unavailable.

| Measure | Numerator | Denominator |
| --- | --- | --- |
| Management | Production modules with verified owner per state, identity or service lifetime, real trigger, ordering, invalidation, tests and fallback | All in-scope production modules, including dedicated modules and unresolved integrations |
| Data reuse | Applicable pairs reading one authoritative fact with no independently writable mirror | All pairs needing the same shared fact |
| Computation reuse | Applicable pairs using the shared operation with equivalent duplicate work removed | All pairs needing that operation |
| Batch execution and view-free simulation | Separately verified active paths for each property | Paths assessed for that property, with eligibility stated |

Start from M01–M56. Keep the M16 fixture outside production counts until live integration. Track services once at their own level and each real consumer separately. A module passes management only when all its applicable state owners are covered. Classify the fact and operation separately, including unresolved pairs until reviewed. Record a dedicated exception against the specific operation with a reason and revisit trigger. A bear's diet does not exempt its spatial search. A disabled candidate contributes only the measured coverage of the running fallback. A managed service can still have reuse gaps. Preserve the per-module migration gates in [entity execution](specs/entity-execution/spec.md).

## Decisions and interfaces

### Ownership by state

| Editor | Publishes | Consumers and limits |
| --- | --- | --- |
| Runtime and native store | World, slot and generation, binding validity, typed fields, ordered schedule and structural safe points | Domain owners declare access. A view release cannot retire a replacement or a live logical record. |
| Resource owner | Current holder and item key, eligibility, indexed membership, checked transfer result | Consumers request actions in original order and apply local effects once after success. |
| Query providers | Ordered candidates from the existing pickup grid, observer or heat snapshot, scoped to world and sample time | Readers supply bounds and exact predicates. Never feed observation back into activity, lights or claims. |
| Actor and biome owners | Goals, action clocks, interrupts, diet and species events | Shared operations may compute candidates and motion. Local owners decide who acts and when. |
| Control and body owners | Authorized driver and intent, one solved or checked position per actor | Camera and HUD follow control. Inventory and saves follow individual identity. |
| Heat, life, plots and production | Current exposure snapshot, individual state, plot work and orders under their respective writers | Consume committed inputs. Keep separate rates, deadlines, recipes and delivery phases. |
| Presentation and region owners | Current binding, pose, residency, visibility, particles and audio | Consume committed facts. Preserve simulation when a view is hidden or rebuilt. |

Assign one editor per shared interface and file during each integration. Store changes own `slime_ecs.*`, activity bindings and query permissions. Resource changes own `resources.gd` and its index adapter. Actor scheduling owns ActorLOD. Lake integration owns region wiring. Control integration owns live colony routing. Other work can use frozen inputs and separate fixtures. Record the active writer and fallback before touching a shared caller. Serialize benchmarks.

### C++ and GDScript responsibilities

Adding a species or changing its behavior or animation should normally require only scripts, data and assets. For example, a designer should be able to change when a rabbit flees, where it runs and how its ears move without rebuilding the engine.

| Work | Default owner | What to check before moving more work to C++ |
| --- | --- | --- |
| Storage, queries and scheduling | C++ handles ECS storage, shared candidate queries and LOD calculations. Scripts supply gameplay inputs and consume due work. | Reuse the existing operations when their ordering and validity rules match. |
| Decisions and actions | GDScript defines conditions, scores, target choices, interrupts and species actions. | Profile the whole decision first. Moving the selection loop alone still calls back into scripts for each condition and score. |
| Movement | The controller chooses the goal and when to change it. | Batch shared steering, acceleration and movement math when the full update benefits. Preserve the [verified koi path](audit.md#d--koi-fields). |
| Animation | Scripts and assets define clip selection, timing, blends and species poses. | Evaluate shared interpolation and pose submission separately. Include binding checks and scene updates in the cost. |

Keep both [delivery clocks](audit.md#c--actor-phase-and-delivery-clocks) in ActorLOD. Record the decision tick when selection runs and deliver accumulated pose time when the pose is due. Revisit native ownership if a batch can consume the work without per-actor clock transfers or profiling identifies clock delivery as a bottleneck.

Before changing a default, [compare the complete callback](#risks-measurement-and-rollback), including input preparation, script callbacks, result transfer and presentation. Check action order, interrupts, timing and visible poses against the current path. The [swan trial](audit.md#d--fixed-processor-fields) shows why eliminating field lookups alone cannot establish a gain.

### Order and invalidation

Use the current action point of each system. Read the applicable committed state, select candidates, let the existing owner choose, revalidate and commit, then publish effects. A later actor must see a successful earlier transfer or landing in the same step. Reuse a read only while world, generation, source revision, bounds, ordering and sample phase remain valid. A generation change, interrupt or correction invalidates dependent intents. Keep physics steps, game clocks, due queues and presentation cadence distinct.

### Food observation

Use [SpatialIndex](../../../scripts/activity/spatial_index.gd) with the existing local transform. Index membership alone cannot prove that a packed item is loose. Check current eligibility and original loose order through the resource owner without per-candidate array searches. Preserve order across swap removal and re-release. Never invoke the player pickup sampler for AI. Count cells, candidates, membership checks and scan lengths, including [native lookups](../../../engine/modules/slime_jolt/slime_activity_steps.cpp#L282). Vary the remote population at fixed local density.

Share candidate enumeration and matching predicates. The observer owns when to read, which target wins and how long a decision lasts. Preserve the four land observers' cadences, sight rules and interrupt checks. Keep the heat snapshot and next-snapshot ignition rule.

For koi, retire the [region timer and stored point list](../../../scripts/biomes/lake/region.gd#L321) on the new route. Query current committed floating food once per distinct active school origin per update. Use the existing 1.25 m reach and 0.16 m surface checks, original item filters, nearest distance and first equal match. Share the resolved input across that school's fish, including a same-update retry on unchanged inputs. Do not poll per fish, retain positions across updates or wake an inactive region. Preserve individual reactions, member order and feeding latches.

Replay the script and native paths with identical current inputs. Compare old and new routes on stationary food, then move, remove or add food between legacy refreshes. Accept only differences attributable to fresher food and its downstream effects. Include the extra query frequency in callback and whole-frame comparisons. Keep the verified fallback if the new path misses the existing gates.

### Checked transfer and local effects

1. The caller checks local eligibility without mutation. The resource owner checks item identity, world, generation, expected holder, claims including `wetland_carrier`, reach, recipe inputs and capacity. Reserve outputs before consuming inputs.
2. At the original action point revalidate mutable conditions. Commit holder, item membership, query visibility and outputs together. Reject re-entry. A failed check leaves item and business state unchanged.
3. The caller finalizes the prevalidated effect exactly once before observers can interleave. Publish success notifications only after state is consistent. If an effect can still fail, its domain owner must guarantee completion or locally undo the affected change before publication. Restore and rollback emit no gameplay effects.

For [camp meals](../../../scripts/slime_forms/colony.gd#L394), use [can_eat](../../../scripts/slime_forms/oil_reaction.gd#L45) for the check. Start digestion, update leftovers and grow only for the successful consumer. Preserve the original meal turn. No general transaction manager or world flush is needed. Keep crop reconciliation until equal-length swaps and in-place thaw notify the plot. Global quota, save and inventory scans serve separate purposes.

### Stage boundaries

| Stage | Entry and independent acceptance |
| --- | --- |
| A · Ownership | Verify current production ownership, lifecycle and observation. Freeze each affected route before replacing it. |
| B · Shared operations | Use A's resource baseline. Complete checked transfers before depending on membership and crop notifications. Verify the [write and search targets](audit.md#4-completion-checks), heat and growth on the current store. |
| C · Actor integration | Use A's actor baselines and the applicable B contracts. Verify one advance, correct interruptions, life, steering and family costs using current storage. Keep special actions local. |
| D · Grouped fields | Start from a fixed store and lake route. Separate [component, field and column identities](v3-design.md#storage-and-query-boundary). Prove the [14-field layout](v3-design.md#lake-pilot) on koi, then swans. Hold food inputs and sensing constant. Preserve legacy reads, masks and restore. |
| E · Control and physics | Connect [live drivers](v3-design.md#ownership-and-interface) to verified goals and landings. Use D only for grouped transient fields. Verify takeover, return, save and mixed physics independently. |

B and C can ship without D or E. No phase waits for an unrelated experimental switch. When changing storage later, rerun affected consumers and check that the old writable representation is gone. Final integration covers all required stages.

### Optional experiments

Separate the required live behavior from a proposed speedup. Keep unsuccessful dual clocks, extra sensing filters and other regressing or inconclusive candidates off. Record the active path, prior evidence, unresolved work and a concrete restart condition. Reopen only for a changed implementation, a measured bottleneck or a materially changed workload. Reusing the same negative result needs no new benchmark. A parked optimization cannot close a missing integration, waive a safety check or count toward reuse. A changed default always requires fresh evidence.

### Crowd comparisons

Use three routes in the same generated world. A is the current production companion movement, B is full XPBD at a feasible matching population and C is mixed physics. Compare C against A for deployment and C against B for physics savings. Hold seed, population, sizes, goals, supported interactions and duration fixed. Exercise takeover separately where A lacks it. Report larger stress runs separately.

Measure full callbacks, setup, transitions, occupancy maintenance, active cages, physics and frame P95/P99, switching peaks and player precision. Require a repeatable C gain over B and no repeatable regression against A on shared production work within existing budgets. A missing comparison keeps the default unchanged. The [prior isolated fixtures](v3-tasks.md#L115) do not establish production cost.

## Risks, measurement and rollback

A shared helper can conceal scans, a cache can change selection order and a second writer can double-advance a timer. Trace reads, events, random progress and completed work before timing. Exercise stale handles, cross-world requests, same-step conflicts, hidden views, restore and failed preparations. Compare the same build with one changed route. If inseparable, attribute the result to the combined scope only.

Use the [performance comparison guide](../../../docs/performance/optimization.md#性能对照) to choose the workload and resolution. Cover relevant idle, small, normal, dense, interrupted and invalidating cases. When the [4K criteria](../../../docs/performance/optimization.md#4k-对照) apply, use seed 2485 and the original settings for the selected scene.

Apply the [benefit criteria](../../../docs/performance/optimization.md#性能收益) and the [crowd comparison](#crowd-comparisons) for mixed physics. To roll back, stop candidate writes at a safe point, invalidate transient bindings and caches, rebuild from authoritative state and resume once. Recheck the same trace. Leave the affected migration open. Archive only after full verification and explicit user acceptance.
