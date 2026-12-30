## Context

This change follows [ECS 4.0](../evolve-slime-ecs-v4/design.md#c-and-gdscript-responsibilities). It supersedes the fused native koi decision entry and dormant sensor and landing trials. Preserve the field permissions, ordered region preflight, fallback and replay obligations. Leave concurrent swan motion experiments isolated.

## Goals / Non-Goals

Routine changes to threat, food, interaction and movement choices should require only scripts or data. Keep entity generation, permissions, indexing, sorting and bulk transport in the engine. No additional tick, scene, event bus or per-candidate callback.

## Decisions

- Read and commit checked school rows in batches. The engine counts both passes. Only the read evaluates the pause filter. The commit rechecks row ownership and types, then the script reuses those rows as poses. Run the existing script actor decision once. Revalidate before writing and never publish a rejected batch. An interrupt checks region authority independently of presentation.
- Resources owns eligibility and transfer. Limit selection to local candidates and retain the original tie order. Keep geometric sampling independent of reservations. Save branch eligibility per logical item, clear temporary claims and reconcile generated nodes on load. Old rows without provenance keep the existing generated supply fallback.
- Prepare privately, commit custody and domain effects, then publish. A request holds its source binding through preparation. Bind delayed actions to the requesting control period. A new player body or control period invalidates old requests.
- Remove six unused motion outputs after checking consumers. The remaining delivery includes center, velocity and facing direction. Attach and detach update the motor lease separately. Preserve the default outing and the optional swan measurement controls. Avoid adding species rules to the store.

## Integration

- Rebuild the editor with `./engine/build.ps1` before running these scripts. `SlimeECS.school_rows` replaces the fused `step_koi` API. `SLIME_ECS_LAKE_SENSOR` has no effect. Scalar fields and grouped fields use the same decisions. The native swan exclusion stays in place for the optional writer and late registration checks.
- `SLIME_NATIVE_ANIMAL_LANDING=1` now compares only clearance math. Prior combined landing results cannot be attributed to this operation. The active field counts are 31 fields with 23 grouped or 34 scalar definitions.
- Deferred pickups use `Resources.pickup_request` at selection. Direct input continues to check current player authority. `Resources.branches` replaces the region's node roster. Both player and companion packing consume branch eligibility.
- The reservation, deposit and pod tests exercise synchronous observers. New checkpoints add an optional boolean `branch` on loose wood. Invalid types and non-wood flags fail validation. No generated scene or gameplay threshold changed.

## Risks / Trade-offs

Script decisions and bulk row transfer may cost more than fused native processing. Compare the whole callback including preparation and presentation when exclusive profiling is available. Existing timings are historical controls only. Reverting the engine interface requires reverting the corresponding scripts and tests together. Older saves cannot recover missing branch provenance exactly.
