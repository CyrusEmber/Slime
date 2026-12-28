---
owner_files:
  - scripts/render/islet_sunset.gd
  - scripts/render/game_graphics.gd
  - scripts/render/frame_quality.gd
  - scripts/activity/residency.gd
  - scripts/activity/particles.gd
  - scripts/render/room_openings.gd
  - scripts/render/room_visibility.gd
  - scripts/render/building_hlod.gd
  - scripts/render/crown_impostors.gd
  - scripts/render/grass_indices.gd
  - scripts/render/snow_tracks.gd
  - scripts/render/vram_monitor.gd
  - scripts/render/kingdom_ray_shadows.gd
  - scripts/render/ray_reflections.gd
  - scripts/render/reflection_scene.gd
  - scripts/render/wet_player.gd
  - scripts/render/street_ripples.gd
  - scripts/render/street_probe.gd
  - assets/shaders/render/wet_player_mask.gdshader
  - tools/check_wet_player.gd
  - scripts/render/lamp_visibility.gd
  - assets/shaders/render/kingdom_ray.gdshader
  - tools/check_kingdom_ray.gd
  - tests/test_game_graphics.gd
  - scripts/render/precipitation.gd
  - scripts/render/rain_impacts.gd
  - assets/shaders/environment/water_bead.gdshaderinc
  - assets/shaders/environment/roof_runoff.gdshader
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
  - scripts/debug/weather_panel.gd
  - tests/test_weather_timeline.gd
  - data/environment/render.tres
  - assets/shaders/render/islet_post.gdshader
  - assets/shaders/render/islet_sky.gdshader
  - assets/shaders/render/cloud_field.gdshaderinc
  - assets/shaders/render/cloud_shadow.gdshaderinc
  - tools/check_slime_ssr.gd
  - tools/capture_slime_ssr.gd
  - assets/shaders/slime_screen.gdshaderinc
  - assets/shaders/gel_focus.gdshaderinc
  - tools/measure_islet.py
  - tests/test_measure_islet.py
---

# Render rig (lighting, sky, post-process, camera presets)

## 1. One-line role

Controls how the frame looks: sunset key light, sky + clouds, Environment settings, fullscreen grade, and all fixed-camera presets.

## 2. Entry and interface

The [vegetation fire shader](islet-environment.md#vegetation-contact) samples the wind published by `weather_wind.gd` at each flame. Gusts bend the visible tips. Ignition and spread still require direct contact.

- F5 begins at 18:00 except for the [mainland nest](../design/world/opening.md#大陆生成与验收) at 17:40. At 1× each unpaused simulation second advances one island minute. Fog and Crest follow the same clock.
- F3 → **Time** sets the live minute from 00:00 to 23:59. **Pause / Resume** and 1×, 5×, 15×, 60× or 240× affect only daylight. Scrubbing works while paused. Closing F3 keeps the settings for the run. Weather **Hold** is independent. Replay locks these controls and displays the minute sampled on each recorded step, including jumps and pauses. Stop returns to the live clock. Run `./verify.ps1 weather_timeline island_lighting`.
- Fixed shots default to 18:00. Set `SLIME_DAY_HOUR` in [0, 24) for a fixed fractional hour in `tools/shoot.gd`. See `hour` in weather.json. Weather warmup does not advance this clock.
- The generator selects `data/environment/render.tres#weather` and passes the chosen profile to `islet_sunset.gd`. `sunset` selects clear weather at the current hour. `rainy` overrides the overcast lighting, fog and rain settings.
- F5 starts from `data/environment/render.tres#weather`. Auto chooses from `data/environment/render.tres#weather_routes` on the first simulation step. Each phase blends for `blend` seconds, stays for a random duration in `stay`, then picks a weighted successor from `next`. Optional `air` fields override a matching preset or the clear profile. F3 → **Weather…** shows the sequence seed. Set `island.weather_seed_override` before setup to reproduce the sequence. With no override the schedule draws a fresh seed independently of weather effects and terrain.
- The F3 main **Weather** row shows the phase and shares **Auto**, **Manual** and **Hold** with **Weather…**. Replay locks the row. **Rain / Clear** checks current rainfall before selecting the opposite preset. It takes manual control, as do **Now**, **Blend** and individual atmospheric edits. **Hold** freezes the schedule and weather, leaving gameplay and daylight running. A take includes the pending transition, deadline, random state and mode edits. The PCG entry starts with automatic changes disabled. Fixed captures never consume schedule choices.
- **Record** captures an in-memory weather take with camera poses and FOV, timed edits, starting deposits, impact history, pending thunder and exposure of live receivers. Press **Stop recording** then **Replay** on the same island. The limit is 18,000 physics steps. The weather and camera replay while gameplay, fire and water simulation continue. Stop restores the original camera. Full game pause stops both clocks.
- **Strike** targets the sea plane 85 m ahead of the camera. A bolt, cloud pulse and lighting change share one event. Thunder waits for the distance at the strike divided by 343 m/s. **Reduce flash** scales the light pulse to 16% and preserves the event and sound times. Enable it before replaying a take to cap recorded flashes.
- Set `SLIME_WEATHER` to a key from `data/environment/render.tres#conditions` when running `tools/shoot.gd`. Optional `SLIME_WEATHER_INPUTS` is a JSON object of channel overrides. Include `wetness` or `cover` in [0, 1] to set a starting surface value. `SLIME_WEATHER_SEED` initializes the weather sequence and particle fields before the scene starts. `SLIME_WEATHER_TIME=0` captures onset. An unspecified time samples sunset at zero and other conditions at 4 s. The tool advances once before warmup, writes the start and sample to `weather.json` and retains the preset field in `shots.json`.
- `tools/measure_islet.py --roi SHOT X0 Y0 X1 Y1` adds mean luma for a rectangle with exclusive right and bottom edges. Hold the rectangle and camera fixed across wetness captures.
- The capture tool reads the presets in `data/environment/render.tres#camera.shots` through the islet scene. Keep preset transforms fixed between rounds in the same review.

## 3. Invariants

### Lighting and quality settings

- When the directional key reaches exactly zero energy, it supplies only the sky direction. Lightning and daylight restore scene lighting with the selected shadow settings. The buried vault shelters both opening and follow cameras from the floor to 2.4 m behind the cross drain. Open cuts and houses with windows keep their usual sunlight.
- One shadow-casting directional key. Playable vault lamps and nearby kingdom fixtures share a positional shadow budget per viewport. Off reserves none. Low reserves one indoor light only. Balanced permits two local lights and High four. In a sheltered view, room lamps rank first. Within each tier, prefer lamps reaching the player's current body even with gel reflections disabled. Active lights receive an 18% selection bonus within their tier. Direct illumination stays on, and selected vault lamps keep the 20-layer depth cache mask.
- [Room openings](../../scripts/render/room_openings.gd) use the generated facade cuts, including glazing, party passages and the vault grilles. The current camera may skip an exterior shadow only if no opening can face the view and the lamp cannot reach the room. Missing or overlapping room records leave the ordinary light ranking intact. This does not modify the public camera mask or hide geometry.
- F5 defaults to native 3D resolution, 4× MSAA and Balanced shadows. F3 applies changes immediately and saves them in `user://slime_graphics.cfg`. **3D** scales each axis to 100%, 75%, two thirds (shown as 67%) or 50% of the viewport. The window and HUD keep their resolution. **MSAA** offers Off, 2× and 4×.
- **Grass** defaults to High with 100 blades/m² and moving grass shadows when sun shadows are enabled. Medium uses 75 blades/m². Low averages 25 blades/m² in dense patches with open ground between them. Both use matching root contact maps and no grass casters. Switching retains root positions and weather response.
- **Shadows** controls both the local budget and the sun. Balanced uses two cascades, medium filtering and a 30 m range. Low keeps the first cascade at 8.1 m, uses low filtering and ends at 18 m. High restores the original four cascades, high filtering and 30 m range. Off disables sunlight shadows. F6 and fixed captures retain the original High settings and 4× MSAA.
- [Mainland terrain](../../assets/shaders/environment/valley_ground.gdshader) keeps the shore mirror cut before the shadow branch. Shadow draws write depth without computing ground colour, snow or rain film. Keep displacement and any future coverage tests outside the colour branch. [The cascade probe](../../tools/profile_sun_cascades.gd) compares the same frozen shore views with full surface shading at 3840×2160, 4× MSAA, `--gpu-profile --fixed-fps 60` and `-- --real`.
- F3 defaults to **SSIL**. **+ SDFGI** retains contact lighting and adds two cascades of dynamic indirect lighting with occlusion. The night grade lifts dark silhouettes only while SDFGI is enabled. The option is persisted separately from shadow quality. Static surfaces contribute to the distance field. Moving occluders may leave stale lighting.
- F3's experimental **RT Off / RT 阴影 / RT 反射 / RT 两项** selector uses the original saved setting with bit 0 for shadows and bit 1 for reflections. It defaults to off. Unsupported devices keep the control disabled.

### Reflections and wet surfaces

- The reflection atlas has two slots per 3D world at the existing 256 px face resolution. GelEnvironment and StreetEnvironment can be active together. Recheck capacity when adding a concurrent probe. The engine overlay releases the capture cube and its dependent views during atlas cleanup. Run `tools/check_reflection_atlas.gd` through `tools/capture.py` to check repeated world teardown.
- F3's **胶体反射** defaults to off and keeps the existing `SlimeSSR` preference independently of hardware RT. Primitive and water forms combine the current screen with a local ReflectionProbe. The probe captures opaque scenery on layers 1 and 19 up to 24 m away and applies to the visible player skin on layer 18 only. The skin returns to its original layers on disable. Deformed normals sample the environment every frame. Capture refreshes after 0.36 m of movement, a quarter island hour, a weather change a room crossing, a change of aperture state in the probe's room or one second, with at least 16 rendered updates between requests. Reflections of moving objects can lag.
- F3's `WetSSR` stores 0 for **SSR 关**, 1 for **场景+胶体** (default), 2 for **场景 SSR** and 3 for **场景+胶体+探针**. Active modes enable Forward+ scene-wide SSR with 48 steps and depth tolerance 0.32. Visible opaque scenery can contribute wherever the material is smooth enough. Off-screen or occluded surfaces and transparent objects can be missing.
- After two continuous seconds without the wet pass the rig shrinks its disabled mask viewport to 2×2 and releases the two history textures. Scene SSR and SDFGI have separate two-second timers. Only disabled features release their Forward+ contexts (`rb_ssr` and `rbgi`). This assumes the rig has no VoxelGI sharing `rbgi`. Recheck these context names on engine upgrades. A brief crossing cancels retirement. The mask returns to the scaled viewport size before drawing.
- Active modes use `scripts/render/wet_player.gd` after transparency near wet kingdom paving. The main-view mask draws the generated paving and visible cage skin. The composite checks depth, upward normals, roughness and wetness. It reuses Forward+'s `rb_ssr/ssr` and `mip_level` textures, choosing a sharper mip on smooth paving. Two half-resolution history textures store only scene radiance and paving depth. Reprojection rejects camera cuts, depth mismatches and missing hits. Without the native buffers, the scene enhancement is skipped.
- **场景+胶体+探针** adds a cached, box-projected street probe. Only the generated paving batch receives it on layer 17. It captures opaque scenery on layers 1 and 19. Forward+ uses the probe where native SSR coverage is incomplete. One probe follows the closest lane anchors with a 3 m movement threshold and a 0.75 m margin. Changes in lighting, time or RT lamp mode can request a capture after 30 frames. Camera turns alone reuse it. Dynamic objects may remain stale. It is released when the paving pass stops or the mode changes.
- **场景+胶体** maps the reflected view direction to the visible player's live silhouette and colour. The shader filters coverage and HDR colour together, spreading highlights with distance and stone roughness. The hidden underside is approximated. The reflection stops on dry stone, off screen or in rigid forms. Run `python tools/capture.py --fixed-fps 60 --script res://tools/check_wet_player.gd` on Forward+ to isolate native SSR, paving detail, player colour and contact banding.
- Street water runs independently of SSR in the playable kingdom. The masonry batch carries a paving marker and relative block height in the first two MultiMesh custom channels. Only marked tops receive the film and puddle response. Existing sheltered liquid and snow levels control coverage. Rain rings share the weather splash seeds and clock. The gameplay rig feeds up to three moving or landing contact waves to the batch and lets each decay over 0.82 seconds. This treatment affects shading only.
- The same option controls refracted bubble shading and a daylight focus on nearby sand and town surfaces. The polished finish fades over the face, cargo, frost and contact patches. Registered optical lenses keep their own clear shell. Fire skips the screen reads.
- Run `python tools/capture.py --fixed-fps 60 --quit-after 480 --script res://tools/check_slime_ssr.gd` on a GPU to check off-screen scenery against a sky-only capture as well as the actual player, weather, compression, recovery and form changes.
- In a full-size playable kingdom the Vulkan ray pipeline caches 256×256 first-hit distances per fixed lantern and hearth. The city uses layer 19 for the replacement local-light contribution. Its masonry and timber batches still sample the weather library. Moving joints receive light without entering the static shadow occluder set. Switching back restores the native materials, layers and light masks.
- RT reflections use the main camera's resolved depth and normal/roughness buffers to trace one bounce for glossy surfaces near the knight and upward-facing surfaces around the kingdom. Static architecture, rigid moving town pieces and kiln geometry supply simplified hit colours. The resolve preserves existing lighting on misses. The output excludes a complete material evaluation, deformable meshes and dedicated water reflections. See the [experiment](../../openspec/changes/try-hybrid-reflections/design.md).
- Check the F3 toggle and atlas with `python tools/capture.py --fixed-fps 60 --script res://tools/check_kingdom_ray.gd` on a supported Vulkan device. The tool saves settings to a temporary profile. The ReSTIR motion probe runs independently.

### Ambient occlusion, daylight and sky

- The environment uses 0.32 m SSAO for local contacts and 1.6 m SSIL for nearby reflected colour. Direct light and the material AO channel have zero SSAO influence.
- Daylight spans 04:00–20:00 including twilight. The sun stays below the horizon overnight. At midnight the disc and ring are hidden, direct sunlight and screen-space solar scattering are zero, and diffuse skylight and local lamps remain available. There is no moon.
- Exposure and white point follow the recorded hour. Dawn is cooler than sunset. Noon exposure is 69% of the preset. At clear noon the eclipse scales the noon key by 0.65 and fill by 0.85 after the 1.06 midday multiplier. The sky darkens more overhead than near the horizon. Cloud cover weakens the eclipse dimming, which fades to zero at 06:00 and 18:00.
- A sea-level optical column drives single scattering and the water's diffuse estimate. Mist adds volumetric scattering within 30 m, without temporal reprojection. Clear air retains depth fog.
- Half-resolution sky rays integrate 12 samples through a wind-driven cloud layer starting at 82 m. The sun, ring and corona use three samples of the same bank and edge erosion. Keep wind phase and scale in sync. Disabling shadows clears the projected attenuation on sand, props, grass and Crest. The sky still has clouds.
- The 11.8° disc follows the key light. [The entry](../../scripts/gen/islet.gd) passes the outward cave axis to [`set_ember`](../../scripts/render/islet_sunset.gd) as west, falling back to `Vector3.FORWARD` without a cave. At 18:00 the sun is 21° above that bearing. Plans without churches use the same sky with no roof emitters. The grade uses the projected sun only above the horizon and in front of the camera.
- The clear sky supplies the background, reflections and indirect sky light. Its colour blends into the overcast profile before the lightning pulse. Filmic and Softlight precede the grade. The grade cools shadows at constant luminance and lifts backlit midtones below the interface. The lift fades with the stronger of cloud cover and fog. The low mist fades in over 2.5–10 m independently of depth fog.
- Depth fog provides distance falloff. The low mist follows world wind over banks and water. The airborne pass shares the near waterline test and the mirrored view. A submerged view sees transmitted air only through the surface.
- The sunset grade uses one fullscreen post pass. Apply material-specific effects in their respective shaders.

### Wind and precipitation

- The wind heading points **toward** the destination in world XZ. Zero degrees is +X, 90° is +Z. The controls show km/h. Simulation uses m/s and integrates the drift once per weather step. A passing gust reaches roots at different times. The grass responds faster than the crown. Underwater batches opt out.
- The generated knight drives the existing cloth solver in GPU play. The kiln and campfire tilt the flame meshes and release smoke from the flue or flame. Their heat volumes, spark contacts and collision remain in place. Test both directions with `python tools/capture.py --fixed-fps 60 --script res://tests/test_weather_wind.gd`.
- Review captures freeze weather phases and the impact history. Crest controls water simulation independently. Precipitation is depth-tested in world space and shares the roof map with materials. The grade retains the inspection readings for rain and phase.
- Near rain and eave drips share the Slime and reef bead shading. Rain blends back to streaks from 1.9 to 4.5 m. Eaves retain their existing runoff beyond 5.5 m. Near the ground, one incoming bead targets the next wet-film event (3.4 cells/m, 1.8 cycles/s). Three fragments and the ripple use that same cell, cycle and weather clock at contact. A camera-local 17 × 17 plane cache samples up to 24 new cells per physics tick. It reads generated mainland and island triangles directly and raycasts only within weather cover, bridge spans and stone footprints. Only horizontal motion shifts the cache. Rays sample the topmost surface independently of camera height. At visible edges the particle shader rejects contacts where scene depth falls more than 18 mm below the projected impact plane. Off-screen contacts retain the plane approximation. Ocean rings retain their separate history.

## 4. Tunables (data/environment/render.tres)

| Configuration key | Effect |
|---|---|
| `data/environment/render.tres#sunset.elevation_deg`, `data/environment/render.tres#sunset.azimuth_deg` | Default sun orientation in degrees. Binding the eclipsed sun overrides elevation and a nonzero west axis overrides azimuth. |
| `data/environment/render.tres#sunset.key_energy`, `data/environment/render.tres#sunset.key_color` | Direct light intensity and tint |
| `data/environment/render.tres#sunset.sun_angular_deg`, `data/environment/render.tres#sunset.shadow_blur` | Shadow softness. The visible disc keeps its 11.8° diameter. |
| `data/environment/render.tres#sunset.fill_color`, `data/environment/render.tres#sunset.fill_energy`, `data/environment/render.tres#sunset.fill_sky_share` | Ambient light and sky contribution in shadow |
| `data/environment/render.tres#sunset.white_point`, `data/environment/render.tres#sunset.exposure` | Filmic highlight response and exposure |
| `data/environment/render.tres#sunset.glow_threshold`, `data/environment/render.tres#sunset.glow_intensity` | Glow onset and intensity |
| `data/environment/render.tres#sunset.saturation`, `data/environment/render.tres#sunset.contrast` | Environment colour adjustment |
| `data/environment/render.tres#rainy.rain_intensity` | Rainy preset intensity. Fog and cloud values can be edited separately |
| `data/environment/render.tres#conditions` | Fractions for rain, snow, fog, cloud and gust. Temperature in °C. Mean wind in m/s, shown in km/h. Heading in degrees from +X toward +Z. Lightning in events per minute |
| `data/environment/environment.tres#water.rain.streak_speed` | Vertical rain speed multiplier. Zero stops descent. Wind drift, snow speed and surface impact timing remain independent |
| `data/environment/render.tres#camera.pitch_deg`, `data/environment/render.tres#camera.distance_m`, `data/environment/render.tres#camera.fov_deg` | Camera pitch, distance and field of view |
| `data/environment/render.tres#camera.follow_rate` | Response speed of the playable follow camera |

## 5. How to verify

```
python tools/round.py <label> <baseline> hero beach reef beach_props grass_detail cloud_bank
./verify.ps1 game_graphics water_menu island_lighting weather weather_timeline weather_surfaces weather_wind weather_atmosphere island_playground
python tools/capture.py --fixed-fps 60 --script res://tests/test_island_lighting.gd
python tools/capture.py --fixed-fps 60 --script res://tests/test_weather_atmosphere.gd
```

Compare the measured `shadow_hue_deg`, `luma_p50` and `clip_high` with the [visual targets](../contract.md#metric-targets).
Only a recorded `shadow_sample_count` of zero permits an absent shadow hue.

Headless `island_lighting` checks the disc angle, key direction, noon dimming, clock seeks and moonless night in clear and rainy weather. For the actual cave view, see the [mainland capture modes](../../openspec/changes/add-kingdom-ember-pcg/verification.md#opening-checks) and [Forward+ measurements](../../openspec/changes/add-kingdom-ember-pcg/verification.md#reduced-eclipse-and-atmospheric-light).

On a GPU the lighting test also compares exposed sand with the rock shadow and repeats the shaded patch with shadows off. It checks adjacent-row luminance steps across the inner bank in `beach`, mirror clipping from both sides of the water and the contrast of the right-hand rocks in the rainy `beach_props` view. Check the dark foliage in `grass_detail` and the kiln mouth in play when tuning the grade. The shadow tint blend peaks at 58% and fades out at luminance 0.38.

## 6. Known traps

- When changing sun elevation or the white point, check both terrain highlights and shadow colour in the same capture.
- Individual presets can override pitch and distance. Use the captured `shots.json` to verify the camera that produced a comparison.
- At 1280×720 the scaled reef view (eye X 8.4) takes the median of columns 134–153 between the rocks. Water coverage ends at row 396. Measure rows 24–347 for depth and 372–395 for foam. The original view (eye X 2.6) uses columns 140–188 and rows 24–293 and 318–341. Recalibrate from water coverage if the eye, target, FOV or resolution changes.
