## Why

World queries, combat, NPCs and fixtures repeat numeric collision bits. A mask change can silently change which objects a ray hits.

## What Changes

- Name the six active 3D physics layers in the editor and use shared masks in project code.
- Keep existing bit assignments, serialized inputs, camera filtering and dynamic collision states.
- Document the layer contract and verify it with physics queries.

## Capabilities

### New Capabilities
- `physics-layers` defines the 3D layer and mask contract.

## Impact

Project settings, physics setup, gameplay, AI, camera, test fixtures and diagnostic scripts. Rendering layers remain independent.
