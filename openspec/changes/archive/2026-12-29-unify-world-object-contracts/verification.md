# 公共对象和角色迁移记录

## 覆盖范围

| 对象 | 所有者与实例键 | 执行和表现 | 验证 |
|---|---|---|---|
| 草、石、树干与树冠 | PropLod 批次、原始放置位置和类型 | MultiMesh 保留现有槽位，移动后仍按原位置查询 | world_object、procedural_props、beach_props、harvest_lod |
| 草甸树木、采集物 | Meadow Runtime 的记录 ID、资源袋的 object_key | strike 和 collect_item 由既有所有者提交，存档保留物品键，旧存档可缺省 | biome_meadow、companion_outing、form_station、home_berry_care |
| 建筑与玩家 | 房屋记录 ID、玩家控制器中的 player | 沿用房屋批处理与玩家换形，旧身体进入释放队列后句柄失效 | kingdom、form_inventory、phase_two_inventory |
| 居民和守卫 | 聚落或哨站的角色与初始位置或路线 | ActorLOD、HumanRoutine、ActionMotion，居民批量骨骼与守卫动画仍各自推进 | settlement_life、guard_contact、actor_lod |
| 草甸 | Runtime、Encounter 的记录 ID | 动物 drive、蹦蹦菇 sample 和独立 refresh_pose，遭遇控制器提交冲量 | meadow_animals、meadow_motion、biome_meadow、world_object |
| 森林 | Region 的记录 key | Actor.step、Pose.advance，Region 收取 contact | biome_forest |
| 湖泊 | Region 的候选键和成员序号 | Actor.step、Creatures.pose，区域结算事件 | biome_lake |
| 雪山 | Region 的记录 key | Actor.advance 与模型姿态，原接触信号 | biome_snow、species_board |
| 湿地 | Region 的 home.id | Encounter.advance 与 actor.pose，保留负载和牵引回调 | biome_wetland |
| 火山 | Region 的 site.key | Actor.advance 与 _pose，区域提交命中、点燃及释放 | biome_volcano |

## 试点复核

- 六处 LOD 身份和挂载逻辑复用 ActorLOD.attach。居民行走和步态时钟、蹦蹦菇的实际接触、雪狼与梅花鹿的运动均由游戏代码提供。展示模式仍保留按群系强制指定动作的分支。
- 看板测试复制鹿、白橡树、磨石和黏土资源并赋予新 ID。六群系按稳定放置键在原蓝图和兼容的 body_id 副本之间选择，保留原物种的地形规则和位置。world_catalog 对每种原蓝图使用 64 个键检查顺序独立性。biome_meadow 用种子 2485 生成新鹿与白橡树，逐条检查原放置，并在遭遇实例验证鹿读取新步幅。其他群系使用名册测试及原生成回归。
- 既有脚本基线和强制脚本复测均构建 6 次场景、复用 245 个植被单元、推进 7,924 步。场景构建 42.29 → 40.51 秒，模拟 65.89 → 62.27 秒。独立原生引擎复测分别为 41.48 和 58.34 秒。单次计时不能替代内存、绘制调用和驻留预算对照。
- 原生验证使用独立构建 contracts.mono.console.exe 和 SLIME_REQUIRE_ACTIVITY_STEPS=1。默认引擎缺少所需入口，未覆盖其可执行文件。脚本对照关闭 SLIME_NATIVE_ACTOR_LOD 和 SLIME_NATIVE_GAIT。
- 看板展示模式证据在 screenshots/temporary/actors/20261228-232414-species-board。两版截图和视频均使用相同行走输入。梅花鹿、雪狼分别逐步对照 90 步，蹦蹦菇对照 210 步四种刷新条件，居民使用铁匠工作和行走试点。尚缺居民完整日程和守卫战斗的看板逐步对照。

## 公共层增量测量

通过 `python tools/capture.py --resolution 1280x720 --script res://tools/measure_world_object.gd` 在 RTX 3060 Ti、Forward+ 上比较直接挂载和模板挂载。每轮使用相同的 4,096 个草石放置和 128 个带碰撞的蹦蹦菇，预热一组后交替顺序测五组，记录中位数。内存指 Godot 静态内存，步耗时指 180 步接触采样和姿态更新的每步均值，不代表全世界物理帧。

| 指标 | 直接 | 公共模板 | 差值 |
|---|---:|---:|---:|
| 节点 | 901 | 901 | 0 |
| 运行对象 | 1,033 | 1,161 | +128 |
| 静态内存增量（字节） | 4,086,860 | 4,329,696 | +242,836 |
| MultiMesh | 4 | 4 | 0 |
| 绘制调用 | 7 | 7 | 0 |
| 挂载（毫秒） | 6.320 | 7.542 | +1.222 |
| 每步（微秒） | 429.92 | 430.08 | +0.16 |
| 卸载后对象增量 | 0 | 0 | 0 |
| 卸载后内存增量（字节） | 1,148 | 1,148 | 0 |

独立绑定付出一次性分配成本。批量草石沿用原槽位，无逐实例绑定。此测量比较两种挂载方式，不能替代历史整岛性能基线。

## 本轮回归

- 补充对照通过 species_board、mainland_dragon、settlement_life。蹦蹦菇在游戏与预览实例重放 180 步接触序列，逐步核对冲量、动作、压缩、抬升和冷却，包含普通与警告弹跳。居民沿用现有回归范围。

- 原生 12/12，脚本 6/6。快速检查 224 项，跳过 17 项，无失败。两张生成场景仍与生成器一致。
- world_object 验证运动、时钟、交互的重复提交权以及缺少 IK 求解器时拒绝绑定。绑定失败后无残留。雪狼在运行接入时检查实际地面回调、腿和求解器。
- 展示模式继续允许强制指定动作。看板不再直接改写蹦蹦菇深度和火山角色私有时钟，湖泊动作采样由角色提供。蹦蹦菇跳跃和躲藏使用游戏的动作周期。临时看板 actors/20261229-002159-mushroom 已识别两版截图与视频，检查同帧及 0.67 秒位置。

## 验收状态

2026-12-29 用户确认已验收当前实现，同意两项变更归档。居民完整日程和守卫战斗的看板对照暂缓。角色清单中尚未完整记录的基线与专项对照保留原状态。
