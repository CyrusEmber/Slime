# 阶段 2 背包与能量

## Why

让玩家在保留原地换形和体积健康系统的基础上，看清携带的资源与当前能量。

## What Changes

- 阶段 2 预览复用 JSON 灰盒。F 原地换形，E 收集，B 开关 3×3 半透明背包，生命核心居中，外围八格显示物品。
- 水形态的体内只显示一只背包。三种形态共用同一份物品数据。
- 屏幕常驻的能量条显示当前值和上限，能量由现有的体积换算。

## Capabilities

### New Capabilities

- `phase-two-backpack` — 跨形态背包菜单与能量显示。

## Impact

新增 `-Phase2` 预览入口。基地制作见[简易窑提案](../../prototype-slime-kiln/proposal.md)。
