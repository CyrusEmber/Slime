---
owner_files:
  - scripts/hero1/hero1_cloth.gd
  - scripts/hero1/hero1.gd
  - scripts/gen/pilgrim_load.gd
  - scripts/hero1/hero1_prebuilt.gd
  - tools/prebuild_hero1.gd
  - tests/test_hero1_prebuilt.gd
  - assets/shaders/hero1_halo.gdshader
  - assets/shaders/hero1_hollow.gdshader
  - assets/shaders/hero1_ember.gdshader
  - assets/shaders/hero1_flame.gdshader
  - assets/shaders/hero1_cinders.gdshader
  - scripts/hero1/hero1_cape.gdshader
  - scripts/hero1/hero1_wool.gdshader
  - scripts/hero1/hero1_cloth_motion.gdshaderinc
  - tools/probe_hero1_cloth.gd
  - tools/probe_hero1_run.gd
  - tools/probe_hero1_pilgrim.gd
  - tools/probe_hero1_rig.gd
  - scripts/hero1/hero1_vespers.gd
  - scripts/hero1/hero1_reconstruction.gd
  - assets/shaders/hero1_reconstruction.gdshader
  - scripts/hero1/hero1_sunset.gd
  - assets/shaders/hero1_sunset.gdshader
  - assets/shaders/hero1_sunset_ash.gdshader
  - assets/shaders/hero1_ash_motion.gdshader
  - assets/shaders/hero1_ash.gdshader
  - tools/probe_hero1_necklace.gd
  - scripts/hero1/hero1_assembly.gd
  - scripts/hero1/hero1_shadow.gd
  - tools/hero1_meshopt.py
  - tools/hero1_runtime.py
  - tests/test_hero1_runtime.py
  - addons/hero1_export/plugin.gd
  - addons/hero1_export/files.gd
  - scripts/hero1/hero1_assembly_cloth.gdshader
  - scripts/hero1/hero1_necklace.gd
  - scripts/hero1/hero1_twin_flame.gd
---

# Hero1 on the island and in the clothing preview

生存关卡的骑士在西露台窑炉旁。岛上和跑步预览读取 `production/runtime/hero1/`。只有明确采纳才更新骑士和晚祷的 GLB 与哈希清单，提交或恢复本地候选不影响运行版。

## Rig and export

[可编辑骨架](../../production/models/hero1/parts/rig/README.md)是 Hero1 → 人形骨架与绑定下的独立候选。GLB 含蒙皮身体和武器挂点，Blender 另含控制器和独立晚祷。岛上、跑步和行走预览沿用各自装配流程。

沿用下方布料探针的临时目录与 GPU 环境，运行 `python tools/capture.py --fixed-fps 60 --resolution 1280x720 --script res://tools/probe_hero1_rig.gd`。检查单骨架、所有网格蒙皮、三件衣物接入 GPU 布料后仍保留蒙皮，并测量风中下摆位移。

- 刚性件合批后，meshoptimizer 重排不透明三角形和顶点读取顺序。属性同步重排，保留绕序、未用接缝顶点、运行时材质槽和所有 UV。当前评审 GLB 提供位置与法线，布料坐标运行时生成。
- Windows 导出用 VS x64 C++ 工具编译 `engine/build.ps1` 准备的三个 meshoptimizer 例程。DLL 按源码摘要缓存在 `engine/.build`，运行发布版无需编译器。
- 仅全封闭、朝外、刚性且不透明的批次剔除背面。开放或混合表面、命名攻击叠层、布料、面甲和项链保持双面。动作和表面处理表与 Godot 加载器同步。
- 身体与剑用可见网格投影。实验 2.3 的 `scripts/hero1/hero1_shadow.gd` 增加内存且 GPU 收益不稳定，保持关闭。`hero1_sunset` 检查两处投影并拒绝辅助网格。Hero1 → 游戏内 → 骑士近景展示 2.1、2.2、2.4 组合，可与四个单项对照。

## Runtime assembly

| 时机 | 检查与回退 |
|---|---|
| 启动、重启 | `addons/hero1_export/files.gd` 对照清单和采纳的 `part.json` 检查 GLB。缺失或过期时告警并可回退到已核验的本地中间件。导出将选定的 GLB、部件配置和运行清单打包到 `res://assets/models/hero1/`，无需本地评审历史。 |
| 编辑器运行或导出前 | 离线装配缺失或过期时，插件无窗口执行 `tools/prebuild_hero1.gd`。忽略目录 `production/.local/hero1/prebuilt/` 存原生网格、关节局部变换、羊毛贴合、材质覆盖、蒙皮链条与静止握剑姿势。导出带原生资源、清单和回退源，无需额外场景。 |
| 生存关卡调度 | 保留 `WestTerrace/Hero1`。玩家、落点或镜头靠近时，[WorldLoad](../design/world/loading.md) 请求 `pilgrim_load.gd`。工作线程核验原生装配，失败回退 GLTF。每次返回由游戏线程挂载 `Visual` 并重绑天气。首次靠近启动披风求解器，用 `--verbose` 诊断。试验与预览保留原导入路径。 |

- `./verify.ps1 -Quick` 检查发布顶点流。`./verify.ps1 island_playground hero1_sunset` 检查出生、重启和握剑。
- `./verify.ps1 model_stream hero1_prebuilt hero1_sunset` 检查流式加载、装配和挥剑。单跑日落测试可加 `-- --prebuilt` 强制预构建路径。

`scripts/hero1/hero1.gd` uses the assembled resting pose and applies island weather to the armor. The running preview drives the same joint groups from its gait. Both draw four tapered gold arcs behind the hood, shade the cheek plates and apply the unlit hollow to surface 0 of `Visor/Helm_Coif`. Keep the inner steel on surface 2 of `Visor/Helm_Visor` intact. The standalone clothing probe still uses the combined fitting visor with its coif on surface 3.

The texture-free preview omits procedural roughness. For those finishes the shared assembly loader uses the V11 Principled values before weather is applied. Keep explicit roughness from later exports. The warm island fill uses render layer 11 on the armor and excludes the head, cloth, sword and sky. On the visor only the outer gold gets its polished finish back.

## Vespers and ember effects

`scripts/hero1/hero1_vespers.gd` fits both hands to the island sword at 0.893 and 0.969 m from its tip along local +Y. The walk preview shares the finger pivots and arm fit but keeps its one-handed shoulder carry. The island preserves the sword's steel and emissive crack materials. Both `Vespers/Ash` and the Sunset burst `ShedAsh` alternate dark grey flakes and dark red embers in world space. Keep both counts even for a 1:1 split. Embers pulse independently. `BladeMist` follows the blade in local space and stays out of the burst. Only the point leaves a fine gold arc. Check both wrists, the guard silhouette and the legibility of the cracks from the front and side after a sword or gauntlet revision.

Vespers V18 uses 20,966 triangles in game, including 2,656 for the crossed leather wrap. The reducer works from the unbatched model to preserve the broken sun as a separate mesh. Both blade shells retain their fracture boundaries. Two embedded PNGs carry the color, heat mask, object-space normal XY, roughness and metalness for both faces. Hero1 reads the emission scale from the GLB during reconstruction and Sunset. The adopted Blender model and board mesh retain the full relief. Review the matched renders under Hero1 → 建模 → 晚祷 → 减面对比.

The mist covers the ash and silver sections only. It fades over the last 60 mm before the 0.77 m cutoff measured from the tip. Keep the guard, grip and pommel clear. The inlay and fissures glow red during Sunset and return to dark red after cooling.

Run `./verify.ps1 hero1_embers` without the model GLBs to check the particle split, mist isolation and cleanup after a failed necklace fitting.

For split Vespers models, `sword.set_reconstruction(value)` clamps progress to 0–1. The silver mesh stays visible. The independent ash mesh uses a local mask from the slanted fracture to the tip. `GatheringAsh` follows the front during reconstruction. Mist and drifting embers fade in behind the moving front. After the blade reaches full length its enamel and embers cool over 1.65 seconds. Sunset can raise both to full brightness during cooling. Both swing previews grow the sword before the cut and retract it during recovery. The empowered pass adds heat inside the same mask. The earlier one-piece asset keeps its original behavior.

In a debug build, press `O` near the kiln to preview 残阳 or `Shift + O` for the same low sweep with ordinary lighting. The island calls `hero.swing_vespers(empowered)` once and ignores overlapping requests until recovery. The pose runs before necklace simulation. The empowered pass lights the pendant, guard and fissures together, records the last 0.48 seconds of the edge path and sheds ash in world space. This is a visual preview with no hit or heat transfer. Run `./verify.ps1 hero1_sunset island_playground` for grip alignment, pose parity, cleanup, repeat casts and restart.

## Cloth, fittings and materials

`scripts/hero1_wool.gdshader` uses a Caban nap on the hood and a quieter herringbone weave on the scarf. The scans come from [Poly Haven Caban](https://polyhaven.com/a/caban) and [Poly Wool Herringbone](https://polyhaven.com/a/poly_wool_herringbone), photographed by colormass and processed by Rico Cilliers, CC0. Read diffuse as sRGB, OpenGL normals and AO/roughness as linear data. The shader uses the [Charlie distribution with Neubelt visibility](https://google.github.io/filament/main/filament.html#materialsystem/clothmodel) for the brushed fibres. Keep the dark lining separate from the exposed nap. Compare the variants under Hero1 → 游戏内 → 盔甲与兜帽. V1 and V2 are the matched pair.

`tools/probe_hero1_cloth.gd` loads the fitting assets directly, leaving both generated entries unchanged. `scripts/hero1/hero1_cloth.gd` pins a 17 × 25 GPU Cloth Sim proxy at the cape's top seam (0.952 m). `scripts/hero1_cloth_motion.gdshaderinc` interpolates the displacement on the detailed cape. The rear hood and mantle sample the same shoulder motion over their skeletal animation, with the crown and face opening excluded. Their mask uses the cylindrical wool UVs from `tools/hero1_cloth.py`. The nape spring also receives the cape's wind and inertia. Particle readback is limited to the verification tools.

The cloth probe reads the frozen fitting in `production/.local/hero1/cloth/v3/` or the portable V3 copy in `production/models/hero1/parts/cloth/latest/`. Inside `./tools/with-temp.ps1` set the child process environment variable `SLIME_CLOTH_CAPTURE` to the absolute scratch directory and set `GODOT` to the executable. Use `python tools/capture.py --fixed-fps 60 --resolution 480x800 --script res://tools/probe_hero1_cloth.gd` for walking, braking, turning and wind. Append `-- --still-air` for the control.

The assembly loader binds the submitted armor on both sides, the necklace and the three cloth meshes. Assign new components to their joints in `scripts/hero1/hero1_assembly.gd`. The island starts the cape solver directly when wind is enabled. In the running preview the hidden V3 fitting supplies the animated head pose and cloth simulation.

The guard and pendant each have a `LivingFlame` mesh with independent motion and world-space cinders. Call `Vespers.light_guard` after parenting the sword, then advance the wearable after posing the sword. Both crests follow the same skill heat. Preserve the guard's rolled gold and burnished edges. Check both crests through ordinary and repeated empowered swings with `./verify.ps1 hero1_sunset`.

The necklace binds one `hero1_ember.gdshader` material per wearer to both `H1 · Pendant | Twin flame` surfaces. Keep the fracture and bezel on their original materials. The runtime `LivingFlame` mesh carries both tapered flames above the insets. Its `hero1_flame.gdshader` shares the inset clock, fire noise and energy. It bends the tips with pendant motion and raises them during sword skills. Set the [five flame controls](../design/world/hero1.md#双瓣圣火的调节) on `runner.wearable` before its next `advance(delta)`. The short-range light follows the pendant. Run `tools/probe_hero1_necklace.gd` headless to check the controls and chain motion, or on the GPU without `--stride` for a five-second close-up.

Both views generate cylindrical wool coordinates on the assembled hood and mantle in memory. `scripts/hero1/hero1_cloth.gd` rolls the lining behind the cheek guards, opens the hem at the jaw and turns it in at the collar. It rebuilds normals and tangents. The green vertex channel shades the lining and collar tucks. UV2 stores the opening distance and fold depth in millimetres for the hood, and the original fold height and front wrap weight for the collar. Check the front and 45-degree views under Hero1 → 游戏内 → 盔甲与兜帽 after changing the unwrap or visor.

When the assembled mantle ends behind the gorget, `front_wrap()` uses just the forward triangles of the V3 fitting in `assets/models/hero1/cloth.glb`. They share the assembled mantle’s motion and wool shader. Keep its nape, lining and the current hood. The extra panel is skipped when the assembly has its own full front.

## Capture and review

Record the full-body view with `python tools/capture.py --fixed-fps 60 --resolution 1280x720 --script res://tools/probe_hero1_run.gd`. Use `--script res://tools/probe_hero1_necklace.gd -- --stride` for the front view. Both require a GPU. Encode all 450 frames at 60 fps from `run/run_%03d.png` and `run_%03d.png` respectively. Keep the verified H.264 clips as `run_0.mp4` and `run_front.mp4` in `production/.local/hero1/run/<center.glb SHA-256>/` using the digest printed by each capture. The board hides earlier clips when the mesh changes.

For the [first encounter](../design/character-methods.md#第一件样片--溪边的无名英雄), use the same scratch setup with `python tools/capture.py --fixed-fps 60 --resolution 1280x720 --script res://tools/probe_hero1_pilgrim.gd`. The preview loads the latest assembly and Vespers, with a fixed camera 0.20 m above the floor. The script drives forward motion and plants the boots in world space. It checks reach, foot and grip drift, the halt, gaze, departure and cape. Encode `run_%03d.png` from the scratch root at 60 fps for 600 frames. Review frames 180, 360, 444 and 564 for the walk, stop, upward gaze and departure. This rehearsal leaves the island at rest.

Run `python tools/hero1_cloth_review.py <baseline-frame-directory>` inside the same block with Pillow, NumPy and imageio-ffmpeg. The baseline needs the full matched sequence. Save requested review evidence before leaving the block. Historical scripts beside the original run files still assume the old directory layout.

## Rebuilding Hero1 locally

Use `python tools/hero1_runtime.py --part assembly` or `--part vespers` after installing Blender and building the engine. The tool checks the adopted source, intermediate and runtime digests. An unadopted unit retains its packaged GLB. For a separate clean checkout set `SLIME_ENGINE_BUILD` to a trusted existing engine build directory containing the matching meshoptimizer source.
