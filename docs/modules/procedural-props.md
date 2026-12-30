---
owner_files:
  - data/props/furniture.tres
  - assets/models/make_furniture.py
  - assets/models/furniture_parts.json
  - scripts/environment/furniture_parts.gd
  - scripts/environment/furniture.gd
  - tests/test_furniture.gd
  - data/props/props.tres
  - data/props/beach_props.tres
  - data/props/mainland_trees.tres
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
  - assets/models/demo_high/plant_oil_fruit.res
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
  - assets/models/harvest/plant_oil_fruit.res
  - assets/models/harvest/plant_fungi.res
  - scripts/environment/harvest_model.gd
  - tools/bake_harvest.gd
  - tools/bake_oil_plant.gd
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
  - scripts/environment/canopy_tiers.gd
  - scripts/environment/field_oak_study.gd
  - scripts/environment/mesh_batch.gd
  - tests/test_procedural_props.gd
  - tools/probe_props.gd
  - tools/probe_prop_visibility.gd
---

# Procedural props

按配方生成可复用的网格变体，再按区域合批。查[家具](#furniture)、[树木](#mainland-trees)、[岛屿分级](#pcg-island-lod)、[采集物预览](#harvest-lod-preview)或[沙滩配方](#beach-recipes)。

- Follow the [procedural modeling guide](../design/world/procedural-models.md) for a recipe walkthrough, Blender rebuild and Godot import.
- `scripts/environment/island_props.gd` combines `data/props/props.tres` and `data/props/beach_props.tres` for the PCG island. `scripts/environment/prop_recipes.gd` requires an explicit `shape` for every recipe. `get_parts` returns the cached meshes and material ids selected by the placement seed.
- `scripts/environment/mesh_batch.gd` groups placements with `asset`, `seed`, `transform` and optional `tint`, `custom_data` and `lod_group`. The caller attaches batches by region. Dry tufts from the meadow and strandline share batches after sampling. Submerged tufts stay separate. For seabed rocks, `lod_group = "shelf"` lets large shelves and small debris select different levels while sharing variant meshes.
- The [PCG beach patch](../design/world/pcg.md) replaces the inspection palm and scatters two outcrops and a shoreline boulder around the existing palm anchor. The local height gradient sets the bank direction. Sedge grows around each outcrop’s transformed mesh bounds. Rebuilding bakes a 256×256 local contact mask from the placements for the sand shader. The inspection patch is visual only. The [survival demo](islet-environment.md#island-playground) uses the same recipes with static collision for trunks and rocks. Shore trials keep their original palm and collider.
- Compare the [recipe views](../design/world/procedural-models.md#先试一次) with the [asset sheet](../../ref/environment/island-beach/02-beach-props.png). Keys 1–4 and recipe reload apply only to the non-playable preview.

## Furniture

庭院单独加载 [furniture.tres](../../data/props/furniture.tres)，独立 `PropRecipes` 池跳过沙滩模板。`FurnitureParts` 每个变体建一个索引网格。配方提供米制包围尺寸、类型和材质。桌、工作台和柜台用 2–8 块板，厚 0.05–0.14 m，第二变体多一块。0.63 m 桌腿用车削模板，其余用直料。碗沿用 Blender 尺寸。

`Furniture.place` 接收中心与刚性基底，原点在地面，正面朝 −X。按选中网格边界预留空间，用局部 XZ 支撑面和顶部 Y 附着物件。摆放、`Furniture.contacts` 静态三角碰撞与 `MeshBatch` 共用资源 ID、种子和变换。家具私有材质库用米制 UV 和顶点透明度控制木纹，其他天气材质仍用投影。导出、UV、碰撞与房间试验见[家具制作与验收](../design/world/procedural-models.md#家具制作与验收)。

## Mainland trees

[mainland_trees.tres](../../data/props/mainland_trees.tres) 的 `shape` 控制结构、亮度与叶片覆盖。松树 `branches` 指轮生层数，`taper`、`droop`、`spray_spread`、`needle_aspect` 分别调收尖、下垂、横展和针叶宽长比。

- 净空检查前，湿岸橡树换成朝附近最低岸倾斜的 `willow`，海岸松换成沿局部 +X 生长、按海缘梯度朝内陆的 `shore_pine`。在河湾和海岸侧面查轮廓。
- 柳叶 UV2.y 取 2/3 选择两张 `willow_sprays`，顶点透明度控制垂枝摆动。`BeachParts.TIMBER` 控制树皮、干基与根部比例。树皮 UV2.x 的 4–8 依次对应橡、松、海岸松、柳、柏，UV2.y 存段长。成熟橡树单独扫掠树根。
- [树冠卡片](../../scripts/environment/tree_cards.gd)三档共用种子布局，按局部高度降序提交，保持顶点顺序与采样，松树保留每层。树干和树冠一起切换。菌类用最终姿态的 `placement_bounds`，建筑净空含枝叶，只有木质部分碰撞。网格与分区键缓存随摆放存活，绘制节点单独回收。

### Preview and verify

Use the same round name and camera target for both captures. Replace `pine` with `oak` or `cypress` as needed.

```powershell
$round = "$(Get-Date -Format yyyyMMdd-HHmmss)-pine"
./tools/review-vegetation.ps1 pine $round 1
# Edit the tree, then capture the same views.
./tools/review-vegetation.ps1 pine $round 2
./verify.ps1 procedural_props forest_selection pcg_vegetation valley_play
```

Compare the 4K stills and distance sweep on the temporary board. For grove or settlement changes, also run `./verify.ps1 valley_editor valley_settlements`.

### Geometry and collision

The offline source counts include wood and crown. The last column counts only runtime canopy cards at each local detail level. Distant forest prototypes are separate.

| Variant | Source wood triangles | Source crown triangles | Source total | Runtime crown triangles (near / middle / far) |
|---|---:|---:|---:|---:|
| Oak (0, 2) | 11,796 | 2,268 | 14,064 | 3,336 / 834 / 210 |
| Mature oak (1) | 5,224 | 4,704 | 9,928 | 3,336 / 834 / 210 |
| Pine (3 variants) | 7,422 | 2,124 | 9,546 | 1,920 / 480 / 120 |
| Shore pine (3 variants) | 7,422 | 1,836 | 9,258 | 1,920 / 480 / 120 |
| Willow (3 variants) | 12,282 | 1,540 | 13,822 | 3,740 / 936 / 234 |
| Cypress (2 variants) | 7,422 | 11,076 | 18,498 | 1,080 / 270 / 68 |

The mature oak uses one upright capsule at the trunk base. Other variants use coarse wood meshes split into 2.5 m vertical sections by triangle center.

Cards use `UV2.x = 4`. The tile selector `UV2.y` uses 6/7 for cypress and 8/9 for pine. `CUSTOM0` stores local center and width. The same cards face the camera for leaves and the light for shadows.

### Mature oak

`adult_variant` selects the zero-based [mature oak](../../scripts/environment/oak_parts.gd) variant. `adult_crown` chooses `sprays` (default) or `lobes` (closed volumes with leaf fans). Keep the source tree within 10,000 triangles and scale the trunk capsule and offset together.

Rebuild only when the [source design](../../ref/environment/creek-sunset/field-oak-design.png) or templates change. Use a fresh draft path for each command.

```powershell
blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P assets/models/make_field_oak.py -- "path/to/new-draft.blend"
blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P assets/models/make_oak_lobes.py -- "path/to/new-lobes.blend"
```

Import [color](../../assets/textures/oak_sprays.png) as sRGB and [detail](../../assets/textures/oak_leaf_detail.png) as linear RGBA with mipmaps. Preserve all four channels. See the [foliage shader](../../assets/shaders/environment/tree_foliage.gdshader), [card reference](https://github.com/riverfjs/stylized-tree/tree/2f5241611d8ac9c47ea049581821300dcd576c54) (also informed by Dylearn) and [credits and licenses](../../assets/models/oak_lobes_NOTICES.txt).

## Survival demo source meshes

Survival and inspection rocks share the three PCG grids and the baked normal and cavity atlas `assets/textures/shore_relief.png`. The nearest grid uses 2,352 triangles per block plus moss, with a 10,000-triangle budget per complete rock variant. The survival scene leaves the eight full sculpts on disk. Harvest plants use their full source meshes up close and the three lower meshes from the harvest library at distance.

1. Run `blender --factory-startup -b --python-exit-code 1 -P assets/models/export_demo_high.py` from the repository root. It reads `source/harvest.blend` and the welded 196,608-triangle master in `source/beach_parts.blend`. It checks the full plant and shell templates against the recipe library. Intermediates go to `screenshots/harvest/demo_high/`.
2. Run the Godot console with `--headless --path . --script res://tools/bake_demo_high.gd`. This writes four plant resources and eight rock variants to `assets/models/demo_high/`. Repeat the bake after changing rock recipes or seeds. Re-export after changing source geometry.
3. Run `./verify.ps1 survival_catalog survival_transactions` and press F5 in the editor opened by `run-slime.bat`. Check actual mesh resources at spawn and beside each crop. The catalog passes four levels to `setup_model`. The original anchors and hidden berry socket meshes stay fixed across all cuts.

## Survival vegetation

The [survival landscape](islet-environment.md#vegetation-contact) binds each original transform to its batch and index before visibility packing. The foliage and bark shaders preserve `INSTANCE_CUSTOM.x` for pigment. The Y channel carries dry (0), wet (1), burning (2) or charred (3). Z is 1 for short grass and the negated first contact index for palms (root 0, trunk 1–3, crown 4). During ignition W tracks flame progress in grass growth intervals or palm sections. On palms W advances from 5 to 6 as the leaves burn back to the mesh variant’s local `crown_joint`. Spent grass shrinks to stubble. Spent palms lose their crown and fall.

`Batch.set_custom` updates the original value and its fixed MultiMesh slot. `PropLod.move_instance` writes the falling pose to that slot and Godot updates the batch bounds. The original planting point remains the key for contact and ground scorch. The log uses the trunk’s LOD2 collision shape at its resting pose.

## PCG island LOD

| 对象 | 分级约束 |
|---|---|
| 检查岛 | 岩石、棕榈部件、草和花各三档。`mesh` 是完整网格，`levels` 由近到远。种子、根、叶片布局、摆放和碰撞不变。Blender 导出简化枝叶与树干索引。岩石三档共用 UV 图块，复制引用顶点时保留接缝、法线、切线、颜色和两套 UV。 |
| 游玩草地 | `grass_indices.gd` 在原顶点流上按完整草叶生成两套短索引，每视图选择。保留叶序、属性、风动边界、接触槽与对应光空间轮廓。范围错误、布局不支持或 `SLIME_GRASS_INDEX=0` 时用完整网格。 |
| 单档 | 贝壳、灌木、菇群按格剔除。装饰植物用烘焙采集库第二档，无果实与采集逻辑。内陆接触阴影独用 256 × 256 遮罩，保持沙滩纹素密度。 |

`MeshBatch.PropCells` 按海岸 12 m 网格分组。加载线程以网格原点和有序坐标缓存槽位，材质、变换、颜色和自定义数据取当前配方。排除区编辑只重建受影响槽位，移动静态物件后须重建。

相机、反射和阴影分别剔除整格。草地、岸边碎石与贝壳、内陆地被、枯木、水下嫩芽和海床碎片按主视图剔除并接收阴影，生存关卡覆盖所有短草。棕榈、礁台和海床台地保留投影。

`prop_lod.gd` 只处理多档格。配方按几何类型或棕榈部件给出 `lod_role`。取格内最大尺寸与中心包围框最近深度，近侧预留半个物件尺寸以涵盖画外投影。双向 9% 滞回避免反复切换。两岸棕榈分别选档，沿岸和内陆草地同理。

| Part | LOD0 / LOD1 | LOD1 / LOD2 |
|---|---:|---:|
| Grass and flowers | 21.5% | 8% |
| Shore rock | 32.5% | 13.5% |
| Palm trunk and roots | 38.5% | 14.5% |
| Palm crown | 48.5% | 19.5% |

## Harvest LOD preview

Rebuild with `blender --factory-startup -b --python-exit-code 1 -P assets/models/make_harvest_lods.py`, then run the Godot console executable with `--path . --script res://tools/bake_harvest.gd`. Blender checks geometry, attachments and budgets before writing `production/models/harvest/harvest_lods.blend` and the intermediate `screenshots/harvest/lod/harvest_lods.json`. The bake writes four compressed resources in `assets/models/harvest/`. The standalone preview loads species on first use. Live instances share meshes. The source high-poly file stays untouched. In Blender enable one LOD collection at a time for viewport and render.

Create a fresh `harvest_lod.gd` node and call `setup(id)` once with `plant_berry_bush`, `plant_wheat`, `plant_chia`, `plant_oil_fruit` or `plant_fungi`. Individual `items` retain their transforms and visibility when their meshes change. All parts switch together at projected heights of 28%, 11.5% and 4.2% of viewport height, with a relative 9% margin in each direction.

Rebuild the oil plant separately with `python -B tools/capture.py --headless --script res://tools/bake_oil_plant.gd`. The open gold flowers belong to the canopy. The two collectible fruits keep the existing ground anchors.

The shader `harvest.gdshader` uses linear vertex RGB for pigment and the alpha byte for the Blender surface index. Keep entries 0–7 in sync with `SURFACES` and `make_harvest.palette()`. Entries 8–11 come from `export_pickups.py` for the [survival pickups](inventory.md#high-poly-pickup-preview). Object-space grain approximates the source color variation and bump at each material's scale. Check the Blender render against the in-engine high mesh before comparing LODs. A shared shader can drop the same detail from both meshes.

Run `./verify.ps1 harvest_lod` to check the exported meshes and both camera projections. For the four-row comparison run the console Godot executable with `--path . --script res://tests/test_harvest_lod.gd -- capture` in Forward+. The image goes to `screenshots/harvest/lod/godot.png`. Each row forces one level at the same size, from LOD0 to LOD3. These measurements cover the isolated viewport only.

Run Forward+ with `--path . --script res://tests/test_harvest_lod.gd -- transitions` to capture `switch.png` and `switch_side.png`. Approach each boundary from both directions. Each of the 24 comparisons checks the selected levels, silhouette overlap and foreground color error against `SWITCH_LIMITS`. These per-species limits guard the existing 720p views against regressions. Inspect the wheat awns at the last transition by eye. The `fidelity` option includes these checks.

LOD0 should look essentially identical to the source at the closest interaction distance. Append `-- reference` to the Blender command above to export a comparison mesh from `source/harvest.blend`. Run Godot Forward+ with `--path . --script res://tests/test_harvest_lod.gd -- fidelity` separately from the headless suite. Inspect `engine.png` and `engine_side.png` under `screenshots/harvest/lod/` at native size. Each pair shows the source on the left and LOD0 on the right. For these two views at 1280 × 720, each plant needs silhouette IoU ≥ 97% and mean absolute RGB error ≤ 10/255 over the foreground union. Also check leaf edges, veins, awns, fruit ridges, florets and gills by eye. Repeat at the actual interaction camera with final materials when integrating these assets.

The 720p side view also checks three interior patches on the chia leaf, mushroom cap and stem. Mean absolute luminance difference between horizontal neighbors must reach 5.5/255 on both meshes and stay within 30% of the high mesh. This catches a flat material shared by both sides. The limits are specific to these crops and light settings. Inspect the crops again if the view changes. Noise alone can raise contrast, so confirm the shape and direction of the details visually.

## Invariants

- Geometry seeds depend on recipe id, recipe seed and variant index. Placement scans reuse the same variant meshes within one build.
- In LOD0 `part_ranges`, `blade` counts only leaves. The reed stem and seed head use `reed_plume` even though they reuse the blade template. Fire follows up to three distinct leaves per tuft. Only the folded surface and volume tips survive sampling.
- Within a region, one batch per populated combination of mesh part, material and `lod_group`. Trunk and crown share the placement transform. Physics and collision belong to the placement caller.

## Tunables

| Key | Units | Affected output |
|---|---|---|
| `seed`, `variant_count` | Integer seed and 1–16 variants | Distinct, repeatable geometry |
| `blades` | 1–64 per grass tuft | Grass density and primitives |
| Grass `INSTANCE_CUSTOM.x` | 0–1 | Up to 15% albedo scale reduction before lighting |

## Beach recipes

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

修改 `data/environment/environment.tres#beach_seed` 更换布局。先保存手工修改，再用 Blender `--background --factory-startup --python assets/models/make_beach.py` 重建八个模板。输出可编辑 blend、运行时 JSON 与两张线性纹理。RG 存切线空间法线 XY，B 存凹陷或纤维亮度。

- 岩石母版 196,608 三角形。三档共六个 UV 图块，分别 2,352、1,200、588 三角形，前两档另有苔藓。Godot 图集上方完整、下方破损。`chips` 存切深，`UV2.x` 存配方混合权重。网格和绕序与 `shore_rock.gd` 同步。
- `fibres` 的等长条带顺序固定，取前缀调密度不会重排树冠。`leaf` 逐顶点存长、宽和亮度乘数，零乘数表示中茎。

## How to verify

`./verify.ps1 procedural_props beach_props island_playground material_wetness`

For rendered tint, darkening and wetness, use `godot --path . --script res://tools/probe_props.gd -- <fresh_label>`.

Run `godot --path . --script res://tools/probe_prop_visibility.gd` with Forward+ to estimate LOD0 triangle counts by camera. The probe disables the controller in its own scene and compares cell bounds with individual bounds in the main view. For automatic selection, capture the unmodified inspection scene with `tools/round.py`. Move out and back at `shore_side`, checking the mirror, shadows, grass tint and flower visibility on re-entry. See the [rounds and measured costs](../design/iterations/2026-12-13-prop-lod.md).

## Known traps

- Headless MultiMesh instance getters return dummy data. Inspect prepared arrays in headless and shader effects in Forward+.
- A visible MultiMesh may submit all its instances, including those outside the camera's frustum.
- Native mesh LOD applies to the whole MultiMesh. For triangle counts, cross-check the selected index count against the instance count. See the [PCG LOD study](../design/iterations/2026-12-12-pcg-lod.md) for the Forward+ counter discrepancy.
- Beach scatter requires `wind_palm`, `terrace`, `fault`, `boulder` and `sedge`. A missing role stops scatter before terrain sampling. Generic recipe tables can still contain a subset.
- `BeachParts.decode_parts` returns the first invalid export field or an empty string on success. Rebuild a broken export from the Blender scripts. Integer indices must reference existing vertices and form complete triangles. Both blade and frond require one `leaf` record per vertex.
