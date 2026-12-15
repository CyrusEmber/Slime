# Survival model production

## Why

The [survival catalog](../define-survival-data-tables/proposal.md) needs stable model references across production stages. The art owner needs to assess silhouettes, materials and reuse in concept sheets before further production. A1–A4 and B1–B5 are already in the Demo and await review.

## What Changes

- Separate visual concept review, 3D production and in-game acceptance from gameplay implementation.
- Present one proposed appearance per visible type on [four review sheets](../../../ref/art-direction/survival-models/README.md). Record the owner's decisions by sheet and subject.
- After explicit approval, produce only the approved designs. Reuse existing geometry, parameters and attachments across states.

## Capabilities

### New Capabilities

- `survival-models` — review, production handoff and acceptance of plant, item, processed material and home models.

## Impact

The current deliverable is a review package in `ref/art-direction/survival-models/`. No game-ready asset or runtime change is included at this stage. This change owns future model sources, material work and model registration. The companion data change owns item identity, gameplay behavior, state and binding validation.
