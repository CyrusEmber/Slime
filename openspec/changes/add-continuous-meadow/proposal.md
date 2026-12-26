## Why

Isolated tufts leave bare gaps around the player. The meadow should read as a continuous living surface with the rounded leaf groups of the current canopy, while keeping the slime and pickups legible.

## What Changes

- Start with low, overlapping three-dimensional leaves on eligible valley grassland. Retain taller seeded accents, flowers, trees, path edges and the existing hue families.
- Follow with distance continuity, coherent weather-driven motion, a local deformation map, belly and gait contacts, weather-dependent recovery and performance tuning.
- Use option B for recovery. Most displaced blades should settle in one to three seconds after release on a dry, calm day.

## Capabilities

### New Capabilities

- `continuous-meadow` covers visual growth, contact response, weather and rendering cost.

## Impact

Valley cover generation, shared foliage shading and GPU batches change first. Later phases integrate the weather publisher, slime body samples and actor gait data. No new scenes, save data, physics bodies or navigation obstacles are needed. The inspection island and its fire contacts retain their own vegetation.
