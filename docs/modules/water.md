---
owner_files:
  - scripts/environment/water_settings.gd
  - scripts/environment/water_waves.gd
  - scripts/environment/water_reflection.gd
  - scripts/environment/driftwood.gd
  - scripts/environment/rigid_water_body.gd
  - assets/shaders/environment/water_clip.gdshaderinc
  - scripts/environment/water_animate.gd
  - scripts/environment/crest_data.gd
  - scripts/environment/crest_simulation.gd
  - scripts/environment/island_shallows.gd
  - scripts/environment/crest_shallow.gd
  - assets/shaders/environment/crest_shallow.glsl
  - assets/shaders/environment/crest_fft.glsl
  - assets/shaders/environment/crest_fields.glsl
  - assets/shaders/environment/crest_publish.glsl
  - scripts/environment/crest_preview.gd
  - scripts/environment/crest_presets.gd
  - scripts/environment/crest_source_inputs.gd
  - scripts/environment/crest_scene_body.gd
  - scripts/environment/crest_scene_events.gd
  - scripts/environment/crest_foam_emitter.gd
  - scripts/environment/crest_water_preset.gd
  - scripts/gen/crest_scene.gd
  - scripts/gen/ocean_regions.gd
  - scripts/gen/river_reach.gd
  - scripts/gen/ocean_regions.gd
  - scripts/gen/river_reach.gd
  - scripts/environment/crest_visibility.gd
  - scripts/environment/crest_host.gd
  - scripts/environment/crest_mesh.gd
  - scripts/environment/crest_contacts.gd
  - scripts/environment/water_comparison.gd
  - scripts/environment/crest_floating.gd
  - scripts/environment/crest_camera.gd
  - scripts/environment/crest_waterline.gd
  - assets/shaders/environment/crest_caustics.gdshaderinc
  - assets/shaders/environment/crest_surface.gdshader
  - assets/shaders/environment/crest_geometry.gdshaderinc
  - assets/shaders/environment/crest_underwater.gdshaderinc
  - assets/shaders/environment/crest_cascade.gdshaderinc
  - assets/shaders/environment/crest_volume.gdshader
  - assets/shaders/environment/crest_visibility.gdshader
  - scripts/environment/sea_fft.gd
  - scripts/environment/sea_profile.gd
  - scripts/environment/sea_query.gd
  - scripts/sea_panel.gd
  - scripts/water_panel_layout.gd
  - scripts/crest_panel.gd
  - assets/shaders/environment/sea_fft.glsl
  - assets/shaders/environment/sea_query.glsl
  - scripts/environment/water_ripples.gd
  - scripts/environment/water_flow.gd
  - assets/shaders/environment/water_flow.glsl
  - scripts/environment/water_rim.gd
  - scripts/environment/water_spray.gd
  - scripts/environment/water_spin.gd
  - scripts/environment/water_crown.gd
  - assets/shaders/environment/splash_sheet.gdshader
  - assets/shaders/environment/splash_drop.gdshader
  - scripts/environment/ripple_wake.gd
  - assets/shaders/environment/ripple_field.gdshader
  - assets/shaders/environment/splash_crest.gdshaderinc
  - assets/shaders/environment/islet_water.gdshader
  - assets/shaders/environment/water_common.gdshaderinc
  - assets/shaders/environment/water_surface_height.gdshaderinc
  - scripts/environment/underwater_post.gd
  - assets/shaders/environment/underwater.gdshader
---

# Water, reflections and ripples

The [island generator](islet-environment.md) binds water to the camera and player.

| Scope | Entry and evidence |
|---|---|
| Playable island | [Crest 5.10 defaults](#dx12-island-preview) and [player interaction](#island-contact-waves). See the [current scope](../../openspec/changes/adapt-crest-for-slime/proposal.md). |
| Package fidelity | [Ocean regions](#ocean-regions) and [data provider](#crest-data-provider). Imported samples are for comparison. |
| Comparison fixtures | Scripted reviews such as `tools/review_crest.gd` accept `--legacy-water` for [sea profiles](#sea-controls), [settings](#water-settings) and [wake behavior](#ripples-and-motion). Headless fixtures use analytic controls by default. F5 and the launcher always use Crest. |

## DX12 island preview

F5 and `./run-slime.ps1` use the island profile and three pattern textures in `data/island_water/`. An unresolved spectrum stops startup. The additional GM districts use the imported package data below. The Godot console identifies the graphics driver and reports `CREST_LIVE` when the arrays are published. See the [implementation record](../../openspec/changes/archive/2026-12-15-add-parametric-water/implementation.md#direct3d-12-preview) for the remaining differences.

Open **Tab → Water** in the GM. Drag the native window by its title bar to any monitor. Overview groups travel, boat control, global water selection and the two shallow foam sliders. Crest edits the active preset. The window stays open during play. Press Esc in the game to release the mouse, then click the game view to resume mouse control. The Island preset adds DepthLod and FlowLod to DynamicWavesLod, AnimatedWavesLod and FoamLod. The isolated quiet test uses depth, dynamic waves and wave composition only.

Run the GPU fixture with `python tools/capture.py --script res://tests/test_crest_data.gd -- --island-only` and the matched play check with `python tools/capture.py --fixed-fps 60 --script res://tools/measure_island_water.gd -- fresh_label`. The latter uses the current desktop size. Use a dedicated query owner for diagnostics. The provider keeps query registrations for ten render frames and up to seven pending results, following Query.cs. It calculates velocity from consecutive displacement results for the same query. The two extra samples estimate the surface normal.

The island uses one ocean and a single camera. The island supplies terrain and collision geometry. Crest Shallow Water 1.4.7 Beach reads the 1024 x 1024 main island bed (128 m at 0.125 m per cell) and incident waves before Dynamic Waves are added. It supplies displacement, flow and foam. Water > Overview > Shore foam in shallow water sets the percentage of Crest > Foam > Shore strength retained across the Beach mask and River margin, including distant cascades. The setting survives travel and preset switches within a session. The default 7.5% of Island strength 2 gives the original Beach strength of 0.15. Set 0% to suppress this source or 100% to keep its full strength. Shallow simulation foam independently scales new solver foam from 0% to 300%. At 100% Beach uses 0.5 and River uses 0.3. Previously emitted foam decays over time. Both sliders survive travel and global preset changes until restart. Breaking waves and local inputs remain additive. A 32 m River reach has its own prescribed inlet and 512 x 512 terrain, collision and solver grid. The bed extends the split-channel test procedurally. No wet-ground history runs. Exercise Beach and River in isolation with `python tools/capture.py --script res://tools/check_shallow_stage.gd`.

### Island underwater rendering

The reference is Crest 5.10 URP with legacy underwater disabled. The camera draws the displaced interior mesh into a signed R32F height map centred on a 1.25 cm grid. The near-plane mask, surface facing and meniscus read that map. The underwater pass runs before transparent water. It uses scene eye depth minus the near distance, viewer optical coefficients and caustics at opaque receivers. The underside integrates fog to the displaced surface without a second caustics pass. The meniscus keeps its own refraction strength. The Crest follow camera and review camera use the 0.30 m near plane from Main and Wakes. The water material controls indirect radiance explicitly below the surface. Its final fog combines island depth fog and water attenuation after lighting, with a per-channel correction for direct specular, emission and diffuse light.

The surface and volume share Crest’s phase, ambient shadow and opacity functions. After the first rendered frame of a lighting profile the camera projects sky radiance onto the constant part of the second-order diffuse spherical harmonics. The extinction distance comes from the active material. Local colour fields still control per-channel attenuation.

In the water window, **Overview → Island · ShadowLod → Apply to ocean** rebuilds the Island GPU buffers while keeping the current tuning. The original Island profile starts with shadows off. The Forward+ receiver captures directional visibility. The simulation samples it at the displaced, jittered position, rejects terrain bleed and blends separate soft and hard histories. Water optics sample shadow at displaced XZ and colour at undisplaced XZ.

**Crest → Camera → Environment** enables depth-dependent lighting. The default is off with weight 1. The mean material absorption drives the sun, ambient energy, sky reflection energy and fog during rendering. The renderer restores them after the frame. Forward+ shares background and reflection energy for sky reflections. Additional lights contribute in the water surface shader. The fullscreen underwater pass has no additional light term, as in Crest URP.

**Cull tiles** defaults to on with a visibility limit of 0.001. At least 5 m below the sampled surface, the renderer drops index ranges whose closest expanded bounds lie beyond the visibility distance. This uses the weakest material absorption channel. Scattering also contributes to the separate out-scattering sphere.

Run `python tools/capture.py --fixed-fps 60 --script res://tools/measure_island_water.gd -- <label> --surface --underwater` to review the crossing, submerged views and return to air. The check requires a sky contribution above the fixed fill, a valid extinction length, signed wave motion, a visible submerged region in the split view, no warm horizon leaks and stronger red attenuation at depth. Append `--lighting` to exercise ShadowLod, environmental light restoration, a 6 m dive, resurfacing and a temporary point light with the additional term disabled and enabled.

### Island contact waves

The active camera supplies the corrected XZ centre and height for simulation, surface and underwater sampling. The mesh combines a central patch and twelve rotated tiles per ring. Each ring doubles in size. The shader snaps the tiles, moves alternate vertices to the coarser grid and blends the displacement at the same time. Foam uses its own 256² slices at 30 Hz. Each slice samples its own snapped grid and can fetch history from the next coarser slice. Prewarming is on. Foam uses fade rate 0.8, strength 1, coverage 0.55, filter 2 and maximum 10.

Players, rigid bodies and the visible surface share the camera cascades. Distant queries can use coarser cells. The camera teleport threshold is 100 m.

The 16 ocean bands feed nine view cascades. Dynamic Waves maintains nine 384² slices and reprojects their history when the view moves or changes scale. At base scale 4 the finest slice spans 16 m at 1/24 m per cell. After the ambient query, contact displacement combines from coarse to fine and is added once before foam, full queries and rendering. Horizontal and Clamp control the lateral displacement. The default spectrum uses 10 km/h wind. Dynamic Waves uses damping 0.05, Courant number 0.7, horizontal displacement 3 and a clamp of 0.3.

The player drives a single SphereWaterInteraction at the body centre with the component defaults (radius 1 m, weight 1). It queries displacement and flow at a diameter of 2 m. Substep travel uses world velocity. Force uses clamped velocity minus sampled current once. Dynamic Waves and Foam handle the contact without a separate crossing impulse, particle system or contact foam source.

The independent FloatingObject query uses the component defaults (AfterAnimatedWaves, width 3 m, bottom offset −1 m). Drag uses the smallest wave velocity by magnitude from three samples plus flow once. The simple model applies cubic lift in metres with strength 10 and a cap of 100. The Godot adapter distributes the resulting translation uniformly over the soft body. It does not simulate rigid orientation torque.

Run `./verify.ps1 crest_data buoyancy slime_cargo`. For island measurements add `--contact-entry --entry-views`, `--wake-views` or `--steering` to separate fixed-rate runs of measure_island_water.gd. Add `-- --packets` to the water surface GPU fixture for component separation. See the [contact measurements and limitations](../../openspec/changes/adapt-crest-for-slime/contact-review.md).

Run `python tools/capture.py --script res://tests/test_water_surface.gd` for simultaneous impacts. Append `--surface` or `--contact-entry` to the matched play command for optics or a six-second drop. The separate `--calm-entry` check still requires a peak of at most 0.1 mm. See the [surface review](../../openspec/changes/adapt-crest-for-slime/surface-review.md).

### Ocean regions

F5 and `./run-slime.ps1` enter the same 2048 m square play area. Travel retains the camera, player state, inventory and current global water preset. **Go** moves the player to Home, Beach, Lake, River, any of the eight sample districts or one of the 22 examples. **Drive boat** takes control of the player boat with W/S for thrust and A/D for steering. **Leave helm** returns control to the slime. Distant actors pause outside the active area. Their nodes stay in the world.

Lake shares the ocean surface and water level. The terrain encloses the basin. Crest excludes incident waves, current and foam inside the lake before adding local wakes. The surface uses bed depth for its green tint. Check the lake bank and still water with `tools/check_ocean_regions.gd`.

**Apply to ocean** selects Island or one of the 30 imported configurations without moving the player. It rebuilds the GPU fields. Depth and Flow remain available for Beach and River. Local sample inputs retain their district coordinates. To see a specific effect such as Waterfall, select the matching destination and water configuration. The original [implementation record](../../openspec/changes/archive/2026-12-15-add-parametric-water/implementation.md#standalone-scenes) lists conversion limits.

Run `python tools/capture.py --fixed-fps 60 --script res://tools/check_ocean_regions.gd` to exercise GM travel, the full preset list, River flow, floating bodies, local effects and return to the main island.

### Editing

Open Tab > Water > Crest. Selecting a spectrum changes the FFT asset and removes any Storm swell. **Storm (FFT + swell)** loads both wave sources and Storm wind controls. It leaves the island camera, terrain, lighting and material in place. **Reset** followed by the renderer name restores the starting wave settings. **Advanced FFT** provides manual and Pierson-Moskowitz power, per-band chop, time and attenuation. Reset FFT reloads the selected asset.

Interactions lists the default sphere and five optional Wakes sphere settings. The selected preset supplies the island player's sphere radius. Hulls use the separate Boats_Probes bow and stern transforms. The remaining pages cover foam, fields, shadows, camera, optics and buoyancy. For hulls, buoyancy model 0 uses probes and model 1 aligns to the filtered normal.

**Areas** adds local inputs to enabled layers. The Wakes profile ignores inputs to disabled layers. Pick a layer and press Add. Set the footprint in metres, yaw in degrees, queue and channel values. Flow uses world X and Z in metres per second. Clip supports a sphere, cube or rectangle. Imported inputs stay read-only.

**Presets** provides five local slots per renderer. Save captures tuning and local areas. Load checks the package hash, renderer and data shape before applying. Restore defaults clears local areas and resets the renderer without deleting slots. Changes stay in memory until explicitly saved.

For native editing, save a slot, create a **CrestWaterPreset** resource in Godot, select its renderer and slot and click **Read local slot**. Edit the generated properties in the Inspector. **Write local slot** replaces that slot. Load it from Water > Crest > Presets to apply. The resource stores the imported snapshot, so keep local resources out of version control.

## Crest data provider

The independent [Crest 5.10 data provider](../../openspec/changes/archive/2026-12-15-add-parametric-water/implementation.md) runs without F5 or the island renderer. Its sample data is local. With PyYAML installed (plus `imageio-ffmpeg` for the two FLAC examples), run the importer from the repository root and supply the original package path.

```powershell
python tools/import_crest_data.py "D:\BaiduNetdiskDownload\Crest Water 5 Oceans Rivers Lakes 5.10.0.unitypackage"
./verify.ps1 crest_data
python tools/capture.py --script res://tests/test_crest_data.gd
python tools/capture.py --script res://tools/check_crest_panel.gd -- --crest-water
```

The importer writes `settings.json`, surface textures, the Albedo logo, Island FBX and example WAV files under `screenshots/islet/crest510/`. Headless checks cover registration, settings and scheduling. Without the package they exercise only scheduling and grid snapping. The graphical data test also runs all nine sample configurations, the Wakes replay and the all-layer fixture when the local data is present.

Create `crest_data.gd` and call `configure` with the imported dictionary and a package-relative path such as `Samples~/Wakes/Prefabs/Wakes_Scene.prefab`. Pass it to `crest_simulation.gd` with `start`. Set the map capacity to the total input pixel count. Inputs are keyed by layer name. A map supplies a world XZ center, width in metres and a square PackedVector4Array in row order. The shadow map stores soft and hard light visibility, distance fade and frustum coverage. Constants provide each map's outside value.

The graphical host accepts up to 64 ordered inputs through `crest_preview.set_inputs(items)`. Each dictionary supplies a layer name, world Transform3D and optional `_Queue`. For a uniform area supply a Vector4 value, weight, feather width and blend using the source property names. ClipLod accepts sphere (0), cube (3) and rectangle (5) in `_Primitive` with optional `_Inverted`. Passing an empty array clears local inputs and retains imported inputs. See the [live test](../../tools/check_crest_panel.gd) for a compact example.

Use `submit` with seconds, center, scale, requests and optional moving spheres. A request stores X, Z, minimum slice and a caller tag. Use `fetch` to read that batch before submitting another. Results include the request, frame and eleven fields. Animated wave Y includes the W level offset. Do not add it twice. Call `close` to release local GPU resources.

## Sea controls

The remaining sections cover the earlier renderer. For F5 see [island controls](#editing).

Open Tab > Water in the comparison build. Lagoon is the default. Choose Lake, Lagoon, Ocean, Storm, River or Bioluminescent Bay. Select a preset for a three-second transition. Reset restores the authored profile. Save writes the selected profile and overrides to `user://sea_profiles.json`. The source presets are in `data/environment.json#water.sea`. A band label is the lower wavelength in metres. Gain changes power in dB, Chop changes horizontal displacement. The shortest two octaves affect shading only. Grey rows are outside the active tile range.

The Godot implementation follows the spectral controls in Crest 5.10.0. Compute passes generate seeded travelling waves, transform rows and columns, then measure slopes and horizontal compression. The three 256² tiles span 64, 8 and 2 metres. Their wavelength ranges meet at 1 m and 0.25 m. Each profile controls ambient energy without a fixed height clamp. The local ripple encoding has a separate range.

For tools using the earlier renderer, `SLIME_SEA_PROFILE=Storm` selects a named profile, `SLIME_BASELINE_FFT=1` selects the baseline FFT and `SLIME_ANALYTIC_WATER=1` selects analytic waves. These settings do not switch the island away from Crest. A missing native profile is an error. Run `tools/review_sea.gd` at fixed 60 fps with a fresh label to capture the panel and viewport timings. The viewport timer excludes work outside that viewport.

The earlier prototype (see the [trial](../../openspec/changes/archive/2026-12-15-add-parametric-water/trial.md)) transforms slopes through the full displacement Jacobian. It filters each tile against the pixel footprint and transfers unresolved slope energy to roughness. At the immersed contour the pressure and tangential shear use relative flow. The transported air concentration determines where films and bubbles appear. The comparison mode retains the older normal filtering, shoulder vortices and wake noise. Both paths share the island geometry, base flow grid and lighting.

The view menu isolates swell, local height, velocity, the equivalent contact ring, net slime force and foam. The contact ring is a proxy. Body forces show the absolute XYZ components divided by body weight. Select Rendered to restore normal shading.

## Interaction and shoreline trials

The native renderer batches up to 32 body requests per frame. Five points around each footprint supply height and slope. The solver also returns local velocity, bed depth and the sampling tick. Responses fade after six physics ticks and expire at eighteen. A large position jump invalidates the sample. The fallback is mean water level with prescribed drift.

The slime displaces water along 16 smoothed sectors of its wet skin. Its resistance uses the incoming stream so that its own wake cannot sustain forward motion. Hull contacts submit an oriented footprint and relative velocity. The rigid body integrates buoyancy over its collider against a locally tilted water plane. This approximates short waves and does not conserve momentum exactly across body and grid.

Run `tools/probe_wake.gd` at fixed 60 fps with a fresh label followed by `hull`, `river` or `shelf`. The first uses an offset centre of mass on a box. The river probe checks dry cells and lateral discharge around the generated headland. For the shelf, set `SLIME_SHORE_TRIAL=1` to enable the experimental wet front. It uses signed depth, hydrostatic reconstruction with a local Lax–Friedrichs flux, offshore FFT forcing and a decaying wetness history on sand. Leave the switch off for normal play until the full two-dimensional flux budget is measured. Run `python tools/review_shelf.py screenshots/islet/<swell_label>/metrics.json` for the separate one-dimensional volume trial.

## Island renderer

The [island material](../../assets/shaders/environment/islet_water.gdshader) handles water color, refraction, absorption and reflections. The shader samples the scene behind the surface and attenuates it by the distance through water. Higher profile clarity reveals more of the bed.

- Water bed: `islet_graybox.gd::_build_water` bakes a 1024×1024 R32F height texture on the main island (512×512 for shore trials) and passes it as `bed_height`. The texture stores the analytic terrain and the top of the projected reef collision proxies. Values below mean water level are negative, so depth is `water_level - sample`, not `-sample`.
- The [migration baseline](../../addons/godot_ocean_waves/README.md) uses 32 m and 8 m displacement layers plus a 1.6 m normal layer. The native renderer and baseline share material bindings and shoreline attenuation.
- Frozen captures start at 1.75 seconds. The sunset, horizon and swell probes allow time for all three cascade updates at each requested phase. Only the offline swell probe reads back FFT displacement to record `model_y_m`.
- Headless and `SLIME_ANALYTIC_WATER=1` runs use the previous analytic waves for checks and comparisons. `WaterSettings` reads `data/environment.json` once. `WaterWaves.spectrum` expands the three `wave_set` entries into twelve seeded components.
- Caustics: The above-water pass reconstructs the refracted receiver's world position from scene depth. Slowly moving pools supply the main light variation. Warped cells add short strands and brighter junctions. The combined light modulates the visible sand, rock and plant colours before absorption and reflection. Bed depth and depth at both screen samples keep the light below the shoreline. The weather preset's `rain_intensity` softens the pools and dims the network on load and when switching weather in the GM panel.
- On the analytic path, twelve Gerstner components displace the mesh and sheet roots. Twelve shorter gravity and capillary waves (1.8–48 cm) affect shading only. Four logarithmic wavenumber bands each sample three headings. A simplified Elfouhaily short-wave spectrum distributes a total slope variance of 0.0017532 at full strength before local gusts.
- In that model, moving gusts vary each train's strength by direction. Patches travelling along the longest short wave's heading modulate all twelve short slopes together, including their contribution to roughness. This variation fades as the pixel footprint grows. Wake gradients and foam remain independent. Slime and rigid-body buoyancy still sample the flat `water.level`.
- Underwater pass: `scripts/gen/islet.gd::_add_underwater` parents one `underwater_post.gd` to the camera. Set `SLIME_NO_UNDERWATER=1` to skip it, which is how the above-water no-op is verified. The native pass samples the displaced camera waterline. Below the surface it integrates the submerged ray segment. The underside uses screen-space reflection outside the transmission window, with a deep-water fallback.
- Underwater probe: `tools/probe_underwater.gd` captures `(4.0, -6.0)` from `y = -0.4` at pitch 0 and 50°, plus `y = 0.5` as the dry control.

- A half-resolution mirror camera renders the sky, palms and exposed shore on layer 2. The main camera keeps the original rock materials. Mirror-only rock instances share those meshes and clip at the waterline. Sand uses the same clip plane. The seabed, grass, water and underwater quad are excluded from the mirror.
- The gate estimates Fresnel at the top of the vertical field of view. With the current 28° field of view and `data/environment.json#water.planar_min_fresnel` set to 0.10, it runs at 35° pitch and sleeps at 50°. Submerging the camera also disables the mirror.
- Above water, the shader averages the two Fresnel polarizations for an air-to-water index ratio of 1 to 1.333. The mirror or screen-space fallback supplies the reflection. Only foam retains the engine's additional sky reflection. The mirror filter widens as the water footprint of a pixel grows and slopes become unresolved.
- In play, `data/environment.json#driftwood_xz` anchors a search for enough water to clear the log. The log uses `rigid_water_body.gd`, which accepts a cylinder, box or sphere collider. It samples submerged volume for lift and uses the projected area for downward entry drag. `data/environment.json#driftwood.relative_density` controls float depth, while `data/environment.json#driftwood.drag` damps motion. Review scenes omit the playable log.
- Water render mode is `blend_mix, cull_disabled, depth_draw_always, fog_disabled`. `depth_draw_always` is required because `cull_disabled` gives the surface a back face.
- Water applies its own distance haze (`horizon_haze`, 14–62 m) because it opts out of scene fog.

## Water settings

| Key | Controls | Metric affected |
|---|---|---|
| `level` | water plane height, 0.0 | `foam_contrast` |
| `clarity_m` | Beer distance at which one channel drops to `e^-2.3`; the only absorption knob | `blue_share`, `sand_share` |
| `absorption_ratio` | per-channel absorption ratio, scaled by `2.3 / clarity_m` | `blue_share` |
| `scatter` | weight of the body colour replacing absorbed light | `saturation_mean` |
| `tint`, `deep_tint` | shallow and deep body colour | `blue_share` |
| `refraction_m` | scale of the refraction offset from the surface tilt and the underwater sightline | `edge_density` |
| `reflection_strength` | weight of the Fresnel reflection mix | `luma_p50` |
| `planar_min_fresnel` | Fresnel at which the planar tier is enabled | `frame_ms` |
| `foam_width_m` | shore lip width; the lip threshold is `foam_width_m * (0.28 + 0.28*noise)` | `foam_contrast` |
| `foam_strength` | foam opacity multiplier | `foam_contrast` |
| `caustic_strength` | light modulation on submerged geometry, with soft fades at the ends of the 0.045–1.2 m receiver depth range | `edge_density` |
| `wave_amp_scale` | global amplitude multiplier on `wave_set` | `water_depth_span` |
| `wave_set` | three entries of `dir_deg`, `len_m`, `amp_m`, `steep` | `water_depth_span` |
| `ripple` | `enabled`, `extent_m`, `resolution`, `speed`, `max_sources`; sub-key `wake`: `interval_s`, `min_speed_mps`, `radius_m`, `amplitude` | — |
| `rain` | `intensity` is the number of drop attempts per second across the field. Zero disables rain. | — |

## Ripples and motion

- `water_ripples.gd` advances once per 1/60 s contact step. A 256×256 SubViewport combines the moving water with crossing, rain and rigid-body waves. The 16 m window snaps to whole cells. The solver shifts its old cells by the same amount so the overlapping water stays fixed relative to the seabed.
- In Forward+, `water_flow.gd` and `water_flow.glsl` evolve surface elevation, horizontal discharge and a breaking-water tracer. The solver reconstructs the free surface with limited MUSCL slopes, uses HLL face fluxes and advances with two-stage Runge–Kutta. The bed limits the active depth up to `speed² / 9.81`. Dry cells exclude flow and a damped border absorbs outgoing waves. The solver carries total discharge in River. Body contacts use motion relative to the prescribed current.
- Drag increases with current speed so the trailing wave travels farther than the breaking foam. The ripple shader amplifies low crests and packs local displacement into ±128 mm. Strong peaks approach the raw solver height. The field sleeps 4.8 s after the last push or return. During its final 1.25 s it damps the stored state so restarting does not restore a faded wave.
- During swimming, the measured waterline drives radial flow and the wake sampler emits shoulder waves. The local current carries rotation, braking and foam.
- The trailing current tracks contact velocity independently of bow pressure. Its response time depends on the contact radius and wave speed. As the slime slows, water carried along the sides overtakes it and converges behind it. Leaving the surface clears the stored motion.
- While the flow is active, the solver also samples 16 points around the contact and returns the mean height and first angular harmonic as one vector. At rest only this 16-byte sample is read back. A damped vertical offset and shear move the floating gel in the water shader. Grounded or detached bodies receive no offset. The solver never moves the collision mesh, camera or buoyancy plane.
- The field stores fine ripples and broad slime crossing displacement in separate channels. Both bend the water normals and refraction per fragment. The playable water mesh samples the broad displacement every 0.20 m and fades it out over shallow ground.
- The fourth channel encodes breaking water. The two currents curling behind the shoulders rotate in opposite directions. Convergence and rotation generate foam. The solver reinforces existing vortices with a bounded correction and carries the foam with the surface current.
- After each Runge–Kutta corrector the solver traces back through the completed current, accounting for any shift of the window. Two 256×256 RGBA16F textures (1 MiB in total) alternate as the source and destination for the damped displacement in metres, signed curl and compression. The shader uses the accumulated displacement for broad foam patches and recent velocity for fresh bubbles.
- In Forward+ the ripple field samples the radius and height of each of up to four attached or draining sheets at 25 angles. The lower edge flares out into a narrow rise on the surface. Support fades as the broad outgoing wave builds.
- The surface evaluates the slopes of all 24 components and fades them toward shore. Waves too short to resolve in a pixel contribute to roughness. The reflected view ray sets the offset into the planar mirror. Filtering at grazing angles softens the distant sky reflections.
- The water shader computes direct sunlight once in `light()`. Both mirror tiers use the same sun. Weather supplies half the key's angular diameter in radians and the existing overcast factor. Unresolved slope variance broadens the highlight and lowers its peak. Resolved waves and wakes orient the glints. Foam masks them and the key's shadow attenuates them.
- Weather also supplies the world-space direction towards the sun. When looking towards a low sun, the water reduces deep-water fill and reflects a warm band around the light. This fades under cloud and at steep viewing angles. The shader estimates local masking from the swell rise 0.20 m along the light ray.
- For the twelve swell components, `wave_shape.w` controls a zero-mean second harmonic shared by water displacement and splash sheet roots. Resolved curvature from the swell and the first short band concentrates finer ripples along ridges. Sharp highlights soften with pixel-scale normal variation and unresolved waves.
- Rigid entry uses the contact footprint to set ripple width, shape and strength. The slime uses twice the base impact strength within the 9 mm source cap. Its larger wake samples also work while wading. Crossings at or below 0.8 m/s stay quiet.
- The water mesh dips on entry and raises a low, widening crest that reaches farther along the horizontal velocity. Its outside face is steeper, and its inner shoulder catches reflected light. Fine ripples bend the reflection and focus the existing caustic highlights where the entry wave tilts the surface. The field marks short foam patches and the surface shader draws their narrow edges at full render resolution.
- The entry crown starts low and spreads outward. As its apron flattens, broad tongue bases taper into outward-leaning tips. Each sector's release time also drives a local notch below the departing beads. On oblique entry the upper sheet leans downstream from its waterline footprint. `splash_sheet.gdshader` reads the same ambient displacement and crossing field as the main surface and moves the skirt with the waterline. The sheet adds depth-checked refraction and scattered highlights along the roll and its waterline.
- Lip beads pool at the rim, then climb crooked necks that thin as they pinch. Chains can carry a second accumulated bead. The released bead keeps its rendered width and sheds a small satellite from each attached bead position. Fine sprays emerge in groups and follow low arcs close to the rim. Released stubs recoil before the crown fades. All droplets share the existing batch.
- `water_spray.gd` reuses the sheet mesh and drop transforms between simulation updates. Any change to spray geometry, including a reset or new emission between steps, must mark it dirty. The visible sheet still receives the current water phase and ripple parameters on every draw.
- After the crown folds down, two short uneven waves carry narrow patches of broken foam and low churn droplets near the body. The return wave and foam fade before the main crest, which continues to travel beyond two body radii.
- Exit briefly lifts the surface, then leaves a shallow ring. Crossings at 1.35 m/s or above raise an airborne sheet. On exit it pulls inward, drains toward the trailing side during sideways jumps and sheds five drops. These effects use the same lower-skin crossing event as entry.
- A partly immersed slime leaves small ripples at low speed and a low pressure ridge at intermediate speed. A developed crest keeps its heading in world space. It detaches as the contact loses support, including on gradual bends. Sustained fast flow can also overturn it as the distance travelled under load accumulates. Each new sheet starts low. Review its forward motion against `ref/directional splash.png`.
- A band of deformed skin points provides the contact centre, radius and speed into the water. A moving contact drives the leading and side currents. The solver reads back 32 small samples of crest height, velocity and breaking strength asynchronously. Turning sharply or losing contact invalidates earlier samples.
- When the centre is submerged, the height of the skin above the mean waterline controls bow lift, spread and spin spray. Full spray returns at 0.8 body radii of exposed height. The underlying current and the speed at which the bow follows the body still use the measured motion.
- A weighted fit of angular velocity on the same band removes translation and vertical bobbing. During fast rotation the bow relies more on the speed of the body centre. Yaw drives a tangential current around the contact. A sustained bend can also trigger side spray when the skin turns slowly.
- `water_spin.gd` models short sheets that sweep around the sides during yaw. When pitch or roll dominates, the descending side throws a wide, low splash first. As more skin passes the waterline the rising side draws up a taller film. Thin patches open, strands retract and released drops inherit the velocity of the falling edge. Each sheet keeps its launch direction in lake coordinates. Spin spray leaves 24 slots in the shared batch of 128 drops for other splashes.
- The solver takes two components of downward rim speed and one of yaw in a single word (three signed 10-bit values in units of 1/128 m/s). On the descending arc the squared downward speed drives outward momentum. Where the body pulls away faster than the wave, the current carries some of the impact forward. The simulated flux raises the crest without adding water.
- `water_rim.gd` connects 97 particles along the leading arc. The sampled flow changes local lift and drift. A quadratic B-spline rounds the visible edge and adds samples around tight bends. The shader uses the local strain to open and highlight the thinnest parts of the film. On release the rim falls under gravity and spreads. The two dominant tips land independently. Spin launches and sheet or droplet landings share a limit of four impulses per tick on the grid. This is a visual coupling and does not push the player.
- Once the bow develops, the two shoulders and two wings feed their own jets. Each one follows a neighbouring peak, sheds fine spray and then pinches off a larger droplet. The end bead and its detached drop share a position and diameter. `splash_drop.gdshader` bends the opaque scene inside a droplet and lets the transparent lake show through its centre.
- A faster swim lifts a wider band on each side of the bow. A hard landing of either tip sends a small fan of spray along its remaining momentum. Bow droplets follow their arcs back to the water and cannot generate more droplets. The 0.55 s cutoff still applies to entry and exit spray.
- `ripple_wake.gd` supplies rigid-body wakes. Without a rendering device the slime uses the sampled wake and push profiles. The steering probe requires actual GPU flow samples.
- Rain uses exponentially distributed arrival intervals. The field ignores drops over land and prioritizes body ripples if it fills. The rainy preset feeds its configured rate into the same field. `data/environment.json#water.rain.intensity` can also request water-only rain and defaults to zero.

Absorption currently resolves to `k = (2.60, 0.86, 0.62)` per metre. That matches the pre-rewrite shader's `absorption = vec3(2.6, 0.85, 0.62)`; keep it while the palette is calibrated against `final_islet`.

The depth-banded body palette (`lagoon`, `channel`, `offshore`) and the haze colour (`horizon_haze`) are shader defaults, not `environment.json` keys. They carry over from the pre-rewrite shader unchanged and are stepped by `h`, the local water depth, not by `L`.

## How to verify

For the active island, start with the [GPU fixture and matched play capture](#dx12-island-preview). Use the [background capture setup](../playbook.md#visual-rounds) on Windows.

The [35° and 50° reef probe](../../tools/probe_planar.gd) needs the earlier renderer’s [WaterReflection](../../scripts/gen/islet.gd). It takes a single label, so appending `--legacy-water` cannot enable it on the default island.

Run `python tools/capture.py --script res://tools/probe_wake.gd -- <fresh_label>` to review 0.6 m/s driftwood, a real slime drop at several splash ages, window recentering, rain on/off and the partly submerged slime viewed from two angles. The probe uses the configured wake settings. The rain view uses 60 drop attempts per second to make the rings easy to inspect.

Run `python tools/capture.py --fixed-fps 60 --script res://tools/probe_wake.gd -- <fresh_label> impact` for matched vertical and oblique 1 m drops. The probe holds the camera and wave phase fixed and captures ten times from 17 ms to 1 s after entry. It records crown reach and height, skirt spread, attached beads and detached small drops within 15 cm of the lip. The profiles cover mesh displacement, fine waves and outer foam-mask coverage before shoreline damping.

For reference comparisons and paired slow replay, use `impact-replay` on both builds and follow [Splash motion](../playbook.md#splash-motion).

On a build with the earlier planar mirror, use `sunset` at 60 Hz for a 25° view from 0.65 m above the water, looking just past the key light. The probe requires the planar mirror, saves a PNG at phase 1.75 and records two seconds of motion every third tick. Compare the same regions away from the direct highlight and check distant reflections in motion.

Use `contact` in place of `impact` to compare a 1 m drop and a jump out of the water at matched lower-skin crossings. The capture records the crown, drops and surface profile through the first 600 ms.

Use `directional` for an oblique drop, a sideways jump from rest in water, and a sustained half-submerged push. The push probe steps the live player wake and samples the body's position and the heights of the bow sheet on both sides.

With the same fixed 60 Hz command, use `steering` for braking, a sharp turn, a gradual bend, a brief countersteer and a reversal. Use `cruise` for two seconds of continuous swimming, `waterline` for a lower view of braking, `horizon` for distant reflections and `swell` for the fixed rock and beach. Use a fresh label for each mode. Compare the same ticks and camera on both builds. The motion probes record every third tick. `birth_tick` identifies a sheet by age. `tip_m` and `old_tip_m` measure the highest simulated rim point above its root before shading, excluding the extra height of the thin jets and attached beads. The pixel coordinates track the forward lip.

In the stop, turn and cruise captures, `trail_offset_m` measures damped displacement at a fixed world position. Individual particles can travel farther. `peak_spin_per_s` records the strongest signed curl in two bands on either side of the path along +X. Use the straight cruise to check that the currents turn in opposite directions. Only the review probe reads this texture back.

Use `release` at 60 Hz to swim with the water form in open water and release `move_right` after tick 62. The form coasts under its usual drag. Use `dense` for a controlled hard stop at 0.90 relative density. Both check for a crest at the stern, lift, rebound and settling. The probe measures `visible_lift_px` from the projected physical silhouette to the rendered upper rim, positive upwards. Lift and rebound must each appear in two consecutive captures.

`gel_mm` and `support_mm` store the X tilt at the sampling radius, centre lift and Z tilt in millimetres. For `release`, `dense`, `cruise` and `stop`, `stern_mm` starts at the rear contact and runs backwards. `flank_fine_mm` and `flank_broad_mm` run along +Z from the track one metre behind the centre. All three profiles use one grid cell per sample.

Use `coast` with the same 60 Hz command for a six-second wide view. Braking starts after tick 30. The probe samples the forward profile out to 6.75 m and counts cells with at least 5 mm of absolute displacement in `area_over_5mm_m2`. Both measurements use the packed surface before shoreline attenuation and exclude the ambient swell. Check for a travelling crest two seconds after braking and a settled field by the last frame.

Use `spin` in place of `impact` at 60 Hz in Forward+ for two seconds each of straight swimming, swimming with yaw, swimming with roll and reversing a spin in place. Both `spin` and `roll` use the open-water track and fail on bed contact. Only the probe applies a controlled torque. Check for extra side spray alongside the bow in both rotating swims and none in the straight control. For the reversal, the probe averages tangential discharge (`swirl_discharge_m2_s`) and damped foam displacement (`swirl_offset_m`) at 32 points around the body, 1.1 contact radii from the centre. The current changes sign before the accumulated offset.

Use `roll` in place of `spin` for forward and backward rolls, a sideways roll while swimming and a reversal in place. Check that the bow survives both strokes, the lower splash spreads first and the raised film breaks up as it falls. The probe averages five radial crest maxima in each of two fixed sectors. `down_crest_mm` and `up_crest_mm` refer to the initial descending and rising sides, so their roles swap on reversal. They measure solver height before packing, shallow-water attenuation and ambient waves. `opening_strands` counts stretched columns above 5 cm before shading.

Run `./verify.ps1 splash ripples water_entry water_waves buoyancy driftwood` for the crest, wave, crossing and density checks. To capture the matched drops over the seabed, run `python tools/capture.py --script res://tests/test_water_entry.gd -- <fresh_label>` with Forward+.

Reef transect readings come from `tools/measure_islet.py`: column band `140:189`, water rows `24:294`, foam rows `318:342`. The foam window was recalibrated in `docs/decisions/0003-reef-foam-transect.md`; reef baselines before that change are not comparable.

## Known traps

- `bed_height` stores negative values below the waterline. Negating the sample before subtracting from `water_level` makes `bed_h` clamp to 0 everywhere, which floods the frame with foam and kills wave damping. It is silent: no shader error, just a white sea.
- Godot 4 rejects `return` inside `fragment()`, and `PROJECTION_MATRIX` / `INV_PROJECTION_MATRIX` are not visible inside a user-defined helper function. Pass them as parameters or inline the reconstruction.
- `Vector3` has no `.xz` swizzle in GDScript; use `Vector2(v.x, v.z)`.
- `glsl` sampling in the vertex stage uses the **pre-displacement** position unless `xz` is refreshed after the offset is applied.
