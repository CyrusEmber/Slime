# Slime ECS 3.0 — Shared bodies, multi-field components and world simulation

> Historical 3.0 record. [4.0 design](design.md) and [4.0 tasks](tasks.md) supersede the rollout and version dependencies below. Prior measurements keep their original scope.

## Why

The player's soft body reads global input while companions advance their own positions. We need an AI to drive the same living, deforming body a player can take over and return. Independently, a koi needs 14 values that currently consume 14 of the world's 63 signature bits. Grouping fields lets the lake and Slime pilots share data contracts without duplicating state.

## Core acceptance

1. [Shared Slime body](specs/slime-control/spec.md). A player and real AI move independently. Take over a moving companion and return it on the same cage. Use one [crowd run](v3-design.md#slime-physics-lod) to show lower physics cost with player precision intact and cover [harvest near fire](specs/world-simulation/spec.md).
2. [Shared lake motion](specs/component-fields/spec.md). Preserve all 14 koi values with fewer membership bits and independent field permissions. Koi and swans use the same motion data with their original behavior.

## What Changes

- Separate individual identity, active control source and physical binding. Route player input and companion decisions through the same per-entity motor. Full bodies report solved motion. Lightweight AI use checked movement.
- Allocate full soft bodies per world according to physical interaction needs and measured capacity. Batch ordinary AI motion through ECS. Preserve the player's physics settings and the existing fixed step.
- Integrate [six simulation systems](v3-design.md#world-simulation). Share spatial searches, batch life and metabolism updates, localize heat and fire reactions, centralize item ownership changes, coordinate crowd movement and avoidance, and connect harvests to crop and resource regrowth.
- Separate component membership from typed field storage. Keep packed columns and compile access permissions per field.
- Pilot the change on the existing native koi simulation. Preserve all 14 values, the ordered lake callback and the existing save contract.
- Use swans to test a shared motion component with a second writer on a disjoint set of entities. Keep feeding, flight, combat and species-specific decisions under their existing owners.
- Measure signature use, actual storage cost and gameplay equivalence separately. The [design](v3-design.md) gives the proposed layout and rollback plan.

## Impact

Build on the [ECS 2.0 execution contract](specs/entity-execution/spec.md). Reuse its identity, scheduling, query, native processing and measurement paths. [Parallel work and handoffs](v3-tasks.md#parallel-work-with-20) are scoped to each affected module. Keep 2.0 rollout decisions with their current owners.

Affected areas include the native store, lake processor, world activity, Slime bodies, input adapters, companion behavior, survival resources, heat, crops and their focused tests. Existing single-field callers remain supported. The pilot adds a runtime handoff interface and tests. New player-facing controls, DNA editing, a general ability framework, signature widening and save-format changes stay outside this change.

[Execution plan](v3-tasks.md) · [Control design](v3-design.md#slime-body-and-control) · [Reuse assessment](v3-design.md#reuse-assessment)
