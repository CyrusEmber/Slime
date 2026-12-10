# Proposal

## Why

The water plane is a single-layer alpha surface with a depth-baked palette. It reads at dusk, but it cannot refract what is under it correctly, it has no reflection source of its own, and the slime sinks through it as if it were not there. Adding a second look (overcast, rain) or a second swimmer (driftwood) would multiply the problem, because every effect is currently fused into one shader with `TIME`-driven animation.

The style contract also asks for three depth steps plus a foam line, which the current shader only approximates at one clarity setting.

## What Changes

- Replace `TIME` with an injected `water_phase`, so captures stay deterministic and reflections can be reused.
- Rebuild the water shader around path length `L` through the water column, per-channel Beer absorption, physical Fresnel and three tiers of reflection (planar, screen-space, sky).
- Add the underside of the surface: total internal reflection outside Snell's window, sky inside it.
- Add a full-screen underwater pass, because the follow camera submerges the view and water has no collider.
- Add Gerstner waves shared by GPU and CPU, so buoyancy and the visible surface never disagree.
- Add buoyancy for the slime, computed from the deformed surface rather than a fixed sphere radius.
- Add a ripple height field for entry splashes, driftwood wakes and rain.
- Add a reusable rigid-body water response for driftwood and other supported colliders. Entry orientation controls plunge and ripple footprint. Each floating object can have its own density ratio.
- Move the existing depth palette, foam and caustics onto the new `L`-based terms. The palette values themselves stay.
- **BREAKING**: `data/environment.json` gains a `water` block; the water shader's uniforms are renamed and its render mode changes to `cull_disabled, depth_draw_always`.

## Capabilities

### New Capabilities

- `water-surface`: what the water plane looks like from above — absorption along the view path, refraction, Fresnel, reflection tiers, waves, foam, caustics.
- `water-immersion`: what happens below the surface — underwater view pass, buoyancy applied to a soft body, flotation of a rigid prop.
- `water-ripples`: sub-centimetre surface detail — ripple height field, splash and wake emitters, rain.

### Modified Capabilities

None. `islet-visual` is not yet an adopted spec; its rules appear here as acceptance criteria for `water-surface`.

## Impact

- `data/environment.json`: new `water` block (~40 keys).
- `assets/shaders/environment/islet_water.gdshader`: rewritten; new `water_common.gdshaderinc`.
- `scripts/environment/`: new `water_waves.gd`, `water_reflection.gd`, `underwater_post.gd`, `driftwood.gd`.
- `scripts/slime_controller.gd`: buoyancy forces, per-vertex area and normal caches, mass export.
- `scripts/render/islet_sunset.gd`: weather preset selection alongside `sunset`.
- `assets/shaders/islet_post.gdshader`: rain streaks and mist.
- `data/render.json`: `rainy` block.
- `scripts/environment/islet_graybox.gd`: water build path, ripple viewports, reflection node.
- Tests: `tests/test_water_waves.gd` (new), plus existing movement/bounce suites must stay green.
