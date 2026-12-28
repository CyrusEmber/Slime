## Why
The mainland uses almost the same waterline slope everywhere. Noise in the coastline equation also scales depth, producing steep pockets even at sheltered beaches.

## What Changes
- Use the shared climate heading, exposure and relief to blend rock, sand and estuary profiles in the generated mainland field.
- Carry the same elevation into collision, seabed and terrain shading. Preserve the island, weather, waves and grid settings.

## Impact
- Affected specs include mainland-shore.
- Affected code includes ValleyField, the valley ground shader and generation tests. Invalidate cached relief.
