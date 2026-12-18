# Learn Water by eating chia gel

## Why

The [Water design](../../../docs/design/slime/forms/water.md) gives the player a first experiment in changing their body. A seed holds water after leaving a stream. Eating its gel lets the player feel the effect. Assimilation lets them repeat it with an empty bag. The narrow gap gives them a reason to try.

## What Changes

- Make the existing `gel` pickup edible while retaining its construction, upgrade and substrate uses. Allow one loose chia seed to soak in shallow water before Water is known.
- Show how quickly Primitive loses water on land, how digestion slows the loss and how stable tissue changes control over stored water.
- **BREAKING** Gate the first survival selection of Water on deliberate assimilation at the core. Preserve pre-split access to the ingredients, the fire and a way to retry. Keep the physical courses unchanged.
- Use the existing gap, underwater controls, Water processing, attacks and companion rescue as applications of the learned body.

## Capabilities

### New Capabilities

- `chia-gel` — shallow-water soaking, one dual-purpose pickup, deliberate eating and temporary retention.
- `water-evolution` — the first assimilation, learned form access, water replenishment and traversal.

### Modified Capabilities

None in the archived specs. The active `add-campfire-oil-discovery` proposal owns Primitive birth. Its Water selection requirement applies once the form is available. This change owns the condition for learning Water.

## Impact

Build on the survival catalog, Primitive entry and form selector. Coordinate shared inventory and selector work with `define-survival-data-tables` and `add-campfire-oil-discovery`. Keep real pickup ownership, recipe nutrition, both generated entries and gameplay thresholds. [Technical decisions](design.md) and [verification tasks](tasks.md) cover the integration. Companion specialization, attack costs and a general evolution tree remain open.
