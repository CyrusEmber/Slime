# Port Crest 5.10.0 simulation data to Godot

**Crest 5.10 reference and comparison only.** The [gameplay proposal](../../adapt-crest-for-slime/proposal.md) owns the default island. The reference tracks source fidelity, including unfinished example work. Its task list does not gate gameplay. The separate legacy renderer remains an explicit comparison.

## Why

Waves, foam, buoyancy and rendering all read water data. If we change what a channel means, every system that reads it can produce a different result. The reference captures the Crest simulation pipeline for comparison in Godot.

## What Changes

Use the supplied Unity package `com.waveharmonic.crest` version `5.10.0` as the source of truth. Port the settings, input data, calculations, persistent state and query results together. A texture captured at one instant cannot reproduce a running simulation.

1. Read the original settings and their referenced assets. Preserve defaults, overrides, units and enabled states.
2. Port all eleven simulation layers in Crest's registration order. Preserve how each layer reads earlier results and previous frames.
3. Expose the resulting fields to Godot through the same sampling rules that Crest uses.

Start with the [data map](design.md#source-map). The [tasks](tasks.md) follow the same order.

## Scope

**Reference data.** Port the data needed for waves, interaction, currents, foam, shoreline color, shadows and water queries. Include the source input and sampling code that makes those fields work.

**Feature restoration.** Use the original 5.10.0 algorithms and settings for slime and hull interactions, floating objects, spectrum editing, lake and storm configurations, physically based shading, bioluminescence, planar and internal reflections and underwater rendering. Retain the separate Shallow Water Simulation deferral. Keep the island terrain, body shapes and controls as host inputs. Isolate all earlier water implementations behind comparison mode. A missing port must stay visibly unsupported. Keep source defaults intact in reference captures. Gameplay presets and shallow domains have separate acceptance.

## Impact

Keep the previous renderer available for comparison. Do not use it to fill gaps in Crest data. On Windows, prefer Direct3D 12 for Forward+. Use the imported configuration only in the explicit source preview and its fixtures. Require an explicit comparison launch to run earlier water. The headless test harness keeps its existing fixtures. The [earlier trial](trial.md) is a historical record only.

## Vocabulary

A **field** stores a value at many positions. A **cascade** is one grid in a set of grids that cover different scales. A **slice** stores one grid in a texture array. **History** is data kept from an earlier step. A **query** asks for water data at a location.
