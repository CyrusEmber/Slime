# Adapt Crest to Slime's island water

## Why

A still lake should reveal the first ripple from a slime's skin. The ocean should keep moving after the slime stops. A stream should carry both foam and floating bodies downstream. Today the island draws on Crest sample scenes for defaults, keeps its finest cascade at the world origin and approximates the player with one sphere. These choices couple play to sample content and hide how a soft body moves water.

## What Changes

Keep Crest's wave, sampling and optical algorithms wherever they meet the [Slime water requirements](../../../docs/design/world/water.md). Supply island data, deforming contacts and persistent shore effects through the same water state. Review each capability separately in the order below. One change keeps the shared contracts and final acceptance together.

| Capability | Review question | Depends on |
|---|---|---|
| [1. Runtime and queries](specs/water-runtime/spec.md) | Can the island run on game assets and return a trustworthy sample? | Verified reusable passes |
| [2. Water domains](specs/water-domains/spec.md) | Do a lake, the sea and a stream respect generated terrain and connectivity? | 1 |
| [3. Surface and cascades](specs/water-surface/spec.md) | Do near contacts, distant waves and underwater views agree as the camera moves? | 1, 2 |
| [4. Shallows and wet ground](specs/water-shallows/spec.md) | Can a wave run up and drain without gaining water or forcing twice? | 2, 3 |
| [5. Immersion and soft contact](specs/water-immersion/spec.md) | Can shape alone change displacement and lift? | 1–4 |
| [6. Ripples and spray](specs/water-ripples/spec.md) | Can a player trace a contact through the wake, spray and return? | 3–5 |

## Impact

Three new capabilities cover runtime, domains and shallows. Three deltas extend the adopted [surface](../../specs/water-surface/spec.md), [immersion](../../specs/water-immersion/spec.md) and [ripples](../../specs/water-ripples/spec.md) contracts. The [shared contracts](contracts.md) define units, ownership, coupling and measurement rules. Keep existing thresholds, fixture conditions, resolution and existing entry points. The [design](design.md) identifies decisions that require review before implementation. The [tasks](tasks.md) separate implementation, evidence and player acceptance.

The default island owns game resources and uses adapted Crest kernels. The [5.10 reference](../add-parametric-water/proposal.md) owns the imported eleven-layer pipeline, examples and fidelity checks. Legacy comparison remains separate. Unfinished reference tasks do not block gameplay. Existing accepted behavior remains in force. This proposal and scope adjustment are pending, with no code changes or archived work.
