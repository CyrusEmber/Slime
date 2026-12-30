---
owner_files:
  - scripts/environment/surface_contacts.gd
  - scripts/environment/surface_impacts.gd
  - scripts/gen/road_cut.gd
  - scripts/gen/props.gd
  - scripts/gen/islet.gd
  - scripts/gen/island_collision.gd
  - scripts/gen/sand_contact.gd
  - scripts/gen/world_load.gd
  - scripts/gen/load_times.gd
  - scripts/gen/capital_recipe.gd
  - scripts/gen/model_stream.gd
  - scripts/gen/model_read.gd
  - tests/test_model_stream.gd
  - scripts/gen/world_cache.gd
  - scripts/gen/island_course.gd
  - scripts/entry/island_playground.gd
  - scripts/environment/islet_graybox.gd
  - scripts/environment/beach_parts.gd
  - scripts/environment/beach_patch.gd
  - scripts/environment/island_props.gd
  - scripts/environment/terrain_surface.gd
  - scripts/environment/world_surface.gd
  - scripts/environment/island_understory.gd
  - scripts/environment/vegetation_contact.gd
  - scripts/environment/palm_fall.gd
  - scripts/environment/vegetation_fire.gd
  - scripts/environment/fire_surface_mesh.gd
  - scripts/environment/flame_sites.gd
  - assets/shaders/environment/plant_surface.gdshaderinc
  - scripts/environment/ground_scorch.gd
  - assets/shaders/environment/vegetation_fire.gdshader
  - assets/shaders/environment/fire_surface.gdshader
  - scripts/environment/islet_assets.gd
  - scripts/gen/terrace_wall.gd
  - scripts/environment/islet_seabed.gd
  - assets/shaders/environment/shore_rock.gdshader
  - assets/shaders/environment/islet_grass.gdshader
  - assets/shaders/environment/islet_sand.gdshader
  - data/environment/environment.tres
---

# Islet environment (terrain, scenery and contacts)

[大陆勘测和路线](mainland.md) · [聚落与王城](kingdom.md) · [水体](water.md) · [道具与 LOD](procedural-props.md) · [加载设计](../design/world/loading.md)

[islet.gd](../../scripts/gen/islet.gd) 读取 [environment.tres](../../data/environment/environment.tres) 与 [render.tres](../../data/environment/render.tres)。地形网格、碰撞、`height_at` 和水深查询共享海岸剖面。先生成世界，再绑定渲染设置。

## 生成与缓存

- [Survival entry](../design/world/loading.md) waits for slot selection. The scheduler overlaps valley preparation with course setup and batches main-thread submissions in landing order. Distant verge sampling and grass batches wait for approach. Static landmark batches publish on approach or camera visibility. Colliders, animated parts and interactive nodes remain live. Direct editor and automated scene loads retain eager construction.
- The full-size playable capital caches building geometry, local room dimensions and openings, local placements, furniture, tree instances, occlusion, collision inputs and joint recipes before partitioning. Bump `capital_recipe.gd` revision when generation rules or the stored layout change. Rebuild malformed house records before attaching rooms. Keep open shells unregistered. The separate `capital-trees` cache keys final root positions and skipped sites by the same inputs, the mainland tree configuration and `PLANTING_REVISION`. Bump that revision for tree mesh or clearance rule changes. Validate both districts before replaying tree and planter moves. The separate district batch and box/shaft caches use `kingdom_cache.gd` revision for partition or collision changes. Recreate the carved sign from seed and bind fresh runtime materials, residents and joints in original instance order.
- After survey, `valley_work.gd` prepares terrain arrays and site recipes alongside capital generation. Standard valleys also prepare canopy and understory placements. Mainland canopy checks depend on final crown meshes. Distant buildings and furniture become meshes on approach or visibility. The main thread creates deck colliders from value records. Keep gameplay and weather data available before presentation.
- Use `tools/check_world_load.gd` in separate processes with the same scratch directory and modes `cold`, `warm`, `repair`, `settlement` in sequence. Truncate only the scratch bed cache before repair. The repaired slot seeds the mill landing. The headless world-load test checks recipe corruption independently.
- The playable island uses the same western stretch, coves and offshore depth profile for the sand mesh and `height_at(x, z)`. Beyond the shallows, the shelf descends to `bed_floor()` before the mesh ends. Update the bed cache revision in `scripts/gen/water_load.gd` when changing these equations. Check shoreline sampling and traversal with `./verify.ps1 procedural_props water_load_job capital_island`.

[无头批次](../ai/windows.md#gameplay-integration)可复用相同输入的岛屿几何、遮挡、碰撞和印礁前的床面。床面还须匹配整平地形。村落配方每场景消费一次。正常游玩和读档不依赖批次缓存。

## Island playground

From the [default start](scenes.md#entries-and-presets), cross the southern bridge and follow the village wall east to the guarded entrance. The den and kiln are south of the village.

## POI regions in F5 and F6

| 操作 | 影响范围 |
|---|---|
| F7 往返编辑与试玩 | 试玩沿用未保存布局。返回保留选区、中心和缩放，视角仅在当前会话保留。只有 `play_test` 可切世界或在连通选区就地试玩。 |
| 区域重抽、锁定与重画 | 改区域种子不移动地形或背景散布。锁定保留抽选结果，仍须满足排除和净空条件。 |
| 保存和载入 | 两入口默认读 [mainland.tres](../../data/world/mainland.tres)。草稿只在显式保存时写入 `user://poi_regions.json`。编辑中重启会丢弃未保存修改，试玩中重启保留布局和入口。 |

- Fixed regions request one chosen template. Chance regions draw once per region. Weighted regions first test existence, then choose A or B with the specified share. Invalid footprints report a conflict without another draw.
- Gradient regions thin natural clusters from full density at the centre to the chosen edge density. Natural placements sample dry land. The village and walled town use a fixed stilt deck with a southern landing, centred in the ellipse. Leave about 27 × 24 m for either template.
- Exclusions cut selected regional content. 全部 also masks original island prop instances in the preview. Building decks clear surrounding decoration before LOD filtering.

Run `./verify.ps1 poi_regions island_playground outpost` to check seed isolation, masks, preview controls and the two entry paths.

首个生成的村镇承载共鸣任务。没有村镇时省略任务。出生台保留通行空间。地形种子和通路刷新见[大陆勘测](mainland.md#seeds-terrain-and-routes)。

## Collision bounds

Keep collision independent of render batches. Rocks and logs retain individual proxies. The city groups small intact pieces by 4 m local cells in three dimensions. Larger pieces, stair flights and ramps each keep their own shape under the original body. Continuous terrain stays intact to avoid internal contact edges. Preserve triangle winding, backface settings and body groups.

In debug runs [CollisionBounds](../../scripts/core/collision_bounds.gd) checks each new CollisionShape3D after setup. Verbose output lists extents of at least 8 m. A warning identifies a large concave mesh when triangle bounds cover at most half of an 8 × 8 grid on its largest projection. A second warning identifies three large concave shapes of at least 128 triangles each with a common soft contact region. These are screening thresholds. Inspect the reported paths and profile the location before splitting geometry. The checks do not track subsequent movement or resize objects.

Run `./verify.ps1 collision_bounds kingdom_stairs kingdom_depths` to check exact triangle preservation, generated bounds and traversal. The diagnostic test intentionally creates a separated pair and three overlapping sheets before checking the playable island.

The original continuous SandPoint mesh keeps one nearest-triangle result per particle. Large cages share these searches among the existing Jolt workers. Use the hidden GPU runner with [profile_valley](../../tools/profile_valley.gd) and `-- --chia` to compare three near-shore views in real time. The [contact replay](../../engine/README.md) includes floating and ground support. It requires the current project engine.

## Island scenery

Both entries use the same coastal scatter. Dry palm stands grow staggered neighbours, low shore points extend the reef into layered rock ledges, and higher stretches collect curved bands of pebbles and shells. The local slope sets the seaward direction. The smaller objects follow the rendered sand facets. Each group has a separate seed stream so changing its density preserves the other anchors.

Around the inland lake, reeds follow intermittent shallow banks, shrubs border the grass patches and fallen trunks rest beside field stones on gentle ground. Fungi cluster on either side of a log. All four use the sand mesh for placement and leave the terrace and its approaches clear. Reeds share land grass contact behaviour. Fallen wood has fixed collision in survival. The fruitless shrubs and miniature fungi are scenery and do not add harvest sites.

In [survival](inventory.md#island-survival), the island validates the catalog and builds the [PCG recipes](procedural-props.md#beach-recipes) directly. Open the GM panel with F3 for forms, anchor crawling, weather, HUD visibility and restart. Choose [Audio](../../assets/audio/README.md) to audition and replace sounds or adjust volume and pitch during play. Use [Water](water.md#ocean-regions) to travel, drive the boat and choose the global water preset. Click Restart twice to confirm.

The survival generator uses `beach_seed` for the terrain props and a separate random stream per habitat for ground cover. It scales coastal anchors around the island origin, reserves the outpost deck and ramp footprints and builds contacts from the same placed rock and trunk meshes at LOD2. The [harvest meshes](procedural-props.md#survival-demo-source-meshes) switch by projected height. Changing render detail leaves the collision proxies unchanged. Verify with `./verify.ps1 island_playground slime_cargo survival_transactions phase_three_loop homestead`.

## Vegetation contact

The first rainy tick wets the exposed group before fire spreads. Continued rain advances one shared six-second deadline. Water touches can extend individual deadlines, including under cover. Changing shelter preserves each former member's remaining protection. The next due deadline triggers expiry work. Prop visibility uses the shadow-casting directional light and ignores the armour fill.

In survival, `SurvivalLandscape` registers land tufts, sedges and palms from the existing placements. Grass uses the height and arch of its recipe. A palm shares one state across roots, trunk and crown. The late family contact pass resolves local rain before sampling the current body, ignition, spread and heat. Water attacks use the same segments clipped by their first solid hit. One rainy step wets every exposed living placement and the full sheen develops within 0.6 s. Each plant dries 6 s after its own last rain or Water contact. Covered grass can dry in a storm. Surface inspection alone has no effect on combustion.

Dry, densely overlapping grass within 0.6 m of a contact lights as one patch. Each link must be clear of solids. Flames grow over 0.8 s and spread to touching plants at 1 s intervals. A palm burns from the first contact through its roots, three trunk sections and crown, taking 0.45 s per section. Only sections reached by the fire can cause injury or spread flames. Water on any section extinguishes the entire palm.

`BeachParts` records the vertex range of each part in its full-detail mesh. `FlameSites` samples blades, roots, bark and individual leaflets once per variant. Each fire volume follows its vertex under the same wind displacement as the plant. A tongue grows from one foot, forks into two tips and fades before the next birth. Reordering a batch preserves the cycle.

At island construction, each distinct full-detail tuft or palm crown gets one cached `FireSurfaceMesh`. The grass surface follows the midribs of three sampled blades from root to tip, including downturned tips. The palm surface wraps the curved trunk and folds a separate strip over each frond. Placement groups sharing the same source mesh reuse the surface. The cache belongs to the landscape and expires with it. Each active variant draws one MultiMesh with per-plant transforms, ignition times, lifetimes and first contact zones. Repacking after a splash preserves the other plants' clocks.

The volume batch keeps one tongue on the middle sampled blade of each tuft. Palms keep three tips at the roots, one on each stem section and one per frond. Tips and surfaces sample the same moving field and follow the wind response of the supporting plant. On palms the visible front advances outwards from the crown joint without changing contact or spread timing. During the last 1.8 s the fire retreats with the cut edge of each frond. Run `tools/capture.py --fixed-fps 60 --script res://tools/probe_palm_fire.gd` for the single-palm replay.

The terrain material reads one mask for the island. Each mark fades over 8 s after its fire stops, independently of the surviving wet grass or spent stubble. The mask has no gameplay effect.

At 6 s a spent palm stops spreading fire. `PalmFall` picks a direction from its lean and samples the ground under the three trunk sections. The trunk tips for 1.05 s and settles for another 0.18 s, even off camera. Each palm has its own shape on `PropCollision`. It is disabled during the fall and restored at the resting pose. Extinguishing before burnout preserves the standing tree. Check both outcomes and walk past the old trunk position in F5.

Run `./verify.ps1 vegetation_contact fire_damage water_combat beach_props`. In F5 walk through dry vegetation as Fire and return as Water. Check that clusters light in succession, wet grass blocks fire and turning the camera preserves the patch. After the ground clears, spent grass should still be short and charred. See [草木遇到水和火](../design/world/pcg.md#草木遇到水和火).

## Shore physics fixture

Only automated tests instantiate `tests/shore_fixture.gd`. These controls exercise the original meshes and colliders in that fixture.

| Key | Action |
|---|---|
| T | Switch between sunset and rain in place |
| 1 / 2 | Return to shore / drop the slime over water |
| 3 / 4 | Drop the log end-first / broadside at the same water station and lowest-point clearance |
| 5 | Launch a horizontal log across the water to show its wake |
| 6 | Cycle the slime through default, light, dense and sinking density ratios |
| 7 | Cycle follow, water test, shoreline and underwater cameras |
| E / Q | Swallow the nearest reachable ball / spit in the look direction |
| 8 | Repeat the same dry drop with the current cargo |
| 9 | Start the west terrace route or return to its den with inventory intact |
| F1 | Toggle the controls |

## West terrace

The `island_cycle` test uses 9 in the shore fixture to exercise [forms](forms.md) and [inventory](inventory.md). This clears the test balls.

西台地的 `island_cycle` 检查水形态穿缝取黏土、返回烧制并收取外壳。换形后覆盖破墙、沉浮、隧道和跨台阶。试验入口会清理测试球，回巢不恢复能量。

The main island doubles the original 7.3 by 5.5 m base radii before applying the western extension. The den stays fixed. The central lake shares the terrain mesh, collision and water bed. Its radii are 3.65 and 2.75 m and its central depth is 1.35 m at sea level. Use F3 > Water > Overview > Lake > Go to reach the bank. The isolated shore trials keep their original scale and terrain.

The west stretch, terrace origin and drop height live in `data/environment/environment.tres#west`. Run `./verify.ps1 island_cycle island_playground` for both sets of controls.

The station location, drop heights and density choices are in `data/environment/environment.tres#playground`. Use `python tests/run.py island_playground` to verify the entry and controls.

## 3. Invariants

- The terrain mesh provides vertex normals. The sand shader blends in 18% of the face normal to soften the generated rings under grazing light. Rock facets keep their own weight.
- Vertex colour computed only from height and slope; transitions are 0.10–0.15 m `smoothstep`, never noise.
- Wet-sand band survives with water disabled (it is painted by height, not by the water plane).
- On the full island, outer beach elevations within 0.19 m of sea level are halved before terrace blending. The original profile returns smoothly by 0.54 m. Mesh, collision and depth probes share this grade. The [ocean swash](water.md) darkens recently wetted sand over the base band.
- Sand and beach stone orient the derivative face normal toward the mesh normal before blending in view space. Sand uses the geometric slope for deposits even when facet shading is softened. The sand reflectance adjustment fades out toward the seabed and turf.
- Palette hue-group count is fixed; colour variation only via lightness/saturation ramps.

## 4. Tunables (data/environment/environment.tres)

| Key group | Controls | Metric affected |
|---|---|---|
| `sand_facet` | flat-shading strength on the sand | `edge_density` |
| `palm_xz`, `player_spawn_xz` | palm trunk and slime spawn position | — |
| `grass_patches` | clump centre, radii | `green_share`, `primitives` |
| `flower_groups_xz` | flower cluster centres | `green_share` |
| `land_stones_xz` | land stone positions | `edge_density` |
| `water` | [water settings](water.md#water-settings) | `blue_share`, `water_depth_span`, `foam_contrast` |

## 5. How to verify

```
python tools/round.py <label> <baseline> islet_overview grass_detail reef
./verify.ps1
```

Pass line: all `docs/contract.md` metrics in range, `SUMMARY n/n`, `DOC_DRIFT none`.

## 6. Known traps

- Smooth interpolated heightfield (old `terrain_field.gd` 320×320) gives guaranteed mush — flat faces are the point.
- Continuous 45k-instance sward reads as turf; the reference grows in clumps.
- `terrain_blend.gdshader` noise mixing breaks palette discipline — height bands only.
