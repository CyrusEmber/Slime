---
owner_files:
  - data/materials.json
  - project.godot
  - scripts/materials/material_library.gd
  - scripts/materials/wetness_state.gd
  - scripts/environment/weather_surfaces.gd
  - scripts/environment/weather_exposure.gd
  - assets/shaders/environment/weather_surface.gdshaderinc
  - assets/shaders/environment/weather_snow.gdshaderinc
  - assets/shaders/environment/weather_solid.gdshader
  - assets/shaders/environment/weather_solid.gdshaderinc
  - assets/shaders/environment/street_water.gdshaderinc
  - assets/shaders/environment/weather_solid_two_sided.gdshader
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

- `scripts/materials/material_library.gd` loads `data/materials.json` and resolves a shared ShaderMaterial by id.
- Play and PCG inspection load the shared sand, stone, bark, frond, sedge, shell and outpost materials. The isolated shore fixture also uses `islet_grass`. The island generator binds the linear relief atlas to `beach_stone` and a repeating grain map to `beach_bark`. The bark shader reads grain strength from vertex alpha. Fronds and sedge share the folded leaf shader with separate wetness settings. The detailed PCG beach supplies the sand shader with a local contact mask and its world bounds. The full-library test validates every entry.
- `scripts/materials/wetness_state.gd` publishes `world_wetness`, declared in `project.godot`. The islet applies its optional setting at scene entry.

## 3. Invariants

- Configured constants refer to declared float uniforms. Each material id resolves to one instance per scene library.
- On a valley map with a rendering device, `add_variant` copies the outpost wood and masonry finishes and their response profiles before weather setup. The two `valley_outpost_*` entries use the shore clipping shader. The island keeps the original shaders. The paired finishes receive the same wetness, snow, tint and joinery settings.
- Shared 2D value noise keeps two hash scales. Island sky and sand use `ISLET_HASH_SCALE`. Alpine sky, beach stone and post-processing use `DETAIL_HASH_SCALE`. Switching scales changes the pattern.
- CPU wetness persists across scene rebuilds. A finite input is clamped and counted when out of range. Non-finite input is counted and leaves the value intact.
- An explicit session wetness edit updates the reference and exposed responses together. Rain advances a reference and one sample per fixed material. The shelter map protects covered fragments. The tunnel, porches and transformed kingdom gate contribute their world bounds. Seabed batches are flagged separately from land placements.
- The shelter texture retains the island's 512 × 512 height map. Valley roofs and covered bridges occupy only the 16 m pages they touch. Each page has 256 × 256 samples at 0.0625 m spacing. Rain, snow and CPU exposure queries read the same page index and use the highest overlapping roof.
- The box, driftwood and player carry their own histories. A same-form rebuild keeps the history and replay identity. Respawning or changing form starts a new sample. Hold freezes deposits while the current location still gates impacts. Soft bodies read their own contact lift and floating bodies reuse their buoyancy observations.
- The knight samples exposure once. Metal, leather and fabric dry, retain snow and replay separately. Each distinct source material is bound once per wearer. The adapter preserves tint, dry roughness, metallic response and the GLB cull mode. Texture-free armor uses the `HERO1_SOLID` variant of the shared weather shader. Albedo textures, normal maps or painted vertex tint select the general shader. Both paths use the same snow, splash and wet finish response. The visor interior, face, emissive and transparent passes stay separate. Gel, stone plates and fabric use the same response values on their own shaders.
- Hero1 assemblies tagged `asset.extras.hero1_ao` store visibility in vertex alpha. Their polished plates sample a 32×32 per-face grayscale cubemap in world reflection space. Sky energy scales the baked response. Snow, occlusion and the shoulder inlay mask reduce it. After a major change to the terrace or the knight's station, rebuild the local distribution with `python tools/capture.py --disable-vsync --fixed-fps 60 --script res://tools/bake_hero1_reflections.gd -- res://assets/textures/hero1/armor_reflections.res`. Run the command through the project scratch helper with a log under its scratch path.
- In F6 a layout change replaces the shelter map for the shared materials, water, falling drops and snow. Removing the last structure clears the bindings. Rerolling foliage alone reuses the current map. These edits preserve the inspection time and the fixed material samples.
- The material table keeps existing wet endpoints in `uniforms`. Optional `response` fields use declared float uniforms, except for CPU drying. The shader include reads the local sample once and preserves the shoreline floor. Instance slots 11–13 carry submerged status, local history and tint independently of MultiMesh custom data.
- At or below 0 °C, exposed horizontal faces retain snow up to their capacity. Above 0 °C, falling flakes contribute liquid and only snow actually lost produces meltwater. A second liquid value keeps thaw off steep faces. A submerged body sample sheds cover. A gel sample sheds its trace after snowfall. Gel, rock, armour and cloth keep local texture coordinates for moving patches. The face and emissive parts keep their own shading.
- Plant protection uses the last actual liquid contact. Dry grass exposes the green base of the blade, wet grass shows a cool glint, and spent stubble stays dark through snow and thaw. A wetness inspection does not change the six-second deadline. See [vegetation contacts](islet-environment.md#vegetation-contact).

## 4. Tunables

| Key | Units | Affected output |
|---|---|---|
| Optional `weather.wetness` in `data/environment.json` | 0–1 | Scene-start surface wetness |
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

Outpost guards share exposure per wearer. Hide and Welt use leather, Chestnut uses wood, Steel, Pewter and Brass use metal, and Madder, Cowl, Quilting and Shadow use cloth. Each source slot keeps its tint and dry finish. The weather surface test checks the mapping on both guard models. Mobile wood uses instance slot 14 for available surface water. The kiln attenuates moisture near its hearth.

`./verify.ps1 material_wetness weather_surfaces`

For CPU and viewport measurements, run `python tools/capture.py --fixed-fps 60 --disable-vsync --windowed --resolution 1280x720 --script res://tools/probe_weather_cost.gd` on the background desktop. Append `-- --4k` for the 3840 × 2160 viewport run. Each pair is median and p95. Tick sections use microseconds and viewport times use milliseconds. The 720p pass detaches automatic vegetation contact for the rest of the probe so the timed update runs once per sample.

## 6. Known traps

- Shader parameter readback can return a value written under an undeclared name.
- Original dry scenes can already miss full-frame thresholds. Record those misses alongside the dry migration and wet ROI evidence.
