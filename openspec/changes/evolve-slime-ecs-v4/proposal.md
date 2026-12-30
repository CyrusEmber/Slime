# Slime ECS 4.0 — world management and shared simulation

## Why

World modules already share handles, activity and presentation services. A registered animal can still scan the same loose items as four other consumers, maintain its own target data and change ownership outside the item owner. Counting registrations hides that work. The [world audit](audit.md) identifies 56 modules and 38 capabilities. We need to know who advances each state, which work actually disappeared and which decisions must stay local.

## What Changes

- Make this the only active change for the entire 2.0 and 3.0 scope. The [execution plan](tasks.md) carries every outstanding item and the new audit work. No separate release, approval or archive of either predecessor is required.
- Preserve all four unpublished capability deltas, the existing implementation, measurements and deferred experiments. Retain the [2.0](v2-tasks.md) and [3.0](v3-tasks.md) records for provenance. Their 81 checked entries document prior work, with no blanket approval of defaults. Their rollout instructions are superseded by the [4.0 design](design.md).
- Deliver accountable world ownership (A), shared operations (B) and actor integration (C) on the current store. Verify removal of direct writes and scans against the [audit](audit.md#4-completion-checks). Keep species decisions local.
- Replace the koi region's 0.1 s food-position cache with a live local query shared by each school at its existing update. Changes to floating food may affect feeding sooner. Other observation clocks retain their own semantics.
- Verify grouped fields and lake motion (D) and live control and mixed physics (E) separately. Compare mixed physics with both production movement and full XPBD. Keep unsuccessful optional experiments off until there is new evidence to test.

## Capabilities

### New Capabilities

- `world-management` — ownership, coverage, reuse, exceptions and audit evidence.
- `entity-execution` — lifetimes, scheduling, native boundaries, ordered commits and family acceptance.
- `component-fields` — component membership, typed fields, permissions and shared lake motion.
- `slime-control` — independent drivers, takeover and bounded physics levels.
- `world-simulation` — queries, ownership, life, group movement, heat and resource recovery.

### Modified Capabilities

None. All five deltas are pending in this change.

## Impact

The implementation spans the native store and activity processors, world and region owners, AI, lake and other biomes, Slime bodies, survival resources, persistence and their tests. Preserve existing save formats, fixed-step timing, gameplay thresholds, player precision and the two generated entries. No new player commands, general ability framework or blanket native conversion are proposed.

## Core acceptance

Accept each stage against its [own checks](design.md#stage-boundaries). Require verified ownership for all production modules, zero direct loose-list writes outside the resource owner, five migrated searches and a disposition for every flagged relationship. Demonstrate shared lake motion and a real AI plus player crowd harvesting near fire. Keep incomplete migrations visible. A parked optimization earns no adoption credit. Run the full verification suite and obtain user acceptance before archiving.
