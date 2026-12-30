---
owner_files:
  - scripts/slime/slime_controller.gd
  - scripts/core/physics_layers.gd
  - scripts/slime/slime_motion.gd
  - scripts/slime/motion_input.gd
  - scripts/slime/ground_motion.gd
  - scripts/slime_forms/physics_lod.gd
  - scripts/slime/slime_volume_motion.gd
  - scripts/debug/volume_motion_editor.gd
  - scripts/slime/xpbd_controller.gd
  - scripts/slime/slime_force_debug.gd
  - scripts/render/occlusion_debug.gd
  - scripts/slime_forms/gel_skin.gd
  - data/player_tets.json
  - data/presets/player_cage.json
  - scripts/slime/slime_anchor_crawl.gd
  - scripts/slime/slime_appearance.gd
  - scripts/slime/slime_cargo.gd
  - scripts/slime/slime_cargo_motion.gd
  - assets/shaders/slime_jelly.gdshader
  - assets/shaders/slime_jelly.gdshaderinc
  - assets/shaders/slime_jelly_body.gdshader
  - assets/shaders/slime_jelly_water.gdshader
---

# Slime (physics, impulse and jump)

[移动设计](../design/slime/movement.md) · [物理约束](../design/slime/physics.md) · [形态](forms.md) · [镜头](camera.md) · [声音](audio.md)

游玩软体用[自编译引擎](../../engine/README.md#play-the-game)。[slime_controller.gd](../../scripts/slime/slime_controller.gd) 共享支撑、动量、浮力和载荷采样，[xpbd_controller.gd](../../scripts/slime/xpbd_controller.gd) 驱动原生 `SlimeCage3D` 并处理软体跳跃。身体进树后读取 `body_center()`，节点位置始终在原点。`get_point_transform(i)` 返回世界坐标。

## Ground movement and slopes

- 开阔地由下半身剪切和压缩推进，上半身弹性跟随。转向时腹部沿输入向量过渡，急转和反向缩短步幅。脸朝向独立。制动和转向激发的上身回摆必须保持合力与合力矩平衡。跳跃、支撑、狭缝、水中和楼梯重置回摆。
- 接地用原始法线判断抓地，腹部姿态平滑跟随坡面并跨越短暂腾空。上坡走路按输入的上坡分量平方缩短剪切，30° 时最低半程。原生求解器消除已被摩擦抵消的切向位移。水平、松键、下坡保留材质摩擦。坡面静止姿态保持目标体积，支撑力回退不能授予跳跃资格。
- `grip_ramps` 上坡跑按坡度减小腹部压缩，松开跑步或落到其他表面时清除。`stair_flights` 使用连续碰撞坡和水平平台，踏步外观不提供独立支撑。普通斜坡不追加下滑制动。自动跨越限于有平顶的静态小台阶，最大 0.10 米。
- 调 [SlimeMotion.tres](../../data/SlimeMotion.tres) 的体积档位前先看[体积与地面移动](../design/slime/physics.md#体积与地面移动)。短软步幅只在平地有支撑时补偿。改原生求解器后运行 `./engine/build.ps1`。

- [轻量移动](../../scripts/slime/ground_motion.gd)共用一张占位表。软体写入解算后的中心，轻量个体按行动顺序检查支撑、扫掠和间距，成功后立即发布位置。读写位置和半径前核对实体代次。实体退出后允许清理旧行，旧行不再挡路。运行 `./verify.ps1 slime_crowd slime_physics_lod slime_drivers`。
- [群体物理](../../scripts/slime_forms/physics_lod.gd)按角色顺序行动，同序按实体编号。实时决策用 `submit_goal()` 提交当步目标，撤销时先调 `interrupt()`。漏交、换手或目标失效时不沿用旧输入。两种身体共用邻居筛选，软体只收方向，轻量个体提交前还要检查落地高度变化后的三维净距。

## Jump and pounce

轻点从未预压形态起跳。蓄力要求支撑，短暂离地暂停，漂浮清空缓冲。生存模式按[体积跳跃](../design/slime/movement.md#生存模式的体积跳跃)修正蓄力、首落回弹、射程与转向。离地后只修正一次剩余升高和助跑位移，按空载质量计算。空中不持续推进。落地吸收由控制器施加冲量，避免再用求解器阻尼重复吸收。

原始形态扑击复用有支撑的起跳。保留接地压缩，满蓄时去掉额外横扫以免单元翻转。蓄力中可短步移动，释放时方向输入优先于镜头前方，仅施加一次水平冲量。普通跳跃独立。水形态见[海岛攻击](forms.md#island-water-attacks)。

## Swimming and diving

- 漂浮时腹部相对水流快划慢收，松键停止推力并滑行。涉水接地、挤压和受限通道保留目标速度冲量。下潜先把升力限制到重力，再施加阻力和下潜输入，松开恢复浮力。
- 图形岛屿用 Crest FloatingObject，先刷新水面，再按动态波前的水高判断浸没，升阻力均摊到软体。[支撑和尾迹](water.md#island-contact-waves)分别采样。壳体未触水时不施力，零力也不要调用点力接口，以免重置睡眠。
- 无头载荷夹具才用等效排水量。携带期间质量和体积各算一次，释放后恢复刚体水力。球与形变三角面按相对速度碰撞，每帧最强冲击按质量回推周边点并限幅。空间不足时仅缩小显示。逐点静水压力会拉伸软体。

## Body geometry, pressure and contact

- The playable [GPU skin](../../scripts/slime_forms/gel_skin.gd) binds the 729 render vertices of `assets/models/slime_soft.obj` to 642 boundary particles. UV copies share their position and one-ring normal. The independent 1,280-triangle skin reads the completed step in world space. Inventory and support queries use the physical boundary. The shore and test-room presets keep the original ball.
- Playable soft forms have 642 boundary particles, 283 interior particles and 3,478 tetrahedra. The [batch builder](../../engine/native/controls.inc) fills 870 four-lane batches once per cage and preserves both sweep orders at every shared particle. [FEM XPBD](../../engine/native/fem.inc) uses a volume-preserving active rest shape, followed by damped shape recovery and contact. The 1,920 welded hinges remain available for fold diagnostics. `./verify.ps1 slot_crease` measures local dents during sustained forward input at the slot without Ctrl, even when every triangle still faces outward.
- The island uses `slime_jelly_body` for primitive and water forms with reflections off. With SlimeSSR on it selects `slime_jelly_water`. Warm the selected shader after slot choice. Switch shaders on the live material to preserve skin and cargo bindings. Keep both surfaces in the transparent pass and avoid writing the opaque SSS output. Verify with `tools/check_slime_ssr.gd` and `tools/check_world_load.gd`.

- 窄缝前中后探测相对墙面，横向收缩保持至脱离。低顶下压缩渐退但保留爬行速度。贴墙时减慢接近并展开接触侧，松键恢复。引擎升级后复查 Jolt 点半径、首次入空间、3 厘米地缝和主动挤压。
- 岸边夹具由 `scripts/gen/islet.gd::create_player_slime()` 使用 `data/presets/tunable_slime.json` 创建。游玩水形态走 `scripts/slime_forms/water.gd` 和 `data/slime_forms/water.tres`。湖岸、载荷与爬行夹具没有跳跃动作。输入设备应为 `-1`。
- F3 中压力与阻尼可即时预览，精度、刚度或基础质量变更会重建身体。基础质量不含体积和载荷。水形态写入 `user://slime_physics.cfg` 的 `water_slime`，跳跃单独保存。时间步是项目级设置。精度和顶点数同时上升时需复测成本。

## Force display

The F3 diagnostics row toggles native viewport occlusion and [occluder wireframes](../../scripts/render/occlusion_debug.gd) independently. Cyan marks terrain and orange marks structures. Wireframes remain visible with F3 closed. Hide them before profiling. Run `./verify.ps1 water_menu world_occlusion`.

In play, toggle **F3 → Forces**, then close F3 to keep the overlay while moving. The display reads the active XPBD body's published sample without changing the drive. It clears the five-second history when the body changes or the display is disabled. Run `./verify.ps1 slime_forces water_menu` for the contact measurements and menu toggle.

For static ground contacts with normal Y above 0.55, the solver sums tangential impulses and normal constraint impulses over all substeps and divides by the tick duration. The support estimate excludes restitution. Grip is the sum of the local Coulomb limits. Utilization sums the magnitudes of local friction impulses before dividing by the summed limit, so opposing forces can consume grip even when their net force is small. The dashed arrow represents capacity. Arrows use a shared scale within each frame and are projected onto the camera plane.

The downhill component projects the applied gravity force onto the support plane, falling back to the ground ray between contacts. The plot shows signed uphill friction (green), available grip (purple) and downhill gravity magnitude (orange). On flat ground the signed reference is world −Z. Moving objects, walls, buoyancy and other forces are outside this display.

## 5. How to verify

| 改动 | 在仓库根目录运行 |
|---|---|
| 基础运动和浮力 | `./verify.ps1 bounce movement landing push camera buoyancy` |
| 步态与坡道 | `./verify.ps1 slime_forces kingdom_stairs abbey kingdom_depths phase_one_water`。`tools/probe_slime_slopes.gd` 用 60 Hz 无头运行，观测 300 帧位移和松键后 120 帧漂移。 |
| 体积、蓄力和转身 | `./verify.ps1 volume_jump volume_motion water_menu pounce phase_one_water` |
| 折叠和爬行 | `./verify.ps1 xpbd_player slot_crease water_folds phase_one_slot tunnel_camera tunnel_side phase_three_loop`。隧道另用 Forward+ 复查折叠。 |
| 游泳和载荷 | [游泳回放](../../tools/probe_slime_swim.gd)、`./verify.ps1 slime_cargo`、`python tools/capture.py --fixed-fps 60 --script res://tools/measure_island_water.gd -- dive_check --dive` |

The landing test uses the island slime on the test-room floor. Key measured values include displacement > 0.3 m, cruise 1.5–4.0 m/s, tap jump rise > 0.15 m, bounce drift < 0.15 m over 12 launches, and submerged fraction 0.62 ± 10%.

The shore fixture uses the 2,562-vertex sphere from `assets/models/make_slime.py`. Volume 0.52247 m³ and surface area 3.13782 m² both come from `surface_get_arrays(0)`. Measured: `submerged_fraction=0.6059`, centre y `−0.109`, residual speed `0.026 m/s` after 5 s. Identical float height at 60 Hz and 120 Hz. Frame-rate check: `SLIME_DOUBLE_TICKS=1` doubles `physics_ticks_per_second` inside `tests/test_buoyancy.gd`.
