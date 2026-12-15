# Data-driven harvesting, body processing and home life

## Why

A player should be able to swallow berries and a stone, roll down the island slope and see orange pulp settle inside the water body. The same harvest can feed a juvenile or go into storage. A designer should be able to tune the entire trip in data without duplicating a model for every use.

## What Changes

- Collect individual Godot item resources by ID and link them to model, plant, harvest, habitat, recipe and structure tables. Each visible type resolves to one model. Instances and states share it.
- Start with Sunberry as the reference migration. Cover the rest of the [content plan](content.md) using ordinary crops and existing placeholders.
- Support natural grinding, soaking and mixing. Retire the experimental processing key, pressing and flax.
- Connect the gel nest, nutrient pool, storage sac and mycelium bed to existing survival gameplay on the same island.

## Capabilities

### New Capabilities

- `survival-catalog` — typed definitions, model reuse, validation and independent runtime state.
- `survival-harvest` — crop distribution, harvest, competition and renewal.
- `natural-processing` — physical conditions, ingredient ownership and visible transformations.
- `slime-homestead` — four home facilities, storage, cultivation and feeding.

## Impact

Implementation affects survival data, inventory, cargo presentation, the colony and island tests. This change owns the model ID contract and runtime state. [Survival model production](../produce-survival-models/proposal.md) owns concept approval, 3D assets, materials, registration and art acceptance. Gameplay owns temporary primitive bindings for tests and the playable island. Production replacements require art approval. Keep both generated entries, earlier courses and unrelated assets. The decision on a general continuous-material inventory remains open.
