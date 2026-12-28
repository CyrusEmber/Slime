## Why
The existing spectrum follows weather, but the open ocean currently reaches sheltered mainland shores as if land were transparent.

## What Changes
- Survey open water upwind of each mainland coastal sample and use it to scale incoming wind waves.
- Keep the shallow solver, water level, local wakes, river and lake rules intact.

## Impact
- Affected spec is mainland-shore.
- Affected code includes the Crest GPU field pass, simulation provider and wind regression checks.
