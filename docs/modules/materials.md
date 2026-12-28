---
owner_files:
  - data/environment/materials.tres
  - tools/bake_lab_stone.gd
  - assets/shaders/environment/ember_lab.gdshader
  - project.godot
  - scripts/materials/material_library.gd
  - scripts/render/lab_stone.gd
  - scripts/materials/wetness_state.gd
  - scripts/environment/weather_surfaces.gd
  - scripts/environment/survival_finish.gd
  - assets/shaders/environment/animal_coat.gdshader
  - scripts/environment/weather_exposure.gd
  - assets/shaders/environment/weather_surface.gdshaderinc
  - assets/shaders/environment/weather_snow.gdshaderinc
  - assets/shaders/environment/weather_solid.gdshader
  - assets/shaders/environment/weather_solid.gdshaderinc
  - assets/shaders/environment/street_water.gdshaderinc
  - assets/shaders/environment/weather_solid_two_sided.gdshader
  - scripts/render/armor_batch.gd
  - assets/shaders/environment/hero1_solid.gdshader
  - assets/shaders/environment/hero1_solid_two_sided.gdshader
  - assets/shaders/environment/weather_river.gdshader
  - assets/shaders/environment/weather_response.gdshaderinc
  - tools/probe_weather_cost.gd
  - tests/test_weather_surfaces.gd
  - assets/shaders/noise_2d.gdshaderinc
  - tests/test_material_wetness.gd
---

# Environment materials

## 1. One-line role

Own scene-local shader material instances and the world wetness read by responsive shaders.

## 2. Entry and interface

- `scripts/materials/material_library.gd` loads `data/environment/materials.tres` and resolves a shared ShaderMaterial by id.
- Play and PCG inspection load the shared sand, stone, bark, frond, sedge, shell and outpost materials. The isolated shore fixture also uses `islet_grass`. The island generator binds the linear relief atlas to `beach_stone` and a repeating grain map to `beach_bark`. The bark shader reads grain strength from vertex alpha. Fronds and sedge share the folded leaf shader with separate wetness settings. The detailed PCG beach supplies the sand shader with a local contact mask and its world bounds. The full-library test validates every entry.
- `scripts/materials/wetness_state.gd` publishes `world_wetness`, declared in `project.godot`. The islet applies its optional setting at scene entry.

## 3. Invariants

- Configured constants refer to declared float uniforms. Each material id resolves to one instance per scene library.
- On a valley map with a rendering device, `add_variant` copies the outpost wood and masonry finishes and their response profiles before weather setup. The two `valley_outpost_*` entries use the shore clipping shader. The island keeps the original shaders. The paired finishes receive the same wetness, snow, tint and joinery settings.
- Shared 2D value noise keeps two hash scales. Island sky and sand use `ISLET_HASH_SCALE`. Alpine sky, beach stone and post-processing use `DETAIL_HASH_SCALE`. Switching scales changes the pattern.
- [Laboratory stone](../../assets/shaders/environment/ember_lab.gdshader) uses a second linear RGBA8 map for the low-frequency wear and decay coefficients, moss and wet gloss. [Rebuild both maps](../../tools/bake_lab_stone.gd) headless, or pass `-- --response-only` to use the current minerals. Evaluate each mip from the corresponding mineral level. Keep fine grit, pores, seep height, stair-relative dampness, relief and the plaster crack live. [Mainland tests](../../tests/test_mainland.gd) check all four coefficients through the 1×1 level.
- Depth-only shadows skip surface shading on foliage, valley cover and `SHORE_STRUCTURE` wood and masonry. Preserve vertex motion, atlas alpha, grazing-angle cutouts, burned edges and shore clipping before skipping any work. Keep future snow displacement or coverage tests on both paths.
- Tree cards use R8 masks copied from every existing alpha mip of the pine, willow and oak atlases. Keep the original sampler, UV mapping, bias and threshold for each species. Willow reads its pigment from the colour atlas. Publish the masks with their source textures when handing worker-built trees to the scene.
- CPU wetness persists across scene rebuilds. A finite input is clamped and counted when out of range. Non-finite input is counted and leaves the value intact.
- An explicit session wetness edit updates the reference and exposed responses together. Rain advances a reference and one sample per fixed material. The shelter map protects covered fragments. The tunnel, porches and transformed kingdom gate contribute their world bounds. Seabed batches are flagged separately from land placements.
- The shelter texture retains the island's 512 × 512 height map. Valley roofs and covered bridges occupy only the 16 m pages they touch. Each page has 256 × 256 samples at 0.0625 m spacing. Rain, snow and CPU exposure queries read the same page index and use the highest overlapping roof.
- The box, driftwood and player carry their own histories. A same-form rebuild keeps the history and replay identity. Respawning or changing form starts a new sample. Hold freezes deposits while the current location still gates impacts. Soft bodies read their own contact lift and floating bodies reuse their buoyancy observations.
- [Survival finishes](../../scripts/environment/survival_finish.gd) mark gameplay nodes before or after weather setup. Use `paint` for tinted solids, `display` for replaceable food meshes, and `mark` for harvest parts, loose item owners and animal poses. Buildable duplicates keep the profile and original tint. Emissive flames and transparent passes keep their own rendering.
- Fixed crops and understory share the frond response and shelter map without allocating per-instance weather slots. Each animal shares one coat material across its articulated meshes. Each visible pickup samples its mesh position, including harvest socket offsets. Mobile receivers reuse the shelter result while the point and exposure map are unchanged. They still check the water level on every live sample. Packing hides the pickup and removes it from weather updates and recordings. Showing it restores the retained deposit and resamples exposure. Its surface override remains under the near glint and water overlay. The coverage section of `weather_surfaces` scans world meshes and MultiMeshes independently of the registration group, checks survival fixtures and exercises every pickup type. The scan runs only in tests.
- [Armor batches](../../scripts/render/armor_batch.gd) group untextured rigid metal surfaces inside one pivot by shader and polish. Packed plates carry linear tint and dry roughness in `CUSTOM0`, metallic in `CUSTOM1.x` and a negative marker in `CUSTOM1.y`. The first material supplies shared weather and reflection uniforms. Meshes with vertex AO, skinning, imported LODs or mixed responses retain their original surfaces. Keep the original buffers when the extra finish attributes would exceed 64 KiB per saved draw.
- The knight samples exposure once. Metal, leather and fabric dry, retain snow and replay separately. Each distinct source material is bound once per wearer. The adapter preserves tint, dry roughness, metallic response and the GLB cull mode. Texture-free armor uses the `HERO1_SOLID` variant of the shared weather shader. Albedo textures, normal maps or painted vertex tint select the general shader. Both paths use the same snow, splash and wet finish response. The visor interior, face, emissive and transparent passes stay separate. Gel, stone plates and fabric use the same response values on their own shaders.
- Hero1 assemblies tagged `asset.extras.hero1_ao` store visibility in vertex alpha. Their polished plates sample a 32×32 per-face grayscale cubemap in world reflection space. Sky energy scales the baked response. Snow, occlusion and the shoulder inlay mask reduce it. After a major change to the terrace or the knight's station, rebuild the local distribution with `python tools/capture.py --disable-vsync --fixed-fps 60 --script res://tools/bake_hero1_reflections.gd -- res://assets/textures/hero1/armor_reflections.res`. Run the command through the project scratch helper with a log under its scratch path.
- In F6 a layout change replaces the shelter map for the shared materials, water, falling drops and snow. Removing the last structure clears the bindings. Rerolling foliage alone reuses the current map. These edits preserve the inspection time and the fixed material samples.
- The material table keeps existing wet endpoints in `uniforms`. Optional `response` fields use declared float uniforms, except for CPU drying. The shader include reads the local sample once and preserves the shoreline floor. Instance slots 11–13 carry submerged status, local history and tint independently of MultiMesh custom data.
- At or below 0 °C, exposed horizontal faces retain snow up to their capacity. Above 0 °C, falling flakes contribute liquid and only snow actually lost produces meltwater. A second liquid value keeps thaw off steep faces. A submerged body sample sheds cover. A gel sample sheds its trace after snowfall. Gel, rock, armour and cloth keep local texture coordinates for moving patches. The face and emissive parts keep their own shading.
- Plant protection uses the last actual liquid contact. Dry grass exposes the green base of the blade, wet grass shows a cool glint, and spent stubble stays dark through snow and thaw. A wetness inspection does not change the six-second deadline. See [vegetation contacts](islet-environment.md#vegetation-contact).
- Fixed fronds, sedges and meadow blades use `DRY_VEGETATION` only when their own liquid, retained snow, liquid without thaw and absorbed moisture have all reached zero. Fronds and sedges also wait for the rain sheen to fade. The full shader handles lingering moisture and thaw even after precipitation stops. The library caches dry variants by source shader so switching meadow quality preserves the correct contact period. Materials and their wind, contact, fire, clipping and texture bindings stay in place. Mobile receivers keep their independent surface history.

## 4. Tunables

| Key | Units | Affected output |
|---|---|---|
| Optional `weather.wetness` in `data/environment/environment.tres` | 0–1 | Scene-start surface wetness |
| `roughness_dry`, `roughness_wet` | 0–1 | Prop roughness |
| `albedo_scale_dry`, `albedo_scale_wet` | 0–1 | Prop albedo luminance |
| `sand_darkening` | 0–1 | Exposed sand ROI luma |
| `wet_darkening` | 0–1 | Wet albedo loss. Mutually exclusive with sand or paired albedo endpoints |
| `drying_rate` | Units/s, positive | Surface loss without new water. Default 0.075 |
| `absorption` | 0–1 | Up to 55% of the deposit can bind inside the material. Surface water dries first. Replay preserves both amounts |
| `film_strength`, `film_roughness`, `film_specular` | 0–1 | Surface film coverage, smoothness limit and specular target |
| `puddle_retention` | 0–1 | Scales local pooling on flat ground after slope and relief |
| `runoff_strength`, `droplet_retention` | 0–1 | Strength of vertical streaks and fraction of sites holding beads |
| `impact_strength` | 0–1 | Normal perturbation from fresh rain on exposed upward faces |
| `snow_retention`, `snow_slope` | 0–1, 0–90° | Horizontal capacity and slope cutoff |
| `wind_response`, `wind_stiffness` | 0–1 | Deflection and recovery |

## 5. How to verify

Outpost and croft guards share exposure per wearer. Register the body when its patrol mesh mounts, including deferred actor loads. Hide and Welt use leather, Chestnut uses wood, Steel, Pewter and Brass use metal, and Madder, Cowl, Quilting and Shadow use cloth. Each source slot keeps its tint and dry finish. The weather surface test checks the mapping on both guard models. Mobile wood uses instance slot 14 for available surface water. The kiln attenuates moisture near its hearth.

`./verify.ps1 material_wetness weather_surfaces`

Run [the material shadow probe](../../tools/profile_material_shadows.gd) at 3840×2160 with `--gpu-profile --fixed-fps 60` and `-- --real --foliage`. Substitute `--rock` or `--structure` to profile another family. The separate `--surface` comparison checks terrain wetness, film and snow against visible controls. Keep image readbacks outside timing windows.

For CPU and viewport measurements, run `python tools/capture.py --fixed-fps 60 --disable-vsync --windowed --resolution 1280x720 --script res://tools/probe_weather_cost.gd` on the background desktop. Append `-- --4k` for the 3840 × 2160 viewport run. Each pair is median and p95. Tick sections use microseconds and viewport times use milliseconds. The 720p pass detaches automatic vegetation contact for the rest of the probe so the timed update runs once per sample.

## 6. Known traps

- Shader parameter readback can return a value written under an undeclared name.
- Original dry scenes can already miss full-frame thresholds. Record those misses alongside the dry migration and wet ROI evidence.
