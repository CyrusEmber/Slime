---
owner_files:
  - scripts/render/islet_sunset.gd
  - scripts/render/game_graphics.gd
  - tests/test_game_graphics.gd
  - scripts/render/precipitation.gd
  - scripts/render/weather_atmosphere.gd
  - assets/shaders/environment/weather_mist.gdshader
  - assets/shaders/environment/weather_bolt.gdshader
  - assets/shaders/environment/precipitation.gdshader
  - assets/shaders/environment/weather_shelter.gdshaderinc
  - scripts/environment/weather_state.gd
  - scripts/environment/weather_schedule.gd
  - scripts/environment/weather_wind.gd
  - assets/shaders/environment/weather_wind.gdshaderinc
  - assets/shaders/environment/weather_smoke.gdshader
  - tests/test_weather_wind.gd
  - tests/test_weather_atmosphere.gd
  - tests/test_island_lighting.gd
  - scripts/environment/island_weather.gd
  - scripts/weather_panel.gd
  - tests/test_weather_timeline.gd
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

The [vegetation fire shader](islet-environment.md#vegetation-contact) samples the wind published by `weather_wind.gd` at each flame. Gusts bend the visible tips. Ignition and spread still require direct contact.

- F5 begins at 18:00. At 1× each unpaused simulation second advances one island minute. Daylight spans 04:00–20:00 including twilight. A single rotating key fades out at each handoff. The moon, stars, fog, sky fill and Crest follow the same hour.
- F3 → **Time** sets the live minute from 00:00 to 23:59. **Pause / Resume** and 1×, 5×, 15×, 60× or 240× affect only daylight. Scrubbing works while paused. Closing F3 keeps the settings for the run. Weather **Hold** is independent. Replay locks these controls and displays the minute sampled on each recorded step, including jumps and pauses. Stop returns to the live clock. Run `./verify.ps1 weather_timeline island_lighting`.
- F6 and fixed shots stay at 18:00. Set `SLIME_DAY_HOUR` in [0, 24) for a fixed fractional hour in `tools/shoot.gd`. See `hour` in weather.json. Weather warmup does not advance this clock.
- The generator selects `data/render.json#weather` and passes the chosen profile to `islet_sunset.gd`. `sunset` selects clear weather at the current hour. `rainy` overrides the overcast lighting, fog and rain settings.
- F5 starts from `data/render.json#weather`. Auto chooses from `data/render.json#weather_routes` on the first simulation step. Each phase blends for `blend` seconds, stays for a random duration in `stay`, then picks a weighted successor from `next`. Optional `air` fields override a matching preset or the clear profile. F3 → **Weather…** shows the sequence seed. Set `island.weather_seed_override` before setup to reproduce the sequence. With no override the schedule draws a fresh seed independently of weather effects and terrain.
- The F3 main **Weather** row shows the phase and shares **Auto**, **Manual** and **Hold** with **Weather…**. Replay locks the row. **Rain / Clear** checks current rainfall before selecting the opposite preset. It takes manual control, as do **Now**, **Blend** and individual atmospheric edits. **Hold** freezes the schedule and weather, leaving gameplay and daylight running. A take includes the pending transition, deadline, random state and mode edits. The PCG entry starts with automatic changes disabled. Fixed captures never consume schedule choices.
- **Record** captures an in-memory weather take with camera poses and FOV, timed edits, starting deposits, impact history, pending thunder and exposure of live receivers. Press **Stop recording** then **Replay** on the same island. The limit is 18,000 physics steps. The weather and camera replay while gameplay, fire and water simulation continue. Stop restores the original camera. Full game pause stops both clocks.
- **Strike** targets the sea plane 85 m ahead of the camera. A bolt, cloud pulse and lighting change share one event. Thunder waits for the distance at the strike divided by 343 m/s. **Reduce flash** scales the light pulse to 16% and preserves the event and sound times. Enable it before replaying a take to cap recorded flashes.
- Set `SLIME_WEATHER` to a key from `data/render.json#conditions` when running `tools/shoot.gd`. Optional `SLIME_WEATHER_INPUTS` is a JSON object of channel overrides. Include `wetness` or `cover` in [0, 1] to set a starting surface value. `SLIME_WEATHER_SEED` initializes the weather sequence and particle fields before the scene starts. `SLIME_WEATHER_TIME=0` captures onset. An unspecified time samples sunset at zero and other conditions at 4 s. The tool advances once before warmup, writes the start and sample to `weather.json` and retains the preset field in `shots.json`.
- `tools/measure_islet.py --roi SHOT X0 Y0 X1 Y1` adds mean luma for a rectangle with exclusive right and bottom edges. Hold the rectangle and camera fixed across wetness captures.
- The capture tool reads the presets in `data/render.json#camera.shots` through the islet scene. Keep preset transforms fixed between rounds in the same review.

## 3. Invariants

- One directional key light. No second shadow-casting light.
- F5 defaults to native 3D resolution, 4× MSAA and Balanced shadows. F3 applies changes immediately and saves them in `user://slime_graphics.cfg`. **3D** scales each axis to 100%, 75%, two thirds (shown as 67%) or 50% of the viewport. The window and HUD keep their resolution. **MSAA** offers Off, 2× and 4×.
- **Shadows** applies to the sun. Balanced uses two cascades, medium filtering and a 30 m range. Low keeps the first cascade at 8.1 m, uses low filtering and ends at 18 m. High restores the original four cascades, high filtering and 30 m range. Off disables sunlight shadows. F6 and fixed captures retain the original High settings and 4× MSAA.
- The environment uses 0.32 m SSAO for local contacts. Direct light and the material AO channel have zero SSAO influence.
- The clear sky supplies the background, reflections and indirect sky light. Its colour blends into the overcast profile before the lightning pulse. Filmic and Softlight precede the grade. The grade cools shadows at constant luminance and lifts backlit midtones below the interface. The lift fades with the stronger of cloud cover and fog. The low mist fades in over 2.5–10 m independently of depth fog.
- Depth fog provides distance falloff. The low mist follows world wind over banks and water. The airborne pass shares the near waterline test and the mirrored view. A submerged view sees transmitted air only through the surface.
- The sunset grade uses one fullscreen post pass. Apply material-specific effects in their respective shaders.
- The wind heading points **toward** the destination in world XZ. Zero degrees is +X, 90° is +Z. The controls show km/h. Simulation uses m/s and integrates the drift once per weather step. A passing gust reaches roots at different times. The grass responds faster than the crown. Underwater batches opt out.
- The generated knight drives the existing cloth solver in GPU play. The kiln and campfire tilt the flame meshes and release smoke from the flue or flame. Their heat volumes, spark contacts and collision remain in place. Test both directions with `python tools/capture.py --fixed-fps 60 --script res://tests/test_weather_wind.gd`.
- Review captures freeze weather phases and the impact history. Crest controls water simulation independently. Precipitation is depth-tested in world space and shares the roof map with materials. The grade retains the inspection readings for rain and phase.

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
| `data/render.json#rainy.rain_intensity` | Rainy preset intensity. Fog and cloud values can be edited separately |
| `data/render.json#conditions` | Fractions for rain, snow, fog, cloud and gust. Temperature in °C. Mean wind in m/s, shown in km/h. Heading in degrees from +X toward +Z. Lightning in events per minute |
| `data/environment.json#water.rain.streak_speed` | Vertical rain speed multiplier. Zero stops descent. Wind drift, snow speed and surface impact timing remain independent |
| `data/render.json#camera.pitch_deg`, `data/render.json#camera.distance_m`, `data/render.json#camera.fov_deg` | Camera pitch, distance and field of view |
| `data/render.json#camera.follow_rate` | Response speed of the playable follow camera |

## 5. How to verify

```
python tools/round.py <label> <baseline> hero beach reef beach_props grass_detail cloud_bank
./verify.ps1 game_graphics water_menu island_lighting weather weather_timeline weather_surfaces weather_wind weather_atmosphere island_playground
python tools/capture.py --fixed-fps 60 --script res://tests/test_island_lighting.gd
python tools/capture.py --fixed-fps 60 --script res://tests/test_weather_atmosphere.gd
```

Compare the measured `shadow_hue_deg`, `luma_p50` and `clip_high` with the [visual targets](../contract.md#metric-targets).
Only a recorded `shadow_sample_count` of zero permits an absent shadow hue.

The lighting test compares exposed sand with the rock shadow and repeats the shaded patch with shadows off. It checks adjacent-row luminance steps across the inner bank in `beach`, mirror clipping from both sides of the water and the contrast of the right-hand rocks in the rainy `beach_props` view. Check the dark foliage in `grass_detail` and the kiln mouth in play when tuning the grade. The shadow tint blend peaks at 58% and fades out at luminance 0.38.

## 6. Known traps

- When changing sun elevation or the white point, check both terrain highlights and shadow colour in the same capture.
- Individual presets can override pitch and distance. Use the captured `shots.json` to verify the camera that produced a comparison.
- At 1280×720 the scaled reef view (eye X 8.4) takes the median of columns 134–153 between the rocks. Water coverage ends at row 396. Measure rows 24–347 for depth and 372–395 for foam. The original view (eye X 2.6) uses columns 140–188 and rows 24–293 and 318–341. Recalibrate from water coverage if the eye, target, FOV or resolution changes.
