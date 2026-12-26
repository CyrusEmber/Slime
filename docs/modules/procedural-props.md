---
owner_files:
  - data/furniture.json
  - assets/models/make_furniture.py
  - assets/models/furniture_parts.json
  - scripts/environment/furniture_parts.gd
  - scripts/environment/furniture.gd
  - tests/test_furniture.gd
  - data/props.json
  - data/beach_props.json
  - data/mainland_trees.json
  - assets/models/make_beach.py
  - assets/models/make_oak.py
  - assets/models/oak_parts.json
  - production/models/oak/model.blend
  - assets/models/make_field_oak.py
  - assets/models/field_oak_parts.json
  - assets/textures/field_oak.png
  - assets/textures/field_oak.png.import
  - production/models/field_oak/model.blend
  - assets/models/field_oak_sprays.json
  - production/models/field_oak_sprays/model.blend
  - assets/textures/oak_sprays.png
  - assets/textures/oak_sprays.png.import
  - assets/textures/oak_leaf_detail.png
  - assets/textures/oak_leaf_detail.png.import
  - assets/models/make_oak_lobes.py
  - assets/models/oak_lobes.json
  - assets/models/oak_lobes_NOTICES.txt
  - production/models/oak_lobes/model.blend
  - assets/textures/oak_lobes.png
  - assets/textures/oak_lobes.png.import
  - assets/textures/oak_lobes_detail.png
  - assets/textures/oak_lobes_detail.png.import
  - assets/models/make_harvest.py
  - assets/models/make_harvest_lods.py
  - assets/models/export_demo_high.py
  - tools/bake_demo_high.gd
  - assets/models/demo_high/plant_berry_bush.res
  - assets/models/demo_high/plant_wheat.res
  - assets/models/demo_high/plant_chia.res
  - assets/models/demo_high/plant_fungi.res
  - assets/models/demo_high/stone_0.res
  - assets/models/demo_high/stone_1.res
  - assets/models/demo_high/terrace_0.res
  - assets/models/demo_high/terrace_1.res
  - assets/models/demo_high/fault_0.res
  - assets/models/demo_high/fault_1.res
  - assets/models/demo_high/boulder_0.res
  - assets/models/demo_high/boulder_1.res
  - production/models/harvest/model.blend
  - production/models/harvest/harvest_lods.blend
  - assets/models/harvest/plant_berry_bush.res
  - assets/models/harvest/plant_wheat.res
  - assets/models/harvest/plant_chia.res
  - assets/models/harvest/plant_fungi.res
  - scripts/environment/harvest_model.gd
  - tools/bake_harvest.gd
  - assets/shaders/environment/harvest.gdshader
  - scripts/environment/harvest_lod.gd
  - tests/test_harvest_lod.gd
  - assets/models/shore_sculpt.py
  - assets/textures/shore_relief.png
  - assets/textures/palm_grain.png
  - scripts/environment/shore_rock.gd
  - production/models/beach/model.blend
  - assets/models/beach_parts.json
  - assets/shaders/environment/beach_shell.gdshader
  - assets/shaders/environment/beach_stone.gdshader
  - assets/shaders/environment/beach_bark.gdshader
  - assets/shaders/environment/beach_foliage.gdshader
  - scripts/environment/beach_parts.gd
  - scripts/environment/oak_parts.gd
  - scripts/environment/beach_patch.gd
  - scripts/environment/island_props.gd
  - scripts/environment/island_understory.gd
  - scripts/environment/prop_lod.gd
  - tests/test_beach_props.gd
  - scripts/environment/prop_recipes.gd
  - scripts/environment/tree_cards.gd
  - scripts/environment/mesh_batch.gd
  - tests/test_procedural_props.gd
  - tools/probe_props.gd
  - tools/probe_prop_visibility.gd
---

# Procedural props

## 1. One-line role

Build reusable grass, stone, shell and palm variants and group prop placements into render batches.

## 2. Entry and interface

- Follow the [procedural modeling guide](../design/world/procedural-models.md) for a recipe walkthrough, Blender rebuild and Godot import.
- `scripts/environment/island_props.gd` combines `data/props.json` and `data/beach_props.json` for the PCG island. `scripts/environment/prop_recipes.gd` requires an explicit `shape` for every recipe. `get_parts` returns the cached meshes and material ids selected by the placement seed.
- `scripts/environment/mesh_batch.gd` groups placements with `asset`, `seed`, `transform` and optional `tint`, `custom_data` and `lod_group`. The caller attaches batches by region. Dry tufts from the meadow and strandline share batches after sampling. Submerged tufts stay separate. For seabed rocks, `lod_group = "shelf"` lets large shelves and small debris select different levels while sharing variant meshes.
- The [PCG beach patch](../design/world/pcg.md) replaces the inspection palm and scatters two outcrops and a shoreline boulder around the existing palm anchor. The local height gradient sets the bank direction. Sedge grows around each outcrop’s transformed mesh bounds. Rebuilding bakes a 256×256 local contact mask from the placements for the sand shader. The inspection patch is visual only. The [survival demo](islet-environment.md#island-playground) uses the same recipes with static collision for trunks and rocks. Shore trials keep their original palm and collider.
- Compare the [recipe views](../design/world/procedural-models.md#先试一次) with the [asset sheet](../../ref/environment/island-beach/02-beach-props.png). Keys 1–4 and recipe reload apply only to the non-playable preview.

### Furniture

The isolated courtyard loads [furniture.json](../../data/furniture.json) into its own
`PropRecipes` pool. A furniture-only table never loads beach templates.
`FurnitureParts` builds one indexed body per variant. The recipe supplies its
bounding dimensions in metres, type and material. Use 2–8 base boards and
0.05–0.14 m top thickness for tables, workbenches and counters. The second
variant adds one board. A 0.63 m table leg uses the turned template. Other
heights use straight stock. The bowl matches its Blender dimensions.

`Furniture.place` accepts a centre and rigid basis. The local origin is on
the floor, front along −X. Use the selected mesh bounds for reservations,
its local XZ support rectangle and upper Y for attachments, and
`Furniture.contacts` for static triangle contact. Keep the same asset ID,
seed and transform through placement, collision and `MeshBatch`. Furniture
uses a private material library with metric UV grain and vertex alpha for
grain strength. Other users of the weather shader retain projected grain.

See [manufacturing checks](../design/world/procedural-models.md#家具制作与验收)
for Blender export, UV inspection, collision probes and room trials.

### Mainland trees

The runtime pool bakes [canopy cards](../../scripts/environment/tree_cards.gd) once per variant. During deformation, the generator measures source extrema and records pine whorls or spray centers. It emits only the coarse source mesh needed for distant volumes. The mature oak already shares a single mesh. Offline template checks still build all source levels.

Oak groups stack [five ellipsoid layers](../../scripts/environment/canopy_tiers.gd) and reject buried samples. Cypress sprays grow upright. The three local levels keep every first, fourth and sixteenth card. Pine allocates the sparsest subset first, alternating opposite spokes across whorls before filling finer levels. The two leader slots in the sparsest set leave 58 branches available. Higher whorl counts retain all tiers even when there are more branches than slots.

UV2.x = 4 marks cards and UV2.y selects a spray or needle tile. CUSTOM0 stores the local center and width. [Tree foliage](../../assets/shaders/environment/tree_foliage.gdshader) uses the same geometry for camera-facing leaves and light-facing shadows with slope bias, following [riverfjs/stylized-tree](https://github.com/riverfjs/stylized-tree/tree/2f5241611d8ac9c47ea049581821300dcd576c54) and Dylearn. The shared three-step lighting also applies to palm fronds. Grass uses its own shader variant. Keep placement bounds and the distant silhouette source independent of the rendered card extents.

The [tree table](../../data/mainland_trees.json) uses the same `PropRecipes` validation and variant seeds as the island. `MeshBatch.attach_trees` shares the resulting meshes across terrain cells, PCG groves and settlement lots for the lifetime of a material library. The tree recipe bends the exported Blender bark and root parts around a common spine. The leaf blade retains its UVs and vertex colors. Oak forks carry overlapping fans, pine whorls have hanging side sprays and cypress sprays grow upright.

Edit height, radius, horizontal span, lean, branch or whorl count and value in the table. Keep the trunk and crown on the same placement. The mature oak uses one upright capsule at the base of the trunk. All other variants share a coarse wood mesh partitioned by triangle center into 2.5 m vertical sections. Both entry points render the full tree mesh.

| Species | Variants | Wood triangles | Crown triangles | Total per tree |
| --- | ---: | ---: | ---: | ---: |
| Oak (indices 0 and 2) | 2 | 11,796 | 2,268 | 14,064 |
| Mature oak (index 1) | 1 | 5,224 | 4,704 | 9,928 |
| Pine | 3 | 7,422 | 2,124 | 9,546 |
| Cypress | 2 | 7,422 | 11,076 | 18,498 |

The table counts the full offline source at level zero. Runtime crown triangles across the three local levels are 3,336 / 834 / 210 for oak, 1,920 / 480 / 120 for pine and 1,080 / 270 / 68 for cypress. Forest selection retains the shared distant prototypes. Fungi use the original `placement_bounds` projected at the final tree pose. Building clearance still considers rendered extents. Contact shapes come from wood.

In `shape`, `card_scale` controls visual coverage for all three species. Pine exposes `needle_aspect` (width relative to length), `droop` (quadratic drop), `spray_spread` (lateral spread relative to branch length) and `taper` (upper crown size reduction). These do not change the branch seed or card count. UV2.y uses 6/7 for cypress and 8/9 for pine, sharing the two needle atlas tiles.

Run `./tools/review-vegetation.ps1 pine 20261226-185200-example 1` before editing, then repeat with version 2. Use a fresh timestamp for each round. Choose oak, pine or cypress. The wrapper uses the hidden desktop, the project engine, Python and FFmpeg (or imageio-ffmpeg). It writes 4K stills and a four-second distance sweep to the temporary board. Check the printed scene target matches between runs. Run `./verify.ps1 procedural_props forest_selection valley_play` for source parity, whorl coverage, selection and final ecological footprints.

The optional zero-based `adult_variant` selects the [mature oak builder](../../scripts/environment/oak_parts.gd) for one oak variant. The [design sheet](../../ref/environment/creek-sunset/field-oak-design.png) shows the open-grown form and the bare scaffold. To regenerate the [seven Blender templates](../../production/models/field_oak_sprays/model.blend), [JSON](../../assets/models/field_oak_sprays.json) and both leaf atlases, run `blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P assets/models/make_field_oak.py -- <fresh-draft-path.blend>` from the repository root.

Godot transports bark rings along the tapering trunk and limbs. The first fork starts at 30% of recipe height. Up to nine limbs carry five side branches each, with an extra rising fork on the four lowest limbs at the current seed. Each secondary branch carries two twigs with six candidate sprays each. Keep the combined visual mesh at or below 10,000 triangles. The three slots for each part share its mesh. The trunk stores a shared capsule and local offset. Apply the placement scale to both in play. Preview, roots, limbs and foliage add no bodies.

The oak entry selects the crown with `adult_crown`. Both versions use the same wood, capsule and PCG placement. Both plan all spray candidates before estimating cover and sky exposure.

- `sprays` (also used when omitted) restores the previous crown. A tip is exposed if no other twig has a spray center within 0.275 times the recipe span. Replace each exposed eight-triangle fan with two diverging four-triangle arms rolled in opposite directions at one socket. The current seed produces 545 wide sprays and 43 forks.
- `lobes` adds one noisy closed volume per secondary branch. Each twig retains three directions with low cover. The inner fan carries a cupped leaf along its midrib. The two outer fans split into pairs of diverging arms. The current seed yields 49 volumes × 20 triangles, 98 leaves × 14, 98 fans × 8 and 392 arms × 4 for 4,704 crown triangles.

To rebuild the two extra templates and textures, run `blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P assets/models/make_oak_lobes.py -- <fresh-draft-path.blend>`. See [algorithm credits and licenses](../../assets/models/oak_lobes_NOTICES.txt). UV2.y selects the volume (4) or individual leaf (5) in [color](../../assets/textures/oak_lobes.png) and [detail](../../assets/textures/oak_lobes_detail.png). The upper 768 rows wrap the volume. The lower chart contains the leaf. The core stays fixed at the branch and the shader thins its grazing edges. Individual leaves inherit the fan's wind weight at the stalk.

`SPRAY_ARCH` and `SPRAY_FOLD` control the extra midrib arch and the wide fan's edge fold as fractions of spray length. `PARENT_PUFFINESS` blends smoothed normals towards the direction from the twig base to the vertex. Generate tangents after this step. The detail map gives individual leaves their own pitch, roll and midrib curvature.

Wood UV0 wraps the circumference and follows the sleeve length. Wood UV2 stores the oak marker 2 and section length. Spray UV0 stays local for wind. Spray UV2.x is 2 plus sky exposure and UV2.y selects one of four tiles. The wide fans occupy the top two thirds of both textures and narrow arms the bottom third. Import [color and cutout](../../assets/textures/oak_sprays.png) as sRGB and [detail](../../assets/textures/oak_leaf_detail.png) as linear RGBA with mipmaps. Preserve all four data channels. RG holds tangent normal XY, B holds visibility under overlapping leaves and A holds transmission. The shader combines visibility with canopy exposure and shades back faces using the inverted perturbation. The standalone GLB bakes atlas selection and exposure and embeds normal and occlusion maps. Wind, weather and leaf transmission run in Godot.

Run `./verify.ps1 procedural_props valley_editor valley_settlements valley_play` to check seeded meshes, grove placement, preview/play site transforms and rigid contacts.

### Survival demo source meshes

Survival and inspection rocks share the three PCG grids and the baked normal and cavity atlas `assets/textures/shore_relief.png`. The nearest grid uses 2,352 triangles per block plus moss, with a 10,000-triangle budget per complete rock variant. The survival scene leaves the eight full sculpts on disk. Harvest plants use their full source meshes up close and the three lower meshes from the harvest library at distance.

1. Run `blender --factory-startup -b --python-exit-code 1 -P assets/models/export_demo_high.py` from the repository root. It reads `source/harvest.blend` and the welded 196,608-triangle master in `source/beach_parts.blend`. It checks the full plant and shell templates against the recipe library. Intermediates go to `screenshots/harvest/demo_high/`.
2. Run the Godot console with `--headless --path . --script res://tools/bake_demo_high.gd`. This writes four plant resources and eight rock variants to `assets/models/demo_high/`. Repeat the bake after changing rock recipes or seeds. Re-export after changing source geometry.
3. Run `./verify.ps1 survival_catalog survival_transactions` and press F5 in the editor opened by `run-slime.bat`. Check actual mesh resources at spawn and beside each crop. The catalog passes four levels to `setup_model`. The original anchors and hidden berry socket meshes stay fixed across all cuts.

### Survival vegetation

The [survival landscape](islet-environment.md#vegetation-contact) binds each original transform to its batch and index before visibility packing. The foliage and bark shaders preserve `INSTANCE_CUSTOM.x` for pigment. The Y channel carries dry (0), wet (1), burning (2) or charred (3). Z is 1 for short grass and the negated first contact index for palms (root 0, trunk 1–3, crown 4). During ignition W tracks flame progress in grass growth intervals or palm sections. On palms W advances from 5 to 6 as the leaves burn back to the mesh variant’s local `crown_joint`. Spent grass shrinks to stubble. Spent palms lose their crown and fall.

`Batch.set_custom` updates the original value and any cached draw slots. `PropLod.move_instance` updates the pose, bounds and packed slots during a fall. The original planting point remains the key for contact and ground scorch. The log uses the trunk’s LOD2 collision shape at its resting pose.

### PCG island LOD

The inspection island uses three explicit meshes for each rock, palm part, grass tuft and flower group. The shell stays at one level. Each part exposes the full mesh as `mesh` and all meshes in `levels`, nearest first. The variant seed, root, foliage layout, placement and collision stay fixed. Blender exports the reduced foliage and trunk indices with the original templates. The rock builder selects three grids on the same UV charts. The reduced grids copy only referenced vertices, preserving seams, normals, tangents, colors and both UV sets.

`prop_lod.gd` tracks static placements in each regional MultiMesh. It retains potential shadow casters and mirror contributors, then packs retained transforms, colors and custom data into the visible prefix. The recipe supplies `lod_role` from the geometry kind or the palm part. Changing material preserves the cuts. In the inspection scene a batch uses the largest projected dimension of its retained placements. Perspective projection uses camera-space depth to the near side, so sideways movement at constant depth preserves size. A relative 9% margin in both directions avoids repeated switches near a cut. Rebuild after moving a static placement.

Meadow grass, shoreline pebbles and shells, inland ground cover, deadwood, underwater shoots and loose seabed fragments receive shadows and are culled against the main view. Survival applies this rule to all short grass. Palms, reef ledges and seabed shelves retain their shadow passes. The shadow sweep expands with distance down the sun ray. If only the shadow reaches the camera, its first possible entry depth limits the projected size. Visible instances keep their original cuts. The two coasts select palm detail independently, as do coastal and inland grass.

Shells, shrubs and mushroom clusters use a single level with visibility filtering. The decorative plants reuse the second mesh from the baked harvest library without fruit or collection logic. Inland contact shading uses a separate 256 × 256 mask so the beach retains its original texel density.

| Part | LOD0 / LOD1 | LOD1 / LOD2 |
|---|---:|---:|
| Grass and flowers | 21.5% | 8% |
| Shore rock | 32.5% | 13.5% |
| Palm trunk and roots | 38.5% | 14.5% |
| Palm crown | 48.5% | 19.5% |

### Harvest LOD preview

Rebuild with `blender --factory-startup -b --python-exit-code 1 -P assets/models/make_harvest_lods.py`, then run the Godot console executable with `--path . --script res://tools/bake_harvest.gd`. Blender checks geometry, attachments and budgets before writing `production/models/harvest/harvest_lods.blend` and the intermediate `screenshots/harvest/lod/harvest_lods.json`. The bake writes four compressed resources in `assets/models/harvest/`. The standalone preview loads species on first use. Live instances share meshes. The source high-poly file stays untouched. In Blender enable one LOD collection at a time for viewport and render.

Create a fresh `harvest_lod.gd` node and call `setup(id)` once with `plant_berry_bush`, `plant_wheat`, `plant_chia` or `plant_fungi`. The base includes soil. Individual `items` retain their transforms and visibility when their meshes change. All parts switch together at projected heights of 28%, 11.5% and 4.2% of viewport height, with a relative 9% margin in each direction.

The shader `harvest.gdshader` uses linear vertex RGB for pigment and the alpha byte for the Blender surface index. Keep entries 0–7 in sync with `SURFACES` and `make_harvest.palette()`. Entries 8–11 come from `export_pickups.py` for the [survival pickups](inventory.md#high-poly-pickup-preview). Object-space grain approximates the source color variation and bump at each material's scale. Check the Blender render against the in-engine high mesh before comparing LODs. A shared shader can drop the same detail from both meshes.

Run `./verify.ps1 harvest_lod` to check the exported meshes and both camera projections. For the four-row comparison run the console Godot executable with `--path . --script res://tests/test_harvest_lod.gd -- capture` in Forward+. The image goes to `screenshots/harvest/lod/godot.png`. Each row forces one level at the same size, from LOD0 to LOD3. These measurements cover the isolated viewport only.

Run Forward+ with `--path . --script res://tests/test_harvest_lod.gd -- transitions` to capture `switch.png` and `switch_side.png`. Approach each boundary from both directions. Each of the 24 comparisons checks the selected levels, silhouette overlap and foreground color error against `SWITCH_LIMITS`. These per-species limits guard the existing 720p views against regressions. Inspect the wheat awns at the last transition by eye. The `fidelity` option includes these checks.

LOD0 should look essentially identical to the source at the closest interaction distance. Append `-- reference` to the Blender command above to export a comparison mesh from `source/harvest.blend`. Run Godot Forward+ with `--path . --script res://tests/test_harvest_lod.gd -- fidelity` separately from the headless suite. Inspect `engine.png` and `engine_side.png` under `screenshots/harvest/lod/` at native size. Each pair shows the source on the left and LOD0 on the right. For these two views at 1280 × 720, each plant needs silhouette IoU ≥ 97% and mean absolute RGB error ≤ 10/255 over the foreground union. Also check leaf edges, veins, awns, fruit ridges, florets and gills by eye. Repeat at the actual interaction camera with final materials when integrating these assets.

The 720p side view also checks three interior patches on the chia leaf, mushroom cap and stem. Mean absolute luminance difference between horizontal neighbors must reach 5.5/255 on both meshes and stay within 30% of the high mesh. This catches a flat material shared by both sides. The limits are specific to these crops and light settings. Inspect the crops again if the view changes. Noise alone can raise contrast, so confirm the shape and direction of the details visually.

## 3. Invariants

- Geometry seeds depend on recipe id, recipe seed and variant index. Placement scans reuse the same variant meshes within one build.
- In LOD0 `part_ranges`, `blade` counts only leaves. The reed stem and seed head use `reed_plume` even though they reuse the blade template. Fire follows up to three distinct leaves per tuft. Only the folded surface and volume tips survive sampling.
- Within a region, one batch per populated combination of mesh part, material and `lod_group`. Trunk and crown share the placement transform. Physics and collision belong to the placement caller.

## 4. Tunables

| Key | Units | Affected output |
|---|---|---|
| `seed`, `variant_count` | Integer seed and 1–16 variants | Distinct, repeatable geometry |
| `blades` | 1–64 per grass tuft | Grass density and primitives |
| Grass `INSTANCE_CUSTOM.x` | 0–1 | Up to 15% albedo scale reduction before lighting |

### Beach recipes

The recipe id identifies a placement role. Land grass uses `meadow`, with shorter shoots around the edges of each patch. The seabed keeps `tuft` and flower groups use `sedge` variant zero. All three reuse the same folded blade template. Each land tuft keeps its own wetness and fire state.

The wall and seabed share `stone`. Land and reef placements reuse the beach rock presets. All three shore presets use `shape.type = rock`. Combine the optional rock controls in any one `shape` without changing its id, seed or placement. For example, add `gap = 0.08`, `waist = 0.15` and `roundness = 0.5` to `terrace` to split and erode every shelf. The old type names `ledge`, `split` and `worn` alias the same generator. Sizes are nominal metres before deformation and burial.

| Shape | Controls |
|---|---|
| All | `value` scales brightness (palm foliage only for trees). Optional `saturation` mixes from grayscale at 0 to the original palette at 1. |
| `rock` | `width`, `height`, `depth` scale the part. `roughness` (0–0.15) varies vertex height as a fraction of the rock height. |
| Layers | `beds` (1–6, default 1) adds overlapping shelves. `rise` (0–0.75) lowers the outer shelf. Signed `dip` (±0.35) slopes the beds. |
| Fracture | `gap` (0–0.35 of width, default 0) opens two matching faces. `lean` (−0.4 to 0.55) shears both halves. `shard_height` (0.4–1.25) stretches the smaller piece along the fault. |
| Erosion | `roundness` (0–1) interpolates from a squared profile to a worn shell. `waist` (0–0.32) narrows its erosion band. |
| Edge damage | `edge_chips` (0–1, default 0) cuts wedges into the existing silhouette and blends from intact stone to small chipped facets. It applies to each shelf and both sides of a fault. |
| Weathering | `joint_depth` (0–0.16, default 0) indents the crown and face while keeping the block joined. `moss` (0–1, default 0) raises a patchy cushion along shelves and upper faces. Leaf clusters share the rock surface and drop out at distance. |
| `palm` | `height`, `radius`, lateral tip offset `lean` and mid-trunk offset `bow` in metres. Optional `bark_relief` (0–1.5) adjusts the raised leaf bases. `root_span` (0.06–2 m) controls root reach and defaults to 4.3 trunk radii. |
| Bark | `fibres` (0–1, default 0) controls longitudinal grain on trunk and roots and the proportion of loose strands at leaf bases. These strands share the trunk batch. |
| Crown | `fronds` (5–28), `span` in metres and relative `droop` (0–0.8) control the crown. `leaflet_span` (0.4–1.8, default 1) scales each side of a frond across its central stem. |
| `shell` | `width`, `length` and `height` in metres scale the rays of the scallop. |
| `log` | The deadwood recipe uses `height` for axial length and `radius` for trunk thickness. Fallen branches reuse the same bark mesh with scaled transforms and use trunk detail cuts. |
| `reed` | The fan blade controls set leaf form. Variant zero adds a stalk with a feathered panicle. |
| `meadow`, `fan` | Meadow spreads the roots and bends individual blades. Fan arches leaves from a common base. Both use `height`, leaf `width` and outward `arch` in metres. Recipe-level `blades` sets leaf count. Optional `droop` (0–1) lowers the tips. `blooms` (0–4) adds daisies to variant zero. `bloom_size` (0.05–0.30) sets nominal flower radius as a fraction of tuft height. |

Change `data/environment.json#beach_seed` for a new layout. To rebuild the eight templates, run Blender with `--background --factory-startup --python assets/models/make_beach.py`. Save manual edits first. The script generates an editable source blend, runtime JSON and two linear textures. The red and green channels encode tangent-space normal X and Y. Blue stores cavity or fibre brightness. The rock master has 196,608 triangles. Each runtime block shares its six UV charts at 2,352, 1,200 and 588 triangles, plus moss sprigs in the first two levels. The rock atlas stores intact stone above chipped stone in Godot texture coordinates. The per-vertex `chips` array stores the cut depth and `UV2.x` carries the recipe's blend weight. The game reads the JSON and both textures. The `fibres` mesh packs equal-size strips in a deterministic order, so selecting a prefix changes density without rerolling the crown. The `leaf` channel stores length, width and a brightness multiplier per vertex. A zero multiplier identifies the central stem. Keep the chart grid and winding in sync with `shore_rock.gd`.

## 5. How to verify

`./verify.ps1 procedural_props beach_props island_playground material_wetness`

For rendered tint, darkening and wetness, use `godot --path . --script res://tools/probe_props.gd -- <fresh_label>`.

Run `godot --path . --script res://tools/probe_prop_visibility.gd` with Forward+ to estimate LOD0 triangle counts by camera. The probe disables the controller in its own scene and compares batch bounds, individual bounds and a conservative estimate including casters and reflections. For automatic selection, capture the unmodified inspection scene with `tools/round.py`. Move out and back at `shore_side`, checking the mirror, shadows, grass tint and flower visibility on re-entry. See the [rounds and measured costs](../design/iterations/2026-12-13-prop-lod.md).

## 6. Known traps

- Headless MultiMesh instance getters return dummy data. Inspect prepared arrays in headless and shader effects in Forward+.
- A visible MultiMesh may submit all its instances, including those outside the camera's frustum.
- Native mesh LOD applies to the whole MultiMesh. For triangle counts, cross-check the selected index count against the instance count. See the [PCG LOD study](../design/iterations/2026-12-12-pcg-lod.md) for the Forward+ counter discrepancy.
- Beach scatter requires `wind_palm`, `terrace`, `fault`, `boulder` and `sedge`. A missing role stops scatter before terrain sampling. Generic recipe tables can still contain a subset.
- `BeachParts.decode_parts` returns the first invalid export field or an empty string on success. Rebuild a broken export from the Blender scripts. Integer indices must reference existing vertices and form complete triangles. Both blade and frond require one `leaf` record per vertex.
