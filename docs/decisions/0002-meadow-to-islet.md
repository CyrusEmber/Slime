# 0002 — Replace meadow with sandbar islet

> date: 2026-12-09
> status: decided

## Context

Meadow build used a 320×320 smooth heightfield with interpolated normals, continuous 45k-instance sward, full-length terrace wall, and noise-mixed terrain shader. Visual target shifted to a low-tide sandbar diorama.

## Options considered

- **A** — keep meadow geometry, restyle with new materials.
- **B** — rebuild terrain as a faceted 64×64 island with height-band vertex colour, clump-based grass, no wall.

## Decision

B. Smooth heightfield makes faceting impossible. Continuous sward cannot read as clumps. Noise mixing breaks palette discipline. Keep the generator/JSON architecture and screenshot harness; replace everything else.

## Consequences

`terrain_field.gd` 320×320, `terrain_blend.gdshader`, 45k grass instances, terrace wall all removed. `data/scene_gen.json` and legacy meadow test pipeline retained for reference.

## Reopen when

A meadow or forest biome is needed as a second level.
