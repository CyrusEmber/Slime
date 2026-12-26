---
owner_files:
  - scripts/gen/water_load.gd
  - scripts/environment/water_settings.gd
  - scripts/environment/driftwood.gd
  - scripts/environment/rigid_water_body.gd
  - assets/shaders/environment/water_clip.gdshaderinc
  - scripts/environment/crest_data.gd
  - scripts/environment/crest_simulation.gd
  - scripts/environment/island_shallows.gd
  - scripts/environment/crest_shallow.gd
  - assets/shaders/environment/crest_shallow.glsl
  - assets/shaders/environment/crest_shallow_tiles.glsl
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
  - scripts/environment/crest_visibility.gd
  - scripts/environment/water_visibility.gd
  - assets/shaders/environment/swash.gdshaderinc
  - scripts/environment/crest_host.gd
  - tools/measure_island_water.gd
  - scripts/environment/crest_mesh.gd
  - scripts/environment/crest_contacts.gd
  - scripts/environment/crest_floating.gd
  - scripts/environment/crest_camera.gd
  - scripts/environment/optical_layers.gd
  - assets/shaders/environment/optical_layers.gdshaderinc
  - scripts/environment/crest_waterline.gd
  - assets/shaders/environment/crest_caustics.gdshaderinc
  - assets/shaders/environment/crest_surface.gdshader
  - assets/shaders/environment/crest_geometry.gdshaderinc
  - assets/shaders/environment/crest_underwater.gdshaderinc
  - assets/shaders/environment/crest_waterline.gdshaderinc
  - assets/shaders/environment/crest_cascade.gdshaderinc
  - assets/shaders/environment/crest_volume.gdshader
  - assets/shaders/environment/crest_visibility.gdshader
  - scripts/water_panel_layout.gd
  - scripts/crest_panel.gd
  - assets/shaders/environment/water_common.gdshaderinc
---

# Water, reflections and ripples

The Island preset maps the imported default scene layer to the dedicated shore layer (mask 2) for optional planar reflections. On each mirror refresh the camera passes its sampled plane height and the viewer's side to the island's sand, rock, bark and frond materials. Reflections keep geometry on the viewer's side of the plane. The wet-stone and scorch references stay at the configured water level. The main camera excludes mirror-only geometry. Other Crest profiles retain their imported masks. Check the reflection from both sides and the mirror toggle with `python tools/capture.py --fixed-fps 60 --script res://tests/test_island_lighting.gd`.

The valley shares the island mirror plane. Its ground, tree and rock cover, sedges, masonry and timber batches appear in both the normal and shore layers. The last two use dedicated variants of the village finishes. `tests/test_valley_play.gd` checks the actual batches, clipping registration and wet weather parameters on a rendering device.

Island's water panel offers **Planar** 0 (off by default), 1 (imported refresh schedule) and 2 (Eco). At a fixed view Eco reuses the mirrored image and clipping plane for at most one frame. The height tolerance is the smaller of 1 cm and 2% of the eye's distance above or below the water. Moving the camera, changing the field of view or target size, crossing the surface or re-enabling the mirror requests a fresh image at the original resolution. Waves and surface shading continue every frame. Other profiles retain the 0/1 control.

The [island generator](islet-environment.md) binds water to the camera and player.

| Scope | Entry and evidence |
|---|---|
| Playable island | [Crest 5.10 defaults](#dx12-island-preview) and [player interaction](#island-contact-waves). See the [current scope](../../openspec/changes/adapt-crest-for-slime/proposal.md). |
| Package fidelity | [Ocean regions](#ocean-regions) and [data provider](#crest-data-provider). Imported samples are for comparison. |
| Physics fixtures | Headless tests use a flat surface for buoyancy and entry motion. A rendering device is required for the Crest simulation and water queries. |

For island rendering, see [optical ordering](#optical-ordering), [underwater rendering](#island-underwater-rendering) and [contact waves](#island-contact-waves). Compare timings with the [water performance history](../performance/water/README.md).

## Water settings

See [water performance history](../performance/water/README.md) for solver, viewport and GPU stage benchmarks. Keep routine measurements in the ignored runs directory and promote selected reference runs to baselines.

The island uses Crest for both playable and review scenes. The water level and physics fixture settings live in `data/environment.json`. The Island profile and surface textures live in `data/island_water/`. Historical captures remain in `screenshots/islet/`.

Survival registers all sample destinations at entry. A district loads within 144 m of the landing or camera, or on explicit travel, helm or preset selection. The shared simulation reserves map capacity at startup and appends late depth probes on the render thread. Direct fixture loads keep all districts available for tests.

Playable GPU worlds prepare the full bed on a detached terrain copy while the main thread constructs the island. Survival reuses the unmodified RF buffer in `user://world_cache` only when terrain inputs, sampling revision, byte length and checksum match. Crest waits for the texture before reading DepthLod. Reef collision proxies are rasterized on the main thread after that snapshot. See [entry priority and cross-launch cache checks](../design/world/loading.md). Run `./verify.ps1 world_load water_load_job water_entry survival_journal` for scheduling, teardown, buoyancy and slot regressions. To check real GPU entry with disposable slots, run the following from the project root.

```powershell
./tools/with-temp.ps1 {
    param($scratch)
    foreach ($mode in 'cave', 'city', 'shore', 'swim') {
        python -B tools/capture.py --fixed-fps 60 --script res://tools/check_water_load_priority.gd -- $scratch $mode
        if ($LASTEXITCODE) { throw "Entry check failed for $mode" }
    }
}
```

## DX12 island preview

Sessions started with F5 use the island profile and three pattern textures in `data/island_water/`. An unresolved spectrum stops startup. The additional GM districts use the imported package data below. The Godot console identifies the graphics driver and reports `CREST_LIVE` when the arrays are published. See the [implementation record](../../openspec/changes/archive/2026-12-15-add-parametric-water/implementation.md#direct3d-12-preview) for the remaining differences.

Open **F3 → Water** in the GM. Drag the native window by its title bar to any monitor. Overview groups travel, boat control, global water selection and the two shallow foam sliders. Crest edits the active preset. The window stays open during play. Press Esc in the game to release the mouse, then click the game view to resume mouse control. The Island preset adds DepthLod and FlowLod to DynamicWavesLod, AnimatedWavesLod and FoamLod. The isolated quiet test uses depth, dynamic waves and wave composition only.

Run the GPU fixture with `python tools/capture.py --script res://tests/test_crest_data.gd -- --island-only` and the matched play check with `python tools/capture.py --fixed-fps 60 --script res://tools/measure_island_water.gd -- fresh_label`. The latter uses the current desktop size. Use a dedicated query owner for diagnostics. The provider keeps query registrations for ten render frames and up to seven pending results, following Query.cs. It calculates velocity from consecutive displacement results for the same query. The two extra samples estimate the surface normal.

The island uses one ocean and a single camera. The island supplies terrain and collision geometry. Crest Shallow Water 1.4.7 Beach reads the 1024 x 1024 main island bed (128 m at 0.125 m per cell) and incident waves before Dynamic Waves are added. It supplies displacement, flow and foam. Water > Overview > Shore foam in shallow water sets the percentage of Crest > Foam > Shore strength retained across the Beach mask and River margin, including distant cascades. The setting survives travel and preset switches within a session. The default 7.5% of Island strength 2 gives the original Beach strength of 0.15. Set 0% to suppress this source or 100% to keep its full strength. Shallow simulation foam independently scales new solver foam from 0% to 300%. At 100% Beach uses 0.5 and River uses 0.3. Previously emitted foam decays over time. Both sliders survive travel and global preset changes until restart. Breaking waves and local inputs remain additive. A 32 m River reach has its own prescribed inlet and 512 x 512 terrain, collision and solver grid. The bed extends the split-channel test procedurally. Exercise Beach and River in isolation with `python tools/capture.py --script res://tools/check_shallow_stage.gd`.

On the Island beach, Simulation foam scales the curvature and flow contribution from Shallow Water 1.4.7 (`ShallowWaterSimulation.compute` lines 881–1069, ported in `crest_fields.glsl`). The surface uses the Crest 5.10 `Surface/Fragment.hlsl` intersection fade of 0.2 m and volume opacity from extinction and optical path length, including at the shallow simulation boundary.

The solver reads incident elevations from array layer 0. Slime records recent liquid coverage in layer 1 for the sand material. Full wetness fades over four simulated seconds without renewed contact. The trail resets with the beach simulation and does not feed back into water physics or weather.

The sand material uses nine linear taps to reconstruct the dry-to-wet boundary from the original grid. Run `python tools/capture.py --fixed-fps 60 --script res://tools/check_wet_sand.gd` to check curvature, transition width and position across oblique moving boundaries.

### Island presentation cadence

For an elevated dry viewer, the camera periodically samples opaque depth on a 64 × 40 grid before transparency. Two recent observations with no nearby surface allow a slower presentation rate. At 60 fps a distant surface (at least 80 m) publishes at 30 Hz. Only two consecutive hidden observations allow 1 Hz. The first visible observation after occlusion forces a fresh frame. The mesh, sampling origin, scale and LOD blend update together with the textures. Physics follows the current eye. Visibility checks continue every six frames. Material animation continues. Motion, camera changes, approaching water and stale observations return to full rate. These sparse observations can miss small openings, so the renderer continues drawing the surface.

Hulls, boiling and urgent probes keep full submissions active. With no live demand, hidden water can batch up to 1/15 s. Distant water and passive bodies in swash use a 1/30 s deadline. Shallow and river substeps remain on their original clocks between full submissions, using the last incident sample and deferring display work. Set `sea.schedule_water` to false for full rate, or `sea.local_floaters` to false to disable the passive-body approximation alone.

Island driftwood and loose pickups can reuse cached probe heights while far from both the player (24 m) and viewer (32 m when distant or hidden, 80 m otherwise). Each scheduled body uses one GPU position at the collider centre, without normal offsets or hull injection. It applies lift and drag centrally every physics tick and damps residual angular velocity. The preview batches observations at 30 Hz in swash or rapid vertical flow, 5 Hz in deeper water and 0.5 Hz for slow hidden drift. Closing distance, rapid body motion, grounding risk and stale observations restore the detailed probes. A valid centre bridges the wait for their first reply. A sleeping remote body behind occlusion releases its queries until it wakes or returns to view. The local patch can drift from full simulation. See the [paired test](../performance/water/README.md) for measured errors.

In shallow water a sample with exactly zero transport velocity retains its original height or zero face velocity during advection. The height and peak passes use two scalar planes. The velocity pass combines the corrected height with the advected faces and mask. Shoreline expansion then reuses both planes. Beach performs four expansions and River performs eight. The last pass publishes height with the original display channels. The budget buffer records pump, drain, evaporation and clipping only when `solver.track_balance` is enabled before startup, as in `tools/check_shallow_stage.gd`.

### Optical ordering

Register airborne transparent effects with `Optics.register_air(geometry)`.
Layer 20 is reserved for this purpose. When the camera can see the underside,
one full-resolution HDR viewport draws the layer 1 opaque scene for depth.
A pre-transparent compositor clears colour while preserving that depth.
Steam uses the hardware depth test and plume samples stop at the local
opaque surface. Keep water and unrelated transparent overlays off these
capture layers. The camera reuses the viewport across crossings and
releases it when no sources remain.

The main Crest camera gathers visible optical inputs from its own viewport before drawing. Mesh receivers supply lit colour and hardware depth, including deformed gel, eyes, cargo, bubble film and stone. The volume resolves the direct view. Where waves cover it, the surface resolves the camera-side interval, the displaced interface, then the opposite interval. The meniscus draws last. Both paths use `optical_layers.gdshaderinc`. They read the original scene copy and never sample their output.

The shader tests curved fronts and finite heat intervals at each displaced coordinate. Invalid taps fall back locally. Each ray can bend four times across both sides of the interface.
Further lenses retain depth-tested highlights and eyes without another displacement.
Up to 32 visible inputs fit the visited mask. Excess lenses use their ordinary
mesh and excess heat fields are omitted. Mesh receivers use no slots.
The `crest_camera.optics.overflow` diagnostic counts excess inputs and estimates
crowding along projected centre rays. Displacement and partial overlaps can
change the actual count per pixel. Screen-space refraction cannot recover
offscreen scenery.

### Island underwater rendering

For fully submerged perspective views without spatial water fields, the volume pass can skip sky pixels covered by the water surface. The host uses the displaced height margin, eye depth, field coverage and camera far plane to bound the crossing. Distance-culling, near-horizontal rays, opaque receivers and meniscus pixels keep the full path. Run `tools/check_underwater_shafts.gd` with `--coverage` and optionally `--player` for paired GPU samples.

Island uses a specialized surface shader when underwater rendering is enabled and sampled camera depth exceeds 2 m. This matches the existing fully submerged mask. The variant reuses the uniform absorption and scattering coefficients, skips the empty paint and clip lookup and retains optical inputs. Presets with ClipLod, AlbedoLod, AbsorptionLod, ScatteringLod or ShadowLod use the general shader. The camera switches back near the waterline. See the [comparison](../performance/water/README.md) for paired viewport timings.

The reference is Crest 5.10 URP with legacy underwater disabled. The camera draws the displaced interior mesh into a signed R32F height map centred on a 1.25 cm grid. The near-plane mask, surface facing and meniscus read that map. The underwater pass runs before transparent water. It uses scene eye depth minus the near distance, viewer optical coefficients and caustics at opaque receivers. The underside integrates fog to the displaced surface without a second caustics pass. The meniscus keeps its own refraction strength. The Crest follow camera and review camera use the 0.30 m near plane from Main and Wakes. The water material controls indirect radiance explicitly below the surface. Its final fog combines island depth fog and water attenuation after lighting, with a per-channel correction for direct specular, emission and diffuse light.

The surface and volume share Crest’s phase, ambient shadow and opacity functions. The island rig publishes a linear diffuse estimate as `island_diffuse` on its Sky each time daylight or cloud cover changes. Crest uses it immediately, including while scrubbing. External skies use the rendered panorama projection onto the constant part of the second-order diffuse spherical harmonics. The extinction distance comes from the active material. Local colour fields still control per-channel attenuation.

In the water window, **Overview → Island · ShadowLod → Apply to ocean** rebuilds the Island GPU buffers while keeping the current tuning. The original Island profile starts with shadows off. The surface, underwater camera and ShadowLod share the weather key that lights the water layer. Character-only fills are excluded. The Forward+ receiver captures directional visibility. The simulation samples it at the displaced, jittered position, rejects terrain bleed and blends separate soft and hard histories. Water optics sample shadow at displaced XZ and colour at undisplaced XZ.

**Crest → Camera → Environment** enables depth-dependent lighting. The default is off with weight 1. The mean material absorption drives the sun, ambient energy, sky reflection energy and fog during rendering. The renderer restores them after the frame. Forward+ shares background and reflection energy for sky reflections. Additional lights contribute in the water surface shader. The fullscreen underwater pass has no additional light term, as in Crest URP.

**Cull tiles** defaults to on with a visibility limit of 0.001. At least 5 m below the sampled surface, the renderer drops index ranges whose closest expanded bounds lie beyond the visibility distance. This uses the weakest material absorption channel. Scattering also contributes to the separate out-scattering sphere.

The shallow solver classifies each 8 × 8 tile after velocity integration. The 1024² beach builds GPU dispatch lists for physics and display. A quiet 3 × 3 neighbourhood can restore intermediate values directly. With a matching 5 × 5 neighbourhood the interior also skips the intermediate writes. The solver retains a propagation border and reclassifies it every substep. It publishes a newly dry interior once and omits offshore display work where the blurred influence mask and its neighbours are zero. Zero and unit mask values do not need new incident samples after initialization because the pump weight is zero there. The wet history still fades for exposed sand. Level resets initialize the full domain. The river and partial workgroups keep the direct dispatch path.

Run `python tools/capture.py --fixed-fps 60 --script res://tools/measure_island_water.gd -- <label> --surface --underwater` to review the crossing, submerged views and return to air. The check requires a sky contribution above the fixed fill, a valid extinction length, signed wave motion, a visible submerged region in the split view, no warm horizon leaks and stronger red attenuation at depth. Append `--lighting` to exercise ShadowLod, environmental light restoration, a 6 m dive, resurfacing and a temporary point light with the additional term disabled and enabled.

### Island contact waves

The active camera supplies the corrected XZ centre and height for simulation, surface and underwater sampling. The mesh combines a central patch and twelve rotated tiles per ring. Each ring doubles in size. The shader snaps the tiles, moves alternate vertices to the coarser grid and blends the displacement at the same time. Foam uses its own 256² slices at 30 Hz. Each slice samples its own snapped grid and can fetch history from the next coarser slice. Prewarming is on. Foam uses fade rate 0.8, strength 1, coverage 0.55, filter 2 and maximum 10.

Players, rigid bodies and the visible surface share the camera cascades. Distant queries can use coarser cells. The camera teleport threshold is 100 m.

Each of the 16 FFT bands has nonzero modes only between −7 and +7 on each axis. The row transform stores those 15 rows after the full spatial output. The column transform supplies zeros for the omitted rows and writes every output texel. The local spectrum starts at `fft_texels()` of the global spectrum. The Island wake pass alternates two scratch slices, reads only the coarser wake and adds the current wake directly to the incident field. The shore distance pass can reuse that storage.

The 16 ocean bands feed nine view cascades. Dynamic Waves maintains nine 384² slices and reprojects their history when the view moves or changes scale. At base scale 4 the finest slice spans 16 m at 1/24 m per cell. After the ambient query, contact displacement combines from coarse to fine and is added once before foam, full queries and rendering. Horizontal and Clamp control the lateral displacement. The default spectrum uses 10 km/h wind. Dynamic Waves uses damping 0.05, Courant number 0.7, horizontal displacement 3 and a clamp of 0.3.

On Island each 8 × 8 group records whether any stored height or vertical velocity is nonzero. Propagation tests the source footprint after reprojection and advection. Empty footprints skip the wave stencil. New impulses, area inputs and coarser wakes still contribute. The renderer dispatches the original grids and skips work within the shader. Dynamic grids with partial groups and area sources as wide as the outer cascade in both axes use dense evaluation. When that input ends the next step rebuilds activity from the last field. Use `start(data, 1, false, false)` for a dense reference in local GPU tests.

The player drives a single SphereWaterInteraction at the body centre with the component defaults (radius 1 m, weight 1). It queries displacement and flow at a diameter of 2 m. Substep travel uses world velocity. Force uses clamped velocity minus sampled current once. Dynamic Waves and Foam handle the contact without a separate crossing impulse, particle system or contact foam source.

The independent FloatingObject query uses the component defaults (AfterAnimatedWaves, width 3 m, bottom offset −1 m). Drag uses the smallest wave velocity by magnitude from three samples plus flow once. The simple model applies cubic lift in metres with strength 10 and a cap of 100. The Godot adapter distributes the resulting translation uniformly over the soft body. It does not simulate rigid orientation torque.

Run `./verify.ps1 crest_data buoyancy slime_cargo`. For island measurements add `--contact-entry --entry-views`, `--wake-views` or `--steering` to separate fixed-rate runs of measure_island_water.gd. Add `-- --packets` to the water surface GPU fixture for component separation. See the [contact measurements and limitations](../../openspec/changes/adapt-crest-for-slime/contact-review.md).

Run `python tools/capture.py --script res://tests/test_water_surface.gd` for simultaneous impacts. Append `--surface` or `--contact-entry` to the matched play command for optics or a six-second drop. The separate `--calm-entry` check still requires a peak of at most 0.1 mm. See the [surface review](../../openspec/changes/adapt-crest-for-slime/surface-review.md).

### Ocean regions

Weather passes a 48-tick history of liquid rain to the surface shader. Each exposed cell tests its own impact time, so falling drops can stop while older rings decay. Only shading changes. The wake solver and body queries receive no rain impulses. The precipitation draw samples the active displacement cascades and near-plane waterline. Its transmitted-air view is composed once by the water surface.

The riverbank uses the same displacement cascades to mask snow and impacts, including retained snow after precipitation stops. The bank's material history is independent of the shallow-water solver. Mobile weather receivers read the contact or buoyancy observation already collected for that body. They never insert another wave probe.

Island water takes the mean wind from weather. The speed in m/s is multiplied by 3.6 for Crest. Heading runs from +X toward +Z. Each FFT dispatch uses the latest mean, keeping the chosen spectrum and swell. Gusts remain local to airborne effects. Editing speed or heading on **Water → Crest** sets a water-only override. Loading a saved water slot or selecting Storm also overrides the wind. **Use island wind** restores the current mean. A reference sample keeps its authored wind until the player returns to Island.

The lake and river use directional normal detail and small broken highlights after the sea suppression. They vanish at zero speed. Rain rings and contact wakes remain independent. The river's shallow solver supplies its local water depth above the raised bed for wake propagation. Wind adds no current. Run `tests/test_weather_wind.gd` through `tools/capture.py --fixed-fps 60` for the turn, release, central lake and drifting swimmer checks.

F5 starts the game in the 2048 m square play area. Travel retains the camera, player state, inventory and current global water preset. **Go** moves the player to Home, Beach, Lake, River, any of the eight sample districts or one of the 22 examples. **Drive boat** takes control of the player boat with W/S for thrust and A/D for steering. **Leave helm** returns control to the slime. Distant actors pause outside the active area. Their nodes stay in the world.

Lake shares the ocean surface and water level. The terrain encloses the basin. Crest excludes incident waves, current and foam inside the lake before adding local wakes. The surface uses bed depth for its green tint. Check the lake bank and still water with `tools/check_ocean_regions.gd`.

The river valley uses the same sea datum with a separate 833 × 833 bed, current and shelter field sampled at 0.5 m on the mainland. The 128 m island Beach grid keeps its 1024 × 1024 samples. The standalone 32 m River reach keeps its 512 × 512 solver. On valley maps the example districts and River move together by −544 m along Z. Their demonstration geometry stays out of the kingdom view while the shared ocean remains active. F3 travel and boat control reveal the examples. Older island drafts retain their original coordinates.

F7 publishes an immutable copy of the mainland bed when grading changes. The render thread updates just the first optional bed in the existing map buffer. The unchanged island map and other districts keep their offsets. A GPU run of `tests/test_valley_editor.gd` compares the stored bytes with the generated field after removing and restoring the old lock.

**Apply to ocean** selects Island or one of the 30 imported configurations without moving the player. It rebuilds the GPU fields. Depth and Flow remain available for Beach and River. Local sample inputs retain their district coordinates. To see a specific effect such as Waterfall, select the matching destination and water configuration. The original [implementation record](../../openspec/changes/archive/2026-12-15-add-parametric-water/implementation.md#standalone-scenes) lists conversion limits.

Run `python tools/capture.py --fixed-fps 60 --script res://tools/check_ocean_regions.gd` to exercise GM travel, the full preset list, River flow, floating bodies, local effects and return to the main island.

### Editing

On the mainland the camera reuses the 128 m Beach grid at 0.125 m spacing. Its origin snaps to 32 m intervals after 40 m of travel along either axis. Relocation and mainland grading reset the local solve and wet trail. The incident pass samples the triangular mainland bed on the GPU. The shelf accepts swell and releases troughs, with sheltered water attenuated by the existing field. Thin, fast flows add foam and the wet trail darkens sand. Returning to the examples restores the original Beach bed. The independent River grid stays in place.

Open F3 > Water > Crest. Selecting a spectrum changes the FFT asset and removes any Storm swell. **Storm (FFT + swell)** loads both wave sources and Storm wind controls. It leaves the island camera, terrain, lighting and material in place. **Reset** followed by the renderer name restores the starting wave settings. **Advanced FFT** provides manual and Pierson-Moskowitz power, per-band chop, time and attenuation. Reset FFT reloads the selected asset.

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
python tools/capture.py --script res://tools/check_crest_panel.gd
```

The importer writes `settings.json`, surface textures, the Albedo logo, Island FBX and example WAV files under `production/.local/crest510/`. Copy only settings.json, Logomark.png, caustics.png, foam.png and normals.png into `data/crest510/` for the project. Headless checks cover registration, settings and scheduling. Without the package they exercise only scheduling and grid snapping. The graphical data test also runs all nine sample configurations, the Wakes replay and the all-layer fixture when the local data is present.

Create `crest_data.gd` and call `configure` with the imported dictionary and a package-relative path such as `Samples~/Wakes/Prefabs/Wakes_Scene.prefab`. Pass it to `crest_simulation.gd` with `start`. Set the map capacity to the total input pixel count. Inputs are keyed by layer name. A map supplies a world XZ center, width in metres and a square PackedVector4Array in row order. The shadow map stores soft and hard light visibility, distance fade and frustum coverage. Constants provide each map's outside value.

The graphical host accepts up to 64 ordered inputs through `crest_preview.set_inputs(items)`. Each dictionary supplies a layer name, world Transform3D and optional `_Queue`. For a uniform area supply a Vector4 value, weight, feather width and blend using the source property names. ClipLod accepts sphere (0), cube (3) and rectangle (5) in `_Primitive` with optional `_Inverted`. Passing an empty array clears local inputs and retains imported inputs. See the [live test](../../tools/check_crest_panel.gd) for a compact example.

Use `submit` with seconds, center, scale, requests and optional moving spheres. A request stores X, Z, minimum slice and a caller tag. Use `fetch` to read that batch before submitting another. Results include the request, frame and eleven fields. Animated wave Y includes the W level offset. Do not add it twice. Call `close` to release local GPU resources.
