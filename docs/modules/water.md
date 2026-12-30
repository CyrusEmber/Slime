---
owner_files:
  - scripts/gen/water_load.gd
  - scripts/environment/water_settings.gd
  - scripts/environment/driftwood.gd
  - scripts/environment/rigid_water_body.gd
  - assets/shaders/environment/water_clip.gdshaderinc
  - scripts/environment/crest_data.gd
  - scripts/environment/crest_simulation.gd
  - scripts/environment/reef_bed.gd
  - scripts/environment/rock_spray.gd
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
  - assets/shaders/environment/crest_cascade.gdshaderinc
  - assets/shaders/environment/crest_visibility.gdshader
  - scripts/ui/water_panel_layout.gd
  - scripts/debug/crest_panel.gd
  - assets/shaders/environment/water_common.gdshaderinc
---

# Water, reflections and ripples

| Scope | Entry and evidence |
|---|---|
| Playable island | [Crest 5.10 defaults](#dx12-island-preview) and [player interaction](#island-contact-waves). See the [current scope](../../openspec/changes/adapt-crest-for-slime/proposal.md). |
| Package fidelity | [Ocean regions](#ocean-regions) and [data provider](#crest-data-provider). Imported samples are for comparison. |
| Physics fixtures | Headless tests use a flat surface for buoyancy and entry motion. A rendering device is required for the Crest simulation and water queries. |

## Water settings

[环境配置](../../data/environment/environment.tres)维护水位与物理夹具，`data/island_water/` 存放岛屿配置和纹理。图形世界由[岛屿生成器](islet-environment.md)绑定相机和玩家。性能对照见[水体实测](../performance/water/README.md)。

生存入口注册全部目的地。落点或相机 144 米内、主动传送、驾驶或选预设时加载区域。共享模拟预留地图容量，渲染线程追加深度探针。直接加载的测试夹具保留全区。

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

F3 → Water 的 Overview 管理旅行、船、全局水体与泡沫，Crest 编辑当前预设。图形查询需独立 owner。注册保留 10 渲染帧，最多 7 个待处理结果。同一查询的连续位移求速度，另两点估算法线。用 `python tools/capture.py --script res://tests/test_crest_data.gd -- --island-only` 和 `python tools/capture.py --fixed-fps 60 --script res://tools/measure_island_water.gd -- fresh_label` 配对检查。

The custom engine uses `SlimeWaterQuery` to assemble and pack each batch, decode the 192-byte records and calculate normals and slopes in the asynchronous callback. The main thread checks registration generations and timestamps before calculating velocities. The GPU dispatch, sampling offsets and cadence stay unchanged. Engines without this class use the script path. Set `SLIME_NATIVE_WATER_QUERIES=0` before launch to force that path, or `SLIME_REQUIRE_NATIVE_WATER_QUERIES=1` when running `crest_data` to require the native parity test.

### 海岸、浅水与平面反射

- Island 共用一片海和一台相机。Beach 在动态波前读取入射波和 128 米、1024² 床面。独立 River 用 32 米、512² 网格和指定入流。`Shore foam` 控制岸边来源的保留比例，`Shallow simulation foam` 只缩放新增的曲率和流动泡沫。已发射泡沫继续衰减，破浪和局部输入叠加。切区与切预设保留会话设置。用 `python tools/capture.py --script res://tools/check_shallow_stage.gd` 分别验证。
- 入射高度在第 0 层，沙面近期覆盖在第 1 层。湿痕无补充时用 4 模拟秒消退，随 Beach 重置，不反馈天气或物理。表面交界淡出 0.2 米，体积不透明度由消光和光程决定。The sand material uses nine linear taps to reconstruct the dry-to-wet boundary from the original grid. Run `python tools/capture.py --fixed-fps 60 --script res://tools/check_wet_sand.gd` to check curvature, transition width and position across oblique moving boundaries.
- Island 镜面仅保留观察侧几何，沙、岩、树皮和叶片接收采样平面与侧别，湿石与焦痕仍用配置水位。主相机排除镜面专用几何。沙和树皮的 `SHORE_MIRROR_CLIP` 变体首次缓存，停用或切预设时恢复。河谷共用镜面，地面、树石、莎草、石木建筑同时进普通层和岸层（掩码 2）。
- Planar 的 Eco 最多复用一帧，容差取 1 厘米与视点离水面距离 2% 中较小值。移动、改视野、改尺寸、穿越水面、重新启用均按原分辨率刷新。其他预设沿用导入掩码和开关。用 `python tools/capture.py --fixed-fps 60 --script res://tests/test_island_lighting.gd` 检查上下两侧，GPU 跑 `tests/test_valley_play.gd` 检查批次、裁剪和湿润参数。

### Island presentation cadence

For an elevated dry viewer, the camera periodically samples opaque depth on a 64 × 40 grid before transparency. Two recent observations with no nearby surface allow a slower presentation rate. At 60 fps a distant surface (at least 80 m) publishes at 30 Hz. Only two consecutive hidden observations allow 1 Hz. The first visible observation after occlusion forces a fresh frame. The mesh, sampling origin, scale and LOD blend update together with the textures. Physics follows the current eye. Visibility checks continue every six frames. Material animation continues. Motion, camera changes, approaching water and stale observations return to full rate. These sparse observations can miss small openings, so the renderer continues drawing the surface.

Hulls, boiling and urgent probes keep full submissions active. With no live demand, hidden water can batch up to 1/15 s. Distant water and passive bodies in swash use a 1/30 s deadline. Shallow and river substeps remain on their original clocks between full submissions, using the last incident sample and deferring display work. Set `sea.schedule_water` to false for full rate, or `sea.local_floaters` to false to disable the passive-body approximation alone.

Island driftwood and loose pickups can reuse cached probe heights while far from both the player (24 m) and viewer (32 m when distant or hidden, 80 m otherwise). Each scheduled body uses one GPU position at the collider centre, without normal offsets or hull injection. While active it applies lift and drag centrally every physics tick and damps residual angular velocity. The preview batches observations at 30 Hz in swash or rapid vertical flow, 5 Hz in deeper water and 0.5 Hz for slow hidden drift. Closing distance, rapid body motion, grounding risk and stale observations restore the detailed probes. A valid centre bridges the wait for their first reply. A sleeping remote body without suspended buoyancy behind occlusion releases its queries until it wakes or returns to view. The local patch can drift from full simulation. See the [paired test](../performance/water/README.md) for measured errors.

Passive bodies in flat water and on the single centre probe can sleep after the configured Jolt sleep delay at a stationary pose with unchanged water height and flow. Repeated buoyancy forces would otherwise reset Jolt's timer. Keep the scheduled centre probe active even behind occlusion while support is suspended. Changed water samples, lost support, a return to detailed probes or a collision restore physics. Detailed hulls keep their original force and sampling paths. Run `./verify.ps1 floater_sleep driftwood water_entry` to check collisions, waves, currents, receding water and buoyancy.

For wet pickups in the detailed probe model, [CrestContacts](../../scripts/environment/crest_contacts.gd) refreshes the bow and stern requests in one native call. Both keys must still belong to the same body. First registration and an ownership mismatch use the full script submission. The alignment model, distant centre sampling and force application keep their original paths. Set `SLIME_NATIVE_PICKUP_HULLS=0` for script submission. Run `./verify.ps1 floater_batch` with `SLIME_REQUIRE_ACTIVITY_STEPS=1` for native equivalence and atomic fallback.

A sleeping remote pickup with zero immersion can also release its query above the island's upper water bound. Recheck the collider bottom, water bound, sleep state and viewer and player distances each physics tick. Keep the normal probe when water can reach the pickup. With at least six registered sleepers, the native pass checks those inputs together. The owner keeps the first rest transition, all wet pickups, hydration and visible offsets. Picking up an item or leaving the tree clears its registration. Set `SLIME_DRY_PICKUPS=0` to compare the per-item checks. Run `./verify.ps1 background_simulation floater_batch survival_transactions`.

In shallow water a sample with exactly zero transport velocity retains its original height or zero face velocity during advection. The height and peak passes use two scalar planes. The velocity pass combines the corrected height with the advected faces and mask. Shoreline expansion then reuses both planes. Beach performs four expansions and River performs eight. The last pass publishes height with the original display channels. The budget buffer records pump, drain, evaporation and clipping only when `solver.track_balance` is enabled before startup, as in `tools/check_shallow_stage.gd`.

### Optical ordering

[透明层注册、合成顺序与岸边复测](water-optics.md#optical-ordering)由主相机统一管理。

### Island underwater rendering

[水下渲染与验收](water-optics.md#island-underwater-rendering)包括天空、凝胶、体积、裁剪和显卡检查。

### Island contact waves

The active camera supplies the corrected XZ centre and height for simulation, surface and underwater sampling. The mesh combines a central patch and twelve rotated tiles per ring. Each ring doubles in size. The shader snaps the tiles, moves alternate vertices to the coarser grid and blends the displacement at the same time. Foam uses its own 256² slices at 30 Hz. Each slice samples its own snapped grid and can fetch history from the next coarser slice. Prewarming is on. Foam uses fade rate 0.8, strength 1, coverage 0.55, filter 2 and maximum 10.

Between Island foam ticks, an unchanged grid with no prewarming, blur or external foam sources can apply the foam cap and shelter masks in place. Reprojection and history copying resume on grid changes or a simulation tick. The wave, contact and buoyancy clocks are unchanged.

Players, rigid bodies and the visible surface share the camera cascades. Distant queries can use coarser cells. The camera teleport threshold is 100 m.

Each of the 16 FFT bands has nonzero modes only between −7 and +7 on each axis. The row transform stores those 15 rows after the full spatial output. The column transform supplies zeros for the omitted rows and writes every output texel. The local spectrum starts at `fft_texels()` of the global spectrum. The Island wake pass alternates two scratch slices, reads only the coarser wake and adds the current wake directly to the incident field. The shore distance pass can reuse that storage.

The 16 ocean bands feed nine view cascades. Dynamic Waves maintains nine 384² slices and reprojects their history when the view moves or changes scale. At base scale 4 the finest slice spans 16 m at 1/24 m per cell. After the ambient query, contact displacement combines from coarse to fine and is added once before foam, full queries and rendering. Horizontal and Clamp control the lateral displacement. The default spectrum uses 10 km/h wind. Dynamic Waves uses damping 0.05, Courant number 0.7, horizontal displacement 3 and a clamp of 0.3.

On Island each 8 × 8 group records whether any stored height or vertical velocity is nonzero. Propagation tests the source footprint after reprojection and advection. Empty footprints skip the wave stencil. New impulses, area inputs and coarser wakes still contribute. The renderer dispatches the original grids and skips work within the shader. Dynamic grids with partial groups and area sources as wide as the outer cascade in both axes use dense evaluation. When that input ends the next step rebuilds activity from the last field. Use `start(data, 1, false, false)` for a dense reference in local GPU tests.

The player drives a single SphereWaterInteraction at the body centre with the component defaults (radius 1 m, weight 1). It queries displacement and flow at a diameter of 2 m. Substep travel uses world velocity. Force uses clamped velocity minus sampled current once. Dynamic Waves and Foam handle the contact without a separate crossing impulse, particle system or contact foam source.

The independent FloatingObject query uses the component defaults (AfterAnimatedWaves, width 3 m, bottom offset −1 m). Drag uses the smallest wave velocity by magnitude from three samples plus flow once. The simple model applies cubic lift in metres with strength 10 and a cap of 100. The Godot adapter distributes the resulting translation uniformly over the soft body. It does not simulate rigid orientation torque.

Run `./verify.ps1 crest_data buoyancy slime_cargo`. For island measurements add `--contact-entry --entry-views`, `--wake-views` or `--steering` to separate fixed-rate runs of measure_island_water.gd. Add `-- --packets` to the water surface GPU fixture for component separation. See the [contact measurements and limitations](../../openspec/changes/adapt-crest-for-slime/contact-review.md).

Run `python tools/capture.py --script res://tests/test_water_surface.gd` for simultaneous impacts. Append `--surface` or `--contact-entry` to the matched play command for optics or a six-second drop. The separate `--calm-entry` check still requires a peak of at most 0.1 mm. See the [surface review](../../openspec/changes/adapt-crest-for-slime/surface-review.md).

### Coastal rock spray

The mainland cover projects its coastal rock meshes and the island projects its fixed Reef proxies into sparse 8 m tiles at Beach's 0.125 m spacing. On relocation or a rock edit, the active patch receives these heights in the second ground channel. Each Beach reset takes the higher of the terrain and rock cap. The original terrain cache, regional wind survey and river remain independent. As a height field, the bed treats overhangs as solid down to the ground.

After the Beach step, `crest_fields.glsl` reads a 32 m square around the camera at up to 15 Hz. It reports the strongest incoming wet flow per metre on steep mainland slopes or exposed rock faces through the buffer tail after the wind survey. The contact pass reads the wet side of the rock using the combined local bed.

`rock_spray.gd` rearms each world cell on retreat, combines nearby bursts and plays the existing spatial `pile_slap` cue for strong impacts. The particle shader applies gravity and horizontal drag toward the live Crest wind, converted from km/h to m/s. Run `tools/capture.py --fixed-fps 60 --script res://tools/check_rock_spray.gd` for the mainland cliff, beach and wind checks.

### Ocean regions

Weather passes a 48-tick history of liquid rain to the surface shader. Each exposed cell tests its own impact time, so falling drops can stop while older rings decay. Only shading changes. The wake solver and body queries receive no rain impulses. The precipitation draw samples the active displacement cascades and near-plane waterline. Its transmitted-air view is composed once by the water surface.

The riverbank uses the same displacement cascades to mask snow and impacts, including retained snow after precipitation stops. The bank's material history is independent of the shallow-water solver. Mobile weather receivers read the contact or buoyancy observation already collected for that body. They never insert another wave probe.

Island water takes the mean wind from weather. The speed in m/s is multiplied by 3.6 for Crest. Heading runs from +X toward +Z. Each FFT dispatch uses the latest mean, keeping the chosen spectrum and swell. Gusts remain local to airborne effects. Editing speed or heading on **Water → Crest** sets a water-only override. Loading a saved water slot or selecting Storm also overrides the wind. **Use island wind** restores the current mean. A reference sample keeps its authored wind until the player returns to Island.

On mainland maps the Island spectrum samples a GPU exposure grid at 2 m spacing with a 64 m margin. Five upwind rays survey terrain out to 76 m. The mean speed selects a mix of short and long fetch. Open approaches to land get a bounded increase, while headlands shelter coves and land limits wave growth offshore of a lee shore. These are game-scale approximations. The survey refreshes on direction, sea level or mainland bed changes. Camera travel and speed alone reuse it.

Each FFT band receives the response once before accumulation. The same displacement feeds Beach and the surface. The rule does not drive a current, edit the water column, or scale separate swell and contact wakes. Run `python -B tools/capture.py --fixed-fps 60 --resolution 960x540 --script res://tools/check_coastal_wind.gd` to check GPU fetch in the northern sound and sample water displacement under opposite headings and lighter wind.

The lake and river use directional normal detail and small broken highlights after the sea suppression. They vanish at zero speed. Rain rings and contact wakes remain independent. The river's shallow solver supplies its local water depth above the raised bed for wake propagation. Wind adds no current. Run `tests/test_weather_wind.gd` through `tools/capture.py --fixed-fps 60` for the turn, release, central lake and drifting swimmer checks.

旅行保留相机、玩家、背包和全局预设。远处角色暂停但保留节点。湖泊与海共面，先排除入射波、流和泡沫，再叠加局部尾迹。`Apply to ocean` 只重建 GPU 场，局部输入留在原区。查看瀑布等示例时要同时选中对应目的地和配置。见[导入限制](../../openspec/changes/archive/2026-12-15-add-parametric-water/implementation.md#standalone-scenes)。

The river valley uses the same sea datum with a separate 833 × 833 bed, current and shelter field sampled at 0.5 m on the mainland. The 128 m island Beach grid keeps its 1024 × 1024 samples. The standalone 32 m River reach keeps its 512 × 512 solver. On valley maps the example districts and River move together by −544 m along Z. Their demonstration geometry stays out of the kingdom view while the shared ocean remains active. F3 travel and boat control reveal the examples. Older island drafts retain their original coordinates.

On the mainland the camera reuses the 128 m Beach grid at 0.125 m spacing. Its origin snaps to 32 m intervals after 40 m of travel along either axis. Relocation and mainland grading reset the local solve, wet trail and pattern displacement. The fixed island raster follows the midpoint of the stretched west and east radii, snapped to the grid's quarter width. The west coast can move the simulation grid even outside the mainland tile. On reset, the incident pass samples both the island raster and triangular mainland bed in world coordinates and uses the higher ground. Island wet sand follows the simulation grid. Animated Waves supplies the incident height once, attenuated in sheltered water. As in Crest Shallow Water 1.4.7 `UpdateHeight`, only a positive difference adds water through the depth mask. Gravity and the boundary drain allow backwash. The display preserves elevations below still water. Thin, fast flows add foam and the wet trail darkens sand. Returning to the examples restores the original Beach bed. The independent River grid stays in place.

The solver keeps horizontal velocities on positive cell faces. `InjectFlow` samples those channels at the same UV with two mip levels. FlowLod reaches the surface at its own resolution and snapped origin (128² on Island). The surface samples the first cascade of each mesh pair at undisplaced vertices. Mainland foam and normal patterns retain Crest's two staggered one-second phases. For these patterns the port integrates each cell's velocity over each phase, so a reversal only changes subsequent travel. The incoming texture stores wave height in layer 0 Y, wet history in layer 1 R, pattern offsets in layer 0 XZ and layer 1 GB, and coverage and phase weight in the remaining channels. Physics queries still use instantaneous FlowLod. Run `tools/check_shallow_stage.gd`, `tools/check_shallow_glint.gd` and `tools/check_ocean_regions.gd` via `tools/capture.py --fixed-fps 60 --script res://tools/<name>.gd` for the shelf, shoreline highlight and published field checks.

F7 publishes an immutable copy of the mainland bed when grading changes. The render thread updates just the first optional bed in the existing map buffer. The unchanged island map and other districts keep their offsets. A GPU run of `tests/test_valley_editor.gd` compares the stored bytes with the generated field after removing and restoring the old lock.

Run `python tools/capture.py --fixed-fps 60 --script res://tools/check_ocean_regions.gd` to exercise GM travel, the full preset list, River flow, floating bodies, local effects and return to the main island.

### Editing

- 选频谱会移除 Storm 涌浪，Storm 同时载入两种波源和风参数。Reset FFT 只重载频谱，重置渲染器会清空局部区域，保留已存槽位。
- 玩家交互球跟随预设。船体用 Boats_Probes 首尾变换，模型 0 用探针，1 对齐过滤法线。Areas 只写已启用层，导入项只读。尺寸用米、偏航用度、流速用世界 XZ 米每秒。
- 每个渲染器独立保存调参与局部区域。读取前检查包哈希、渲染器和结构。`CrestWaterPreset` 在检查器读写本地槽，写入会覆盖所选槽位，需在游戏中加载才生效。

## Crest data provider

The field solver shares one shader and descriptor set across its compute pipelines. Specialization constant `FIELD_PASS` selects the normal depth, dynamic wave or incident wave update, or the Beach input and blend passes. Other operations and unavailable variants use the generic pipeline. Keep the coarse-to-fine wave barriers and restore the generic pipeline before unrelated work. A published held foam frame refreshes the existing 2D wind fetch once, with no cascade dimension. The wake replay in `tests/test_crest_data.gd` compares specialized tiled updates against generic dense updates.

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
