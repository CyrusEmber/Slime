# 512 m river valley

## Why

The current island has room for a gate, a village and a terrace. Distant places have no shared ground, water, routes or production relationships. A connected playable watershed lets a slime follow a road to a mill or reach it from the river.

## What Changes

- Extend the default plan with a versioned 512 × 512 m domain. Preserve both entries, the old island, the kingdom start, the village and the existing F7 plan format.
- Generate mainland terrain, a tidal river with tributaries and lakes, biome cover, working settlements, a mine, harbour and flooded ruins. Connect them to the gate and one another.
- Extend F7 to inspect and edit the entire domain. Keep local edits independent and preserve the original camera and draft controls.
- Verify physical traversal, deterministic generation, editor round trips, render fidelity and performance.
- Avoid the GPU cost of disabled sun history at the gate and along the shore while preserving directional shadow quality.

## Impact

World planning, island integration, the F7 editor, procedural environment batches, Crest depth and flow inputs, and gameplay fixtures. This playable region does not replace the wider ocean. Full economic simulation and a multi-kingdom campaign are outside this slice.
