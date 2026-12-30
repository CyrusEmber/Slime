# Slime 项目架构 · 改代码前必读

**ECS 管实体身份和需要共享的状态，公共系统管一致性，玩法脚本决定行为。** 公共系统可以用 GDScript 实现。按职责划分同一文件中的函数，别把整个模块一起迁入 ECS。

## 改动放在哪一层

1. **先查谁能写。** 沿实际调用找到状态的唯一写入方。其他系统通过它查询或申请变更。多个系统只需读取同一结果时，先复用现有查询。需要跨节点保留身份、共享字段或批量处理时，再考虑接入现有世界的 ECS。
2. **再查哪些规则相同。** 输入、执行时机、顺序和失效条件都相同的操作可以共用。提取前说清能删掉哪次重复扫描、写入或校验。仅有相似的代码时，保留各自实现。
3. **把经常调整的选择留在脚本和配置。** 物种偏好、行为优先级、技能手感、配方、交互和表现可以独立调整。同一参数只维护一处，原生计算从调用方接收。新增 C++ 优化前按[性能对照](../performance/optimization.md#性能对照)计入准备、跨语言调用和提交成本。

## 按改动查代码

只沿本次涉及的路径读代码。先确认默认路径，区分实验开关、回退实现和正式行为。

| 改动 | 复用的入口与职责 | 留给玩法脚本的选择 |
|---|---|---|
| 实体与视图 | [Runtime](../../scripts/activity/runtime.gd) 的 `new_store`、`register_actor` 管世界存储和登记。[WorldObject](../../scripts/world/world_object.gd) 管绑定、校验和释放 | 何时生成、离场，离场后是否还有逻辑要推进 |
| AI 与移动 | [ActorLOD](../../scripts/ai/actor_lod.gd) 的 `begin`、`tick_tree` 管决策机会与动作推进。[控制权交接](../../scripts/slime_forms/control_transfer.gd) 校验双方身体 | 谁构成威胁、何时打断、追逃目标、技能与形态动作 |
| 感知与物品 | [Resources](../../scripts/slime_forms/resources.gd) 通过[空间索引](../../scripts/activity/spatial_index.gd)取候选，统一校验归属、占用、转移和消耗 | 食谱、距离、视线、等距取舍、搬运路线 |
| 环境与生命 | [热源快照](../../scripts/slime_forms/family_heat.gd)统一采样，[油膜反应](../../scripts/slime_forms/oil_reaction.gd)复用燃烧与消退计算 | 谁能点燃、如何逃离、受伤反馈和重聚行为 |
| 生长与生产 | [到期队列](../../scripts/activity/deadlines.gd)管取消和到期，[区域订单](../../scripts/activity/production.gd)管离场移交与一次结算 | 生长条件、产出、配方与工人动作 |
| 批量模拟与表现 | [锦鲤批次](../../scripts/biomes/lake/school.gd)通过[原生处理器](../../engine/modules/slime_jolt/lake_processor.cpp)校验并提交整批状态 | [湖区角色](../../scripts/biomes/lake/actor.gd)决定受惊、觅食、跃出水面和动作切换 |

## 修改时守住的边界

- **绑定失效。** 跨步保留实体句柄，执行时重新确认世界、代次、当前绑定和归属。节点可重绑，存储行可移动。旧回调不能操作新实体。读档按持久键重建绑定。
- **共享存储。** 同一世界的区域复用 [SlimeECS](../../engine/modules/slime_jolt/slime_ecs.cpp)。用 `compile_query` 声明所需字段与写权限。区域不能自行调用 `flush_changes` 提前提交其他区域的变更。改动存储时用 [native_ecs](../../tests/test_native_ecs.gd) 检查越权、行迁移和跨区域提交。
- **执行顺序。** 沿用[世界活动调度](../design/world/world-activity.md#职责与接口)。同一状态每步只有一方推进。前一个角色可能惊动下一个角色。保留原有打断、随机数消耗和事件顺序。
- **先取得物品，再产生效果。** 例如棕熊和兔子都用 `food_candidates`，各自决定可达性。行动时用原句柄调用 `consume_loose`，成功后才发出进食事件。河狸搬运资源木材通过 `claim_wood`、`release_wood`、`deliver_wood` 完成，中断也交给资源系统释放。

## 新增玩法时怎么接入

- **物品与输入。** [CargoInput.step](../../scripts/slime_forms/cargo_input.gd) 在拾取物物理处理之前分派输入。仓储投喂先记录物品的 `entity`，到达后通过 `serve_stored` 调用 `consume_stored(item, storage, entity)`。只有原容器成功扣除原物品才能结算。搬运者离开世界后只允许清理自己的木材占用。见[背包事务](../modules/inventory.md#背包事务)。
- **野生动物。** [WildFood.berry](../../scripts/biomes/wild_food.gd) 供棕熊和草甸兔子判断野生浆果资格。距离、视线和等距选择各自保留。其他物种先核对食谱再复用。
- **热量与浮力。** 热源和接收者挂在所属世界的 Activity 根节点下，按[热量接口](../modules/inventory.md#oil-fruit)参与本世界采样。浮力休眠的玩家距离由 [PickupBatch](../../scripts/environment/rigid_water_body.gd) 提供给原生和脚本路径。
- **生产。** 先检查产物定义。产物创建失败时保留已付原料对应的剩余工时。成功后才确认完成、更新计数或标记生产点已用。见[工坊与区域订单](../modules/inventory.md#valley-workshops)。

## 验证

`./verify.ps1 -Quick` 自动运行[散落物写入检查](../../tests/test_pickup_ownership.py)和[架构检查](../../tests/test_world_boundaries.py)。静态检查识别已列出的字段与调用形式。动态引用、重绑、回调顺序和跨世界请求仍需运行相应用例，如 `./verify.ps1 slime_claims home_berry_care food_index heat_snapshot region_jobs floater_batch`。

修改共享能力时，验证实际调用方和失效路径。评审时检查新增一种玩法需要改几处、旧的重复工作删掉了什么，以及错误写入能否被接口或测试拦住。
