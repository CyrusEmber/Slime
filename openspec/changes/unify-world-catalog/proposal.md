## Why

每种生物有独立蓝图，群系共享引用。统一 ID 和属性来源，消除配方、名册与生成器之间的重复维护。

## What Changes

- 注册 TerrainDef，定义物种公共字段、分类扩展、变体继承和逐字段来源校验。

- 用 Godot 自定义 Resource 和 Inspector 编辑 .tres 蓝图，WorldCatalog 按类型注册。
- 取消群系物种数量配额。保留已有内容和成年鹿、幼鹿行为。
- 统一 sika_deer 与 walled_town，兼容本地草稿。分开校验源文件和资源语义。

## Capabilities

### New Capabilities

- `world-catalog` — 每种生物有独立蓝图，群系共享引用。统一 ID 和属性来源，消除配方、名册与生成器之间的重复维护。

### Modified Capabilities

None.

## Impact

涉及 data、群系、PCG、编辑器、测试与验证入口。此阶段保持现有生成结果和渲染。
