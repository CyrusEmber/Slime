## Why

大陆首版采用 4 × 4 km，统一物理范围、采样和地貌坡度的定义。

## What Changes

- 按预设多选 TerrainDef，配置启用状态、数量范围、目标面积权重和局部尺寸请求。

- 在 Inspector 编辑世界边界、区域、地貌剖面和分区采样策略。
- 以实测坡度区分火山与草原，验证混合精度接缝。

## Capabilities

### New Capabilities

- `world-scale` — 大陆首版采用 4 × 4 km，统一物理范围、采样和地貌坡度的定义。

### Modified Capabilities

None.

## Impact

依赖 unify-world-catalog。将当前大陆的生成参数集中到一份 WorldDef，沿用现有场景，旧尺寸只作回归基准。world-spatial-rules 消费范围，unify-biome-contracts 消费实测环境。
