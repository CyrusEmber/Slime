# Design

## Research findings that shaped this

1. **Unreal's PCG does not author terrain height.** The PCG Framework reads landscape data (`Surface Sampler`, `Get Landscape Data`) and outputs point data; it has no native node that writes a heightmap. Height comes from a landscape sculpt, an imported heightmap, Landscape Splines on an edit layer, the Landmass plugin's Blueprint brushes, or a Nanite mesh terrain. The PCG part of the chain only scatters on top.
2. **The terrain-authoring half of the UE story is offline field operators.** Gaea, World Machine, Houdini and Landmass all converge on the same operator set: FBM, ridged noise, domain warp, erosion, terracing, flow accumulation. These are array-to-array transforms, not graph-editor features.
3. **Godot has no maintained PCG-graph addon.** Terrain3D exists and is a heightmap terrain renderer, but it paints textures and details over a heightmap grid, which does not fit a faceted diorama look. A GraphEdit-based node editor would be original work of roughly 3000–4000 lines before it is useful.
4. **Global shader uniforms exist in Godot 4** (`global uniform`, `RenderingServer.global_shader_parameter_set`, `ShaderGlobalsOverride`) and are the equivalent of Unreal's Material Parameter Collection. They are not used anywhere in this project yet.
5. **Helldivers 2 lays out levels as 2D shape packing on a Voronoi grid, driven by plain text files.** Its principal level designer states that the mega-city generator packs "pre-made bit[s] of level" called Stamps onto a Voronoi grid, that "zoning rules ... decide how a level is laid out and filled with Stamps", and that "the system works off text files with no visual editor". The generator shipped for natural landscapes only; man-made layouts needed a separate zoning step. Craters are shallow decals, not heightfield edits — the discontinued Bitsquid/Stingray engine caps persistent large-scale destruction, so that half of the game is not transferable.

## Decisions

### D1 — Operator chain over a height array, not a node graph

Each operator is `static func(field: HeightField, params: Dictionary) -> void`. Run `terrain.operators` in JSON array order. Height operators mutate the height array and `flow_accumulation` writes a separate field from the heights at its position in the chain.

Alternatives: a GraphEdit editor (rejected: 3000–4000 lines plus cache invalidation, for a project with one terrain scene), a scatter-only module with no terrain generation (rejected: the requirement is explicitly non-island terrain).

Reason: the chain is exactly the offline half of the Unreal workflow, tested headlessly without rendering. If a graph editor is ever wanted, each operator becomes one node with no rewrite. Helldivers 2 is the confirming case: a shipped title runs its whole layout generator off text files with no visual editor, so a graph editor is not a prerequisite for this kind of pipeline.

### D2 — Per-material uniform writes driven by a state dictionary

`MaterialLibrary` owns one instance per material id. `StateBus` holds `{ "wetness": float, "rain": float }` and pushes the computed values into each registered material's shader parameters through a response table in `data/materials.json`.

Alternatives: global uniforms only (rejected as the primary path: the values cannot be read back under `--headless`, so no test can assert them, and every surface would share one curve), baked vertex-colour wetness (rejected: cannot change at runtime, which is the stated use).

Reason: per-material writes are observable from a headless test via `ShaderMaterial.get_shader_parameter`, and each surface keeps its own curve — sand darkens less than rock, grass dampens at half rate. A global uniform can be added later as a broadcast shortcut without changing the response tables.

### D3 — Scatter as a density product, then prune, then batch

Generate candidates and evaluate the base density once per rule. Apply zone and stamp masks to those candidates before pruning by minimum spacing with a spatial hash. Prune once per rule across its allowed area, including across stamps. Batch survivors by asset and material into one `MultiMeshInstance3D` per group.

Alternatives: maintaining explicit point lists in JSON (rejected: cannot regenerate for a new landform, which is the current failure), per-object `MeshInstance3D` (rejected: `draw_calls < 120` in `docs/contract.md`).

Reason: mirrors `Surface Sampler → Density Filter → Self Pruning → Static Mesh Spawner` and keeps the density combinatorics (`max`, `clamped add`, `min`) available as separate terms.

### D4 — Shared tile edges

Tiles using the same recipe and grid spacing sample noise with the world seed at integer world grid coordinates. With `grid` samples per side, each tile advances `grid - 1` samples so adjacent tiles share one row or column. Use `hash(world_seed, tile_x, tile_y)` for tile-local random choices such as droplet starts. Pointwise height operations use world coordinates. Operations that read neighbouring heights or move material, including array-based warp and erosion, leave the tile perimeter unchanged. The scene uses one field, and a two-tile test checks the shared-edge rule.

### D5 — Colour stays with height bands and slope, three hue groups

Hard rule 6 in `AGENTS.md`: the number of palette hue groups never changes. The new terrain palette keeps three hue groups (sand, olive, rock) and varies only lightness and saturation. No noise mixing into albedo; `terrain_blend.gdshader` is the recorded counter-example.

### D6 — Layout is Voronoi zoning plus stamp packing, layered above the field and the scatterer

Three layers, each readable on its own:

1. `voronoi_zones(grid_x, grid_y, zone_count)` splits the field into deterministic zones, one label per cell, each zone carrying `{ role, biome, max_stamps }`. Roles: `landmark`, `fill`, `empty`.
2. `stamps` are rectangular footprints packed inside their allowed zones by greedy area-descending insertion into a free-cell bitmap, then snapped to the zone's terrain. A stamp declares `size_m`, `role`, `biome`, `max_slope_deg`, `min_gap_m` and the scatter rule ids it owns.
3. The exclusion matrix in `data/pcg.json` blocks configured role pairs within a distance. The initial matrix has a `landmark`–`landmark` entry. `fill`–`landmark` is unpaired.

Alternatives: pure Poisson point scattering with no zones (rejected: it cannot express "this whole quarter is a settlement and that quarter is empty", which is what makes a landscape read as designed); a hand-placed prefab table (rejected: hard rule 2 forbids hand placement, and it cannot regenerate for a new landform); UE-style `Hierarchical Generation` grid recursion (rejected: adds a level for the same zoning win D6 already gets).

Voronoi zoning supplies both placement roles and biome labels. A stamp supplies a binary `stamp` density term for its owned rules. A candidate passes the term inside any footprint that owns the rule. The masked candidates are a subset before spacing is applied.

Zone count and stamp sizes stay in `data/pcg.json`, so map size, object count and sightline distance become the three performance levers, matching the three the Helldivers 2 team tuned.

## Operator table

The table lists available steps. The JSON array controls execution order.

| Step | Params | Effect the test asserts |
|---|---|---|
| `fbm` | `octaves`, `frequency`, `lacunarity`, `gain` | output mean and range match a reference recompute |
| `ridged_mix` | `amount`, `frequency` | raises the share above the unmodified fixture's 90th-percentile height, using that same height for both fields |
| `domain_warp` | `amplitude_m`, `frequency`, `octaves` | changes interior sample heights on the test fixture while preserving histogram quartiles within 10% |
| `terrace` | `step_m`, `sharpness` | modal histogram gaps at multiples of `step_m` |
| `droplet_erosion` | `droplets_per_cell`, `radius`, `inertia`, `capacity`, `erode_rate`, `deposit_rate`, `evaporation` | lowers mean absolute slope and lowers the 99th percentile height |
| `thermal_erosion` | `talus_deg`, `iterations` | max slope falls to at or below `talus_deg` |
| `flow_accumulation` | `rain`, `d8` | on a synthetic V-valley, the maximum accumulation cell lies within one cell of the valley axis |
| `spline_carve` | `points[]`, `width_m`, `depth_m`, `falloff`, `mode` | centreline drops by `depth_m` within 2%, and the drop at `width_m` is under 5% of it |
| `slope_field`, `curvature_field`, `water_distance` | — | derived fields are finite everywhere and match a finite-difference recompute |

## Build order

Run these stages in order.

1. `terrain.operators` run in recipe order.
2. Slope, curvature and water distance are computed once from the finished height array.
3. `layout.zones` label cells.
4. `layout.stamps` pack into their zones and apply the exclusion matrix.
5. `scatter` evaluates each rule, masks candidates by zone and stamp, prunes, then batches.

## Data contract (`data/pcg.json`)

```
seed, grid, size_m
terrain: { operators: [ { "op": "fbm", ... }, ... ] }
layout:  { zones:  { "count": int, "roles": [ "landmark" | "fill" | "empty" ] },
           stamps: [ { "id", "role", "biome", "size_m": [w, d], "max_slope_deg",
                       "min_gap_m", "max_count", "rules": [rule id, ...] } ],
           exclude: [ { "a", "b", "min_distance_m" } ] }
bands:   [ { "y": float, "slope_deg": float, "group": int, "lightness": float } ]
scatter: [ { "id", "asset", "material", "density", "min_spacing_m",
             "scale_range", "sink_m", "align_to_normal", "collision",
             "density_map": [ { "type": "noise" | "slope" | "height" | "circle" | "water_distance" | "stamp", ... } ] } ]
```

`bands` entries reference `group` 0–2 only. Reject a fourth group. Report unknown stamp rule ids, stamp roles and exclusion roles before creating instances.

## Visual verification

`--set pcg` selects the PCG scene, its camera presets and the `screenshots/pcg` directory in both capture commands. Use the same comparator and measurement script for both sets. PCG metrics combine image statistics and render counters, skipping islet-specific transects and the islet art reference.

Use the first capturable PCG revision with the non-flat FBM fixture and both presets as the PCG base. Capture each comparison at matching camera settings and resolution. The sand wetness check uses an islet baseline with the original beach and reef presets.

## Risks

- **P1 — erosion cost.** Record the uncached run at grid 512 and 0.5 droplets per cell. Add a build-time bake only if it exceeds 5 s. Key it by a digest of the generator version, world seed, tile coordinates, dimensions and ordered operator parameters. Load only the exact match and regenerate on a miss.
- **P2 — capture plumbing.** Wire the two capture commands to the same set and presets before capturing a PCG baseline.
- **P3 — faceting against erosion.** Measure `edge_density` against the 0.04–0.10 target with a fixed non-flat height function, camera, resolution and material. Hold the world footprint fixed while comparing grid sizes. Inspect the terrain in the captures to confirm its facets are visible.
- **P4 — palette drift.** New bands are the easiest place to break `top8_hue_share > 0.65` and `unique_colors_5bit < 3000`. Mitigation: three hue groups only, step-and-hold between band colours rather than smooth blends, measure on the first capture.
- **P5 — material state without a renderer.** The bus test asserts uniform values. The islet sand round compares the same dry-sand region at `wetness` 0.0 and 1.0.
- **P6 — stamps against the no-hand-placement rule.** Hard rule 2 in `AGENTS.md` forbids hand-placed objects, so a stamp cannot be a hand-built prefab like Helldivers 2's. Mitigation: a stamp is a footprint plus a parameter set, its contents come from the same scatter rules, and the stamp test asserts that a stamp produces its contents by rule, not by a stored transform list.
- **P7 — packing leaves visible regularity.** Use a seeded shuffle within each area band and inspect the packed scene in the overview capture.

## Out of scope

- Replacing or retuning the islet. The islet keeps its ring profile, its captures and its metrics.
- Runtime streaming or world partition. Tiles are generated at build time.
- A node graph editor.
- GPU pipe-model erosion. Droplet and thermal erosion cover the visible effect.
- Vegetation LOD, wind animation and seasons beyond the `wetness` and `rain` states.
- Runtime terrain destruction. The reference title caps it at shallow decals because of its engine, and a deformable diorama fights the fixed capture baselines this project measures against.
