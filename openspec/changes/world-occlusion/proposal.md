## Why
Reduce hidden geometry in terrain, settlements and forest without changing the visible world or physics.

## What Changes
Generate conservative terrain and structural occluders for play, partition dense tree batches and measure native culling separately. Evaluate GPU Hi-Z without replacing the renderer.

## Impact
World generation, forest rendering and performance probes. No saved scene, collision or AI policy changes.
