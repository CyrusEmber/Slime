## Why

生物、植物、岩石和收集品都需要从蓝图生成、查询、交互与释放。逐类复制这些流程会增加新内容的接入成本，逐株草创建节点又会破坏现有批处理。

## What Changes

- 以 WorldObject 公共模板覆盖所有生物、植被、岩石与矿物、收集品、建筑与设施。公共流程由模板实现，专属流程用浅层子类扩展，跨类行为由能力复用。
- 同一模板支持批量、响应式和活跃对象。沿用区域、聚落与遭遇控制器的所有权。
- 现有看板按能力提供公共预览与专属调试。用仅新增资源的测试内容验收复用。

## Capabilities

### New Capabilities

- `world-object-contracts` — 世界对象的创建、能力、运行方式、查询与释放。

### Modified Capabilities

None.

## Impact

衔接 unify-world-catalog 的定义与 unify-biome-contracts 的生成记录。unify-actor-contracts 负责生物专属执行。涉及 PCG、区域批处理、交互、存档接入和 addons/species_board。保持既有生成结果、存档、玩家控制与软体物理，不新增玩法。
