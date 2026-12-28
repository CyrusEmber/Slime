## Why

居民、守卫和草地动物已经共用活动调度。其余群系的创建、移动和姿态入口各异，看板还要按群系补写位移与动作时间。相同角色在预览和游戏中可能走出不同的步态，新增角色也需要修改多处。

## What Changes

- 在 unify-world-object-contracts 的公共模板上扩展生物能力。人类 NPC、动物和魔物按需组合决策、运动、动作、接触、身体和表现。身份、查询和释放沿用公共模板。
- 分离影响玩法的身体状态和视觉姿态。将调度、步态度量和看板模式配置化，保持既有默认行为。
- 复用 World Activity、Schedule、Actor LOD、现有行为树、运动和骨骼求解。保留各角色的更新频率、物理行为及玩法阈值。
- 在公共看板扩展生物调试项。展示模式复用动作与姿态，模拟模式复用完整游戏执行路径。
- 先验证居民、梅花鹿、雪狼和蹦蹦菇，再逐批覆盖守卫及六群系其余角色。

## Capabilities

### New Capabilities

- `actor-contracts` — 角色接口、能力声明、调度接入及游戏与看板一致性。

### Modified Capabilities

None.

## Impact

涉及 scripts/ai、scripts/activity 的现有调用方、六个群系、角色蓝图和 addons/species_board。与 unify-world-catalog 共享资源引用，与 unify-biome-contracts 在角色生成记录处交接。保留现有 ID、存档、场景与玩家控制。无需等待新大陆或空间规则落地。
