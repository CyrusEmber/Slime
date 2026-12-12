---
owner_files:
  - scripts/render/islet_sunset.gd
  - data/render.json
  - assets/shaders/render/islet_post.gdshader
  - assets/shaders/render/islet_sky.gdshader
  - tools/measure_islet.py
  - tests/test_measure_islet.py
---

# Render rig (lighting, sky, post-process, camera presets)

## 1. One-line role

Controls how the frame looks: sunset key light, sky + clouds, Environment settings, fullscreen grade, and all fixed-camera presets.

## 2. Entry and interface

- The generator selects `data/render.json#weather` and passes the chosen profile to `islet_sunset.gd`. `sunset` is the default. `rainy` inherits the sunset profile and overrides the overcast lighting, fog and rain settings.
- Set `SLIME_WEATHER=rainy` when running a capture to select rain for that run. Each shot records its preset in `shots.json`. Gameplay starts with `data/render.json#weather`. Press T in the island playground to switch presets in place.
- `tools/measure_islet.py --roi SHOT X0 Y0 X1 Y1` adds mean luma for a rectangle with exclusive right and bottom edges. Hold the rectangle and camera fixed across wetness captures.
- The capture tool reads the presets in `data/render.json#camera.shots` through the islet scene. Keep preset transforms fixed between rounds in the same review.

## 3. Invariants

- One directional key light. No second shadow-casting light.
- The sunset rig uses depth fog.
- The sunset grade uses one fullscreen post pass. Apply material-specific effects in their respective shaders.
- Clouds, rain streaks and water phases are frozen during review captures. Rainy views have a prefilled surface-ripple field.

## 4. Tunables (data/render.json)

| Configuration key | Effect |
|---|---|
| `data/render.json#sunset.elevation_deg`, `data/render.json#sunset.azimuth_deg` | Sun orientation in degrees and shadow placement |
| `data/render.json#sunset.key_energy`, `data/render.json#sunset.key_color` | Direct light intensity and tint |
| `data/render.json#sunset.sun_angular_deg`, `data/render.json#sunset.shadow_blur` | Shadow softness |
| `data/render.json#sunset.fill_color`, `data/render.json#sunset.fill_energy`, `data/render.json#sunset.fill_sky_share` | Ambient light and sky contribution in shadow |
| `data/render.json#sunset.white_point`, `data/render.json#sunset.exposure` | Filmic highlight response and exposure |
| `data/render.json#sunset.glow_threshold`, `data/render.json#sunset.glow_intensity` | Glow onset and intensity |
| `data/render.json#sunset.saturation`, `data/render.json#sunset.contrast` | Environment colour adjustment |
| `data/render.json#rainy.rain_intensity`, `data/render.json#rainy.rain_drops_per_second` | Streak and mist strength, and the surface drop rate at full intensity |
| `data/environment.json#water.rain.streak_speed` | Vertical streak animation speed in play |
| `data/render.json#camera.pitch_deg`, `data/render.json#camera.distance_m`, `data/render.json#camera.fov_deg` | Camera pitch, distance and field of view |
| `data/render.json#camera.follow_rate` | Response speed of the playable follow camera |

## 5. How to verify

```
python tools/round.py <label> <baseline> hero beach cloud_bank
```

Compare the measured `shadow_hue_deg`, `luma_p50` and `clip_high` with the [visual targets](../contract.md#metric-targets).
Only a recorded `shadow_sample_count` of zero permits an absent shadow hue.

## 6. Known traps

- When changing sun elevation or the white point, check both terrain highlights and shadow colour in the same capture.
- Individual presets can override pitch and distance. Use the captured `shots.json` to verify the camera that produced a comparison.
