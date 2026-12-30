# ECS 4.0 implementation and verification

Use this checklist for all 4.0 work. The 10 [V2](v2-tasks.md) and 13 [V3](v3-tasks.md) IDs retain their original scope alongside five world audit tasks. Accept [stages independently](design.md#stage-boundaries). Link evidence for every checked item. Record parked experiments and their restart conditions under the relevant task. Leave missing production work unchecked. Apply the [measurement gates](design.md#risks-measurement-and-rollback) to each default change.

## 4.0-A · Ownership and baselines

- [x] 1.1 V3-A1 Record revision, flags, seed, workload, writer and verified fallback for each affected module. Replay its current trace before changing it. [First handoff](audit.md#6-handoff-evidence). Repeat on each new route before edits.
- [x] 1.2 W01 Reconcile [production ownership](audit.md#4-completion-checks) for all 56 entries including service and prototype exclusions. Freeze denominators. Record changes, exceptions and links to existing evidence. [Ownership and exclusions](audit.md#5-frozen-ownership-scope).
- [x] 1.3 W02 Exercise teardown, stale bindings, region rebuild, restore and observation on/off. Verify one advance per eligible step, correct invalidation and no diagnostic side effects. [Lifecycle and observation runs](audit.md#6-handoff-evidence).

## 4.0-B · Shared operations on the current store

- [x] 2.1 W03 Move 22 external edits in 11 scripts under the resource owner. Verify zero remaining external writes including aliases. Test ordinary transfers, wetland claims, capacity, drops, crafting, restore and rollback. Extend [camp meals](../../../tests/test_campfire_dinner.gd) for rejection after precheck, re-entry and exactly one effect. [Transfer evidence](audit.md#b--checked-resource-transfers).
- [x] 2.2 W04 Replace all five local food scans in M10/13/18/20/22. Replay sight, ties, retained targets and transformed regions. Extend [lake tests](../../../tests/test_biome_lake.gd) for live removal, movement and replacement between former refreshes. Count searches per school origin and measure full costs at increasing remote density. [Ordered food, callbacks and frames](audit.md#b--ordered-local-food).
- [x] 2.3 V3-D1 After 2.1–2.2 integrate occupancy and shared food transfers. Verify same-step claims and landings, unchanged failure state and action order with existing domain fixtures. [Occupancy and action order](audit.md#b--occupancy-and-action-order).
- [x] 2.4 V3-G1 After 2.3 localize heat within each snapshot and notify growth from committed detachments. Test sparks, washing, partial harvest, thaw, equal-length swaps, hidden deadlines, global quotas and restore. [Heat and crop evidence](audit.md#b--heat-snapshot).

## 4.0-C · Actor scheduling, shared movement and life

Use the active store. Follow the [experiment policy](design.md#optional-experiments) for rejected variants. Run the listed comparisons for changed or reopened paths. Required correctness, integration and missing evidence for proposed defaults remain in scope.

- [x] 3.1 V2-M1g Verify ActorLOD phase and clock delivery through registration, near, idle, real decisions and release. Keep regressing dual clocks off pending a new trigger. [Clock ownership and replay](audit.md#c--actor-phase-and-delivery-clocks).
- [x] 3.2 V2-M1 Complete meadow action integration for 2 and 7 actors. Check crossings, order, interrupts, near/far and idle work, real callbacks and full frames. [Meadow actions and real costs](audit.md#c--meadow-action-integration).
- [x] 3.3 V2-M2b Verify forest and wetland wake behavior. For shared sleep adoption require six seeds in both orders, lifecycle, real callbacks and whole frames. Keep the unproven flag off. [Wake and ordered fallback](audit.md#c--forest-and-wetland-wake).
- [x] 3.4 V2-M2c Isolate swan, turtle and jellyfish sensing from pose validation with koi fixed. Measure registration and runtime separately. Retain wrong-binding rejection. [Independent sensor and view costs](audit.md#c--lake-sensing-and-pose-validation).
- [x] 3.5 V2-M2 Assess forest, wetland and each remaining lake species on its verified route after 3.3–3.4 review. Record removed work, traces and per-family cost. [Per-family costs and retained work](audit.md#c--animal-family-decisions).
- [x] 3.6 V2-M3 Verify companions, residents and guards separately. Retain the four guard P99 observations and GPU caveat. Replay all eight production combinations through order handoff and return. [Roles and complete order cycles](audit.md#c--single-actors-and-production).
- [x] 3.7 V2-M4 Verify six underground enemy types and interrupts, hidden dragon flight and complete crop cycles independently. Check remaining world owners against the audit. [Six enemies in four kinds, flight, crops and world checks](audit.md#c--underground-flight-crops-and-the-world).
- [x] 3.8 V2-G1b.4 Isolate member copies, whole-group sleep, view checks and koi computation. Supply clean paired costs for each proposed switch. Exclude contaminated samples. [Isolated copy, sleep, pose and writer measurements](audit.md#c--four-isolated-costs).
- [x] 3.9 V3-D2 After 2.3 share life and metabolism only at matching cadences. Replay feeding, heat, maturity and hidden time. Retest any later grouped-field substitution under 4.1. [Life schedules, rejected bites and paired costs](audit.md#c--life-and-metabolism).
- [x] 3.10 V3-E1 After 2.3 drive steering and avoidance from current goals and committed neighbors. Check obstacles, support, interruption and final clearance in actor order. Recheck with live drivers and grouped fields under 5.5. [Steering, interrupts and committed landings](audit.md#c--steering-and-action-order).

## 4.0-D · Independent storage and lake pilot

- [x] 4.1 V3-B1 Freeze shared callers and separate membership, fields and layout columns. Extend [native ECS tests](../../../tests/test_native_ecs.gd) beyond field 63 for access denial, relocation, rollback and legacy restore. Rerun affected callers. [Storage boundaries and high-field checks](audit.md#d--component-field-and-column-boundaries).
- [x] 4.2 V3-B2 After 4.1 hold food inputs, sensing and pose paths constant. Group 14 koi values into three components, then share motion with swans. Verify [mixed reads and events](../../../tests/test_biome_lake.gd), storage and complete cost per switch. [D · Shared lake motion](audit.md#d--shared-lake-motion).
- [x] 4.3 Verify [fixed processor fields](specs/component-fields/spec.md#requirement-resolve-fixed-processor-fields-when-compiling-a-query). Cover query reuse, denied fields and relocation in [native ECS](../../../tests/test_native_ecs.gd), [lake fields](../../../tests/test_lake_fields.gd) and [mixed lake](../../../tests/test_biome_lake.gd). Prove zero fixed ECS name lookups after compilation with a focused regression. Run timing with counters off. [D · Fixed processor fields](audit.md#d--fixed-processor-fields).
  - Isolate field resolution on the same build with motion and range routes held constant. Report setup, callback, teardown and storage costs under the [performance rules](../../../docs/performance/optimization.md#性能对照).
  - Before promoting swan motion, separate the writer and range reader on idle, mixed and dense loads. Report paired callback deltas and P50/P95/P99. Keep the existing defaults until the [lake acceptance conditions](audit.md#d--shared-lake-motion) are met.

## 4.0-E · Live control and physics

- [x] 5.1 V3-C1 Freeze the production companion route from 3.6. Connect real AI, driver, camera, HUD and interaction authority. Verify [driver independence](../../../tests/test_slime_drivers.gd), failed takeover, return and save ownership. [E · Live control](audit.md#e--live-control).
- [x] 5.2 V3-E0c Run mixed volumes in one group. Check pair clearance, terrain, measured player radius and preservation of mass, momentum and cargo. [E · Mixed sizes](audit.md#e--mixed-sizes).
- [x] 5.3 V3-E0d Compare batched lightweight ground movement with individual moves on the fixed replay. Check ordered positions and complete cost across size and cell changes. [E · Ordered ground batch](audit.md#e--ordered-ground-batch).
- [x] 5.4 V3-F0e Test bounded exact-contact forecasts with misses, simultaneous arrivals, blocked landings, expiry, saturation and takeover priority. [E · Exact contact](audit.md#e--exact-contact).
- [x] 5.5 V3-F1 After 3.10, 4.1 and 5.1–5.4 integrate mixed bodies and transient fields. Verify live goals, water, size, precision and transitions. Repeat [F0d](v3-tasks.md#L115) for clean tails and run the [production, full and mixed comparisons](design.md#crowd-comparisons) in the generated world. [E · Generated comparison](audit.md#e--generated-comparison).

## 6. Integrated acceptance

- [x] 6.1 V3-H1 Require the evidence from 4.3 for mixed lake acceptance. Demonstrate the mixed lake and real AI plus player crowd harvesting near fire. Check role transfer, save, return, removal and regrowth. Retire superseded writers and scans after parity. Run affected regressions and strict validation. [F · Integrated handoff](audit.md#f--integrated-handoff).
- [x] 6.2 V2-G1b Revisit all six [review findings](lean-review.md) with the repository lean skill. Check duplicate state, cross-language traffic, obsolete entry points and unused abstractions. Track, fix and retest findings, then validate strictly. [F · Integrated handoff](audit.md#f--integrated-handoff).
- [x] 6.3 W05 Verify the [completion checks](audit.md#4-completion-checks). Reconcile all 18 flags, zero external writes, five shared searches and every production owner including newly live modules. Publish before/after data and computation reuse counts, exclusions and residual gaps. Separate batch and view-free coverage. [F · Ownership and reuse](audit.md#f--ownership-and-reuse).
- [ ] 6.4 V2-G2 Run `./verify.ps1` for full Godot and Python coverage. Recheck prior `abbey`, `kingdom_depths` and `settlement_routes` failures without lowering thresholds. Separate existing failures from regressions. Require a clean run and `openspec validate evolve-slime-ecs-v4 --strict`. [F · Full verification](audit.md#f--full-verification).

Keep user acceptance separate from technical checks. Archive only this change after acceptance.
