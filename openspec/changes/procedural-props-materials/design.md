# Design

## Geometry and batches

At scene build, generate each recipe's Mesh variants once and reuse them for that build. Derive the variant seed with `("%s|%d|%d" % [recipe_id, recipe_seed, variant_index]).hash()` using a zero-based index. The placement seed chooses among the resulting variants. Changes to placement order keep each variant's geometry intact. Start with two variants per kind.

| Kind | Generator entry point and migration |
|---|---|
| Grass | Use `IsletAssets.grass_tuft(blades := 12, seed_value := 9182)` for islet and PCG. Replace the internal fixed seed with the argument. Existing islet calls keep the default and PCG passes the derived variant seed. |
| Stone | Construct a fresh RNG from the derived seed for each variant and pass it to the existing `Props.make_shore_stone(rng)`. The PCG path calls this mesh function directly. `build_rocks` remains the legacy placement entry point. |
| Palm | Add `Props.make_palm_parts(variant_seed: int) -> Dictionary`, returning `trunk` and `crown` meshes. Sample height, lean and the 11 frond shapes once per variant with a fresh RNG. Reuse the trunk mesh builder and `IsletAssets.palm_frond(length, droop, rng)`. Use the opaque vertex-color shader for the trunk with its own material id and fixed endpoints (roughness 0.95, albedo scale 1.0). Bake crown offset and each frond's rotation into its vertices and normals in tree-local space. Bake per-frond brightness into vertex colors. A shared crown shader uses vertex color, disabled culling and backlighting. Use one placement transform for both parts. |

### Batch ownership and migration

`scripts/environment/mesh_batch.gd` is the common MultiMesh builder for PCG and islet grass. Replace creation and buffer writes in the islet's `_add_grass_batch` with calls to it. Keep the islet's existing patch grouping, appearance, transform and tint order. Omit the custom-data channel for islet grass so the shader receives its zero default for darkening. The meadow's `vegetation.gd::_make_tuft_mesh` and `assets/shaders/grass.gdshader` remain private to the legacy meadow path. Only PCG uses the batched stone and palm paths in this change.

PCG groups placements across rules by Mesh variant part and material id. The builder emits one `MultiMeshInstance3D` per group. It takes Mesh and material resources, transforms, tints and optional custom data. Enable the required channels before setting `instance_count`. The builder creates rendering nodes only. The caller creates physics bodies and shapes for placements that request them.

Use instance color for lightness and saturation within the existing hue groups. PCG grass uses `INSTANCE_CUSTOM.x` as a darkening amount in 0–1. Read it in `vertex()`, pass it to `fragment()` through a varying, and multiply the existing grass albedo by `mix(1.0, 0.85, amount)`. Zero preserves the current look. Headless checks inspect the groups and the transform, tint and custom data prepared for each instance before upload. Forward+ checks render the same grass mesh with tint and custom data varied independently, holding material, camera and lighting fixed. Headless MultiMesh instance getters return dummy data.

MultiMesh visibility is evaluated for the whole batch. Keep one batch per populated Mesh variant part and material pair in the first PCG scene. Record `draw_calls`, `primitives` and `frame_ms` for both PCG shots before and after adding props. If the detail shot shows a small part of the scatter area but adding props increases its primitive count by nearly as much as in the overview, use the same placements and shots for a follow-up comparison with spatially grouped batches. Require the existing draw-call budget in that comparison.

### Configuration

`data/props.json` is an object keyed by asset id. Each entry requires `kind` (`grass`, `stone` or `palm`), integer `seed`, positive integer `variant_count` and a `materials` object. Grass also requires a positive integer `blades`. Material part keys are `body` for grass and stone, and `trunk` plus `crown` for palm. Each value names a material id. For example:

```json
{"tuft": {"kind": "grass", "seed": 9182, "variant_count": 2, "blades": 12, "materials": {"body": "grass"}}}
```

`data/materials.json` is an object keyed by material id. Each entry requires `shader`, a `res://` path to a spatial Shader. Optional `uniforms` supplies finite float values by local shader uniform name. Wetness response endpoints are ordinary material constants. For grass and rock, the shader interpolates `roughness_dry` to `roughness_wet` and `albedo_scale_dry` to `albedo_scale_wet`. The material library sets these constants when it creates the material.

```json
{"grass": {"shader": "res://assets/shaders/environment/islet_grass.gdshader", "uniforms": {"roughness_dry": 0.86, "roughness_wet": 0.74, "albedo_scale_dry": 1.0, "albedo_scale_wet": 0.95}}}
```

Validate required fields, types, shader and material references before building affected props. Godot parses JSON numbers as floats. Validate `seed`, `variant_count` and `blades` as finite whole numbers before converting to integers. Limit numeric seeds to the safe integer range of JSON's double representation (±9,007,199,254,740,991), `variant_count` to 1–16 and grass `blades` to 1–64. The islet loads its sand and grass material ids. Validate the whole table in the material test. Validate each configured uniform against `Shader.get_shader_uniform_list()` and require a declared float parameter. Readback alone also succeeds for names the shader never declared. For the grass and rock response endpoints, use values in 0–1 with each wet value at most its dry counterpart. Report the failing id and field. Tune the example endpoints against the material tests and visual contract.

## Shared materials and weather

`MaterialLibrary` belongs to the scene and returns one `ShaderMaterial` per shared id. Register `WetnessState` as an autoload and declare `world_wetness` as a float shader global with default 0.0 in `project.godot`. The autoload owns the CPU-side value. Its setter clamps finite writes to 0–1 and counts every out-of-range write. Reject non-finite writes, count them once and keep the last valid value. Publish the clamped value via `RenderingServer.global_shader_parameter_set()` only when it changes. Shaders read the same global on their next draw, including the first draw after a scene rebuild. Read gameplay and test state from the autoload. The existing weather preset still supplies normalized rain intensity and the water controller receives drop attempts per second.

In `islet_sand.gdshader`, keep the current height term as `height_wet`. Use `wet = max(height_wet, world_wetness)` for the existing roughness and specular blends. Multiply the existing albedo by `1.0 - sand_darkening * (wet - height_wet)`, with `sand_darkening` in 0–1. With external wetness at 0.0, the multiplier is 1.0 and the existing shore band stays intact.

The sand recipe supplies `sand_darkening` as a constant. The islet sets local sand geometry and reflection uniforms on its scene material. At scene entry, apply optional numeric `weather.wetness` from `data/environment.json` before building materials. If the key is absent, keep the session state. In `islet_grass.gdshader` and `prop_rock.gdshader`, interpolate the configured endpoints using `world_wetness`. For the islet grass material, both roughness endpoints are 0.86 and both albedo endpoints are 1.0, preserving the islet grass appearance throughout the sand comparison. PCG grass uses the same dry values and its own wet endpoints. `prop_rock.gdshader` uses opaque vertex-color shading for PCG rock and palm trunks. The existing `shore_rock.gdshader` remains mirror-only, and the legacy meadow keeps its own shader.

## Wet-sand measurement

Capture `beach` and `reef` before the sand migration, after the migration at wetness 0.0, and after the migration at wetness 1.0. Use the same camera, weather preset, lighting, resolution and scene inputs across all three captures apart from the implementation and wetness changes under review. Record the chosen rectangular region of exposed sand from the original dry `beach` image, avoiding water, props and shadow boundaries. Keep those pixel coordinates for all captures. Compare original dry to migrated dry for preservation of the shoreline wet band and exposed sand appearance. Compare migrated dry to migrated wet for the wetness effect. Sand is the only surface that responds to the wetness setting in this comparison.

Extend `tools/measure_islet.py` with optional `--roi SHOT X0 Y0 X1 Y1`. Coordinates are zero-based with exclusive right and bottom edges. Compute `roi_luma_mean` from the existing luma array in the named shot. Reject unknown shots and empty or out-of-bounds rectangles. Write each capture's measurements to a separate output file so the round's saved evidence stays intact. With no flag, keep the existing measurement output.

Review each capture against the applicable targets in `data/metric_targets.json`, including full-frame `luma_p50` and `sand_share` for both shots and the existing reef transects for `reef`. Record the result for dry appearance and the result for the wetness effect (migrated dry ROI mean minus wet ROI mean must exceed 0.02). For each contract miss, record the shot, target and all three measured values. If the original dry capture already misses a target, log the pre-existing miss for baseline repair and keep the round pending. Historical `water_entry_orientation_01` evidence suggests checking `sand_share` first. Tune the sand response for a wetness-effect failure or a regression introduced by that response. Use fresh labels for retries and keep the ROI, resolution and contract thresholds fixed. Accept the visual round once the dry comparison, wetness effect and applicable contract checks pass.

## Water

Water optics and wave settings come from `data/environment.json` via `WaterSettings`. Keep that source shared by water rendering and physics.

A water surface needs its own material when it binds its own `bed_height`, ripple texture and rectangle, planar reflection texture, or wave phase. Underwater post-processing has a separate material. The water controllers own their local bindings, wave phase and ripple simulation.

## First delivery

Capture the original dry sand control before changing the shader or its bindings. Build the material library and prove the complete grass recipe and batch path in a small Forward+ render. Review grass, stone and palm variants together on the [generated beach](../../../docs/modules/procedural-props.md). Compare the same terrain with and without those batches, holding the seed, camera, lighting, resolution and terrain inputs fixed. Verify the islet grass builder migration in a separate dry islet round.
