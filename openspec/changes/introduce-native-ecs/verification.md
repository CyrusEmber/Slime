# 第一版验证记录

## 顺序与复现

1. 在 45fd1e3 基点写 OpenSpec、设计、迁移计划和证据采集入口，通过严格验证，录完六组旧版数据再改运行时。详见[测量契约与数据](measurements.md)。
2. 在现有 slime_jolt 模块注册原生类。通过 `./engine/build.ps1` 构建。曾遇到正在运行的 Godot 锁定可执行文件，等待退出后重新链接成功。验证使用工作区构建的新版定制引擎。
3. 按下表复测。运行 `./verify.ps1 -Quick` 并单独执行完整 Godot 用例清单。两项独立判定。原质量、物理步长、生成规则和失败退出条件保留。
4. 用 `openspec validate introduce-native-ecs --strict` 复核增量规范。保留变更包，等待用户验收。

## 第四阶段执行层复核

### 拾取物交互点

附加回归 `./verify.ps1 driftwood water_entry` 为 2/2。设置 `SLIME_NATIVE_PICKUP_HULLS=0` 后重跑 `./verify.ps1 floater_batch floater_sleep` 为 2/2，验证脚本回退。

使用 `./engine/build.ps1` 构建原生模块。设置 `SLIME_REQUIRE_ACTIVITY_STEPS=1` 后运行 `./verify.ps1 floater_batch floater_sleep survival_transactions background_simulation activity_backends`，5/5 通过。新增测试检查旋转与偏移、首次登记、末端归属冲突前不改写任何请求、回调换表和不同水域隔离。新路径不提交物理力，原有浮力、扭矩和唤醒断言保留。出生点逐步样本与顺序对照见[测量记录](measurements.md)。

### 草甸

通过 `./engine/build.ps1` 增量构建。初次编译在 meadow_processor.cpp 第 80 行因当前 Godot 的 Array 没有 make 方法而失败，改为 resize 后逐项赋值，最终引擎指纹前缀 fd5db3b3bb92。

`./verify.ps1 native_ecs activity_runtime biome_meadow biome_entry actor_lod activity_services survival_journal` 最终 7/7 通过。覆盖查询写入权限、跨块交换删除、临界距离、远处计时、区域隔离、命令提交、依赖图顺序与拒绝环、区域重建、同帧打断和存档往返。性能原始数据与适用范围见[测量记录](measurements.md)。本次未重跑全库或进行用户试玩，保留此前未通过项。

## 定向回归

各行可直接加在 `./verify.ps1` 后单独复跑。下列用例在接入期间均已通过。

| 用例 | 覆盖 |
|---|---|
| `native_ecs` | 4,000 步混合操作对照、跨域句柄、增量查询、读写、依赖、清空与复用、引用环和失败恢复 |
| `world_object activity_runtime actor_lod` | 视图绑定、释放、能力检查、静态放置、角色登记与调度 |
| `growth_dispatch region_jobs activity_journey` | 休眠与重建、到期派发、区域调度 |
| `survival_journal survival_transactions` | 旧档、拾取身份、冲突及交互结算 |
| `biome_meadow biome_forest biome_wetland biome_lake biome_snow biome_volcano species_board` | 六区各自玩法与注册 |
| `highland_entry biome_entry` | 独立山地样本接入、冲突、往返、预览和实际温带入口 |

## 仓库验证

`./verify.ps1 -Quick` 的本地化、资源检查、文档检查、两个生成场景一致性检查通过。Python 运行 224 项，报告 26 次失败、1 个错误、4 个跳过。失败集中于模型证据与评审。例子见 [test_model_review.py 第 85 行](../../../tests/test_model_review.py#L85) 缺少 references，第 47、120、185、204 行的证据检查和 [test_model_evidence.py 第 168 行](../../../tests/test_model_evidence.py#L168)。部分证据路径落在 temp/model-art。未更改模型、证据或测试门槛。没有旧版全套测试的结果，无法判定这些失败的引入时间。

### Godot 全量结果

Quick 失败后，将 `tests/run.py` 按完整模式分组排序的 207 个 GDScript 测试名传给 `./verify.ps1 -Tests`，保留四种折叠模式。107 次启动共 2,802.42 秒，**通过 200/210**，退出码 1。本次新增或改动的 9 个测试文件全部通过。未删减失败用例。

对十项失败分别使用相同的新引擎、数据和测试脚本，改为加载 45fd1e3 的 26 份被修改的业务脚本。通过临时目录中的 Git ZIP 和 Godot 资源包覆盖，逐文件确认未预缓存且读取的字节与 ZIP 一致。各项均在旧脚本下复现。前三项使用 60 固定帧率进行诊断，其余使用测试运行器的时间参数。此对照检验了脚本差异，未用旧引擎重跑整个测试集，因此无法排除原生构建或其他环境因素。

| 测试和定位 | 两侧观察到的失败 |
|---|---|
| [presets 第 17 行](../../../tests/test_presets.gd#L17) | [tunable_slime 第 5 行](../../../data/presets/tunable_slime.json#L5) 的 SquishSound.bus 期望 StringName |
| [bridge_camera 第 142 行](../../../tests/test_bridge_camera.gd#L142) | Valley/Biomes 下有碰撞体缺少 CameraBlocker |
| [ground_motion 第 47 行](../../../tests/test_ground_motion.gd#L47) | [动物初始化第 97 行](../../../scripts/ai/meadow_animal.gd#L97) 缺 fawn 配方，随后 AI 为空 |
| [abbey 返程](../../../tests/test_abbey.gd#L21) | 目标 (-11.26, -15.0)，均停在 (-11.30743, 2.202265, -12.50766) |
| [hero1_sunset 第 72 行](../../../tests/test_hero1_sunset.gd#L72) | Sunset swing, grip or light mismatch |
| [house_parts 第 356 行](../../../tests/test_house_parts.gd#L356) | capital、timber、pottery、mine 等地房屋清单数量断言失败 |
| [kingdom_depths 第 99 行](../../../tests/test_kingdom_depths.gd#L99) | 目标 (0, -17.46)，均停在 (-0.055283, -2.636043, -13.88263) |
| [mainland_editor 第 90 行](../../../tests/test_mainland_editor.gd#L90) | single layer across edits |
| [settlement_routes 第 119 行](../../../tests/test_settlement_routes.gd#L119) | capital_wing_11、capital_wing_15 等路线的相机连续性 |
| [weather_surfaces 第 196 行](../../../tests/test_weather_surfaces.gd#L196) | WestTerrace/Colony/Campfire 下有材质缺少天气响应 |

## 尚未验收

- 雪山和火山只完成与共享入口的契约、测试及区域挂接。两份独立样本在 2485 存在水平交叠，按优先权保留雪山并记录火山 other_owner。76 可同时挂接。普通大陆尚未产出专用地貌数据。[地貌约束](../../../docs/design/world/biome-roster.md#验收与记录)要求真实种子、可达上山与完整返程，不能把独立样本当作主地形。任务 3.4 保留。
- 玩法体验、长期性能和用户验收独立进行。

## 第三、四阶段合并后的验证

使用最终构建 81804892d1b0，运行以下定向回归。20 次启动，317.22 s，**23/23 通过**。第一轮的 200/210 属于合并前版本，不能用定向结果替代仓库全量结果。

```powershell
./verify.ps1 native_ecs world_object activity_runtime activity_services actor_lod growth_dispatch highland_entry biome_volcano biome_snow biome_meadow biome_entry region_jobs survival_transactions survival_journal activity_journey water_menu depths_encounters background_simulation activity_backends activity_sharing world_activity floater_batch floater_sleep
```

| 检查 | 结果 |
|---|---|
| 身份与释放 | 玩家换形保留身份，离树或销毁释放玩家键。调度器换世界重新解析宿主。Pickup 释放后可重取，旧请求失效。 |
| 世界合并 | 两个种子上的玩家、动物调度、物品、地块与草甸共用世界。预览不增加实体。一次 view 查询命中跨系统视图。火山独立样本接入时只清理自有实体。 |
| 局部恢复 | 草甸换视图保留句柄和剩余时间。其他区域计时不被推进。火山恢复不重复掉落。版本 1 和省略新增字段的版本 2 仍能读取。 |
| 原生列 | 后块溢出、块内负向溢出、极大步长、正负抵消和批量改写后累计溢出全部验证。失败不改变位置。局部快照不允许越界引用。 |
| 角色与视图 | 水菜单核对岛内原有调度器名单。地下遭遇沿用原始名称相位。休眠地块在交换删除后仍按离开顺序重建名单。 |

### 接入中发现并解决的失败

- [拾取取样](../../../scripts/slime_forms/resources.gd)在直接释放后读到了失效行，background_simulation 的 removed 失败。统一在 PREDELETE 和离树时先解除网格索引，再清理实体。
- [独立种植目录](../../../tests/test_survival_transactions.gd)复用游戏背包时占用正式地块键，primary_mesh 失败。只有调用 setup 的正式地块加入对应活动世界。
- [AI 名单](../../../tests/test_water_menu.gd)对照首次出现 persistent_performance 失败。临时诊断中有一次 180 s 超时。排查发现地下敌人绕过了统一入口，已将[地下遭遇](../../../scripts/gen/depths_encounters.gd)接入并复跑通过。
- 逐行安全检查让原生积分明显变慢。保留全部对照，最终版的检查和成本见[测量结果](measurements.md)。

### 最终快速检查

`./verify.ps1 -Quick` 退出码 1。本地化 0 个错误，18 个未静态引用提示。资源检查、文档漂移与两个生成场景一致性检查通过。Python 用例 224 项，75.254 s，26 次失败、1 个错误、4 个跳过。报告仍限于 test_model_review.py、test_model_evidence.py，定位见上方仓库验证。没有改动模型或降低断言。合并后未再次执行 210 项 Godot 全量用例。
