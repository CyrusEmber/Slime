# Add island weather and material response

## Why

The island can show rain and put out grass fires while the sand and rocks still use their dry settings. A player looking across the [same stretch of shore](../../../docs/design/world/weather.md) should see where rain reaches, which way the wind is blowing and what remains after a storm.

## What Changes

- Start with F3 controls, transitions and reproducible inspection and play. Keep the quick switches and both generated entries. Allow rain, snow, wind, fog and lightning to vary independently.
- Separate current weather, fixed surface history and each mobile receiver's deposits. Reuse material responses across instances while preserving shelter, the wet shoreline, direct Water contact and fire history.
- Try immediate extinguishing and protection for exposed grass, sedge and palms reached by even a brief shower. Reserve the 0.6 s interval for the full wet appearance. Preserve the 6 s dry interval per plant.
- Match visible precipitation to that exposure. Share wind across foliage, the in-game cape, flames, clouds and falling particles. Drive sea waves, lake reflections and river texture according to the water region.
- Add retained snow, thaw, drifting mist, flashes and delayed thunder. Check mixed weather by replaying the same route.

## Capabilities

### New Capabilities

- [island-weather](specs/island-weather/spec.md) covers conditions, controls, replay, precipitation, wind in play, fog and lightning.
- [weather-materials](specs/weather-materials/spec.md) covers material profiles, exposure, fixed and mobile history, vegetation contact and visible fire cues.

### Modified Capabilities

- [water-surface](specs/water-surface/spec.md) preserves vertical rain in calm air, permits wind-driven streaks and defines the waterline, regional wind response and water-only overrides.
- [water-ripples](specs/water-ripples/spec.md) limits rain impacts to exposed water and distinguishes stopping new impacts from the decay of existing rings.

## Impact

The [technical design](design.md) coordinates the render rig, shared materials, survival foliage, character shaders, Crest, GM tools and captures. The [delivery order](../../../docs/design/roadmap.md#岛屿天气) and [tasks](tasks.md) separate implementation, verification and acceptance. The proposed change to short showers affects plant ignition. Actor damage, oil rescue, abilities, movement and saves keep their existing rules.
