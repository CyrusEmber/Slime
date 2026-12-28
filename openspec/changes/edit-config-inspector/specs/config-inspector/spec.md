## ADDED Requirements

### Requirement: Native resource editing
人工调节的配置 MUST 支持从 Godot 文件系统直接打开各自的 .tres，使用原生检查器编辑并保存。固定结构字段 MUST 提供明确类型与功能分组。

#### Scenario: Edit kiln timing without a scene
- **WHEN** 设计者未打开场景，双击巢穴资源，修改以秒为单位的烧制时间并保存
- **THEN** 重开资源后数值保持，重新生成两个场景并运行后窑炉使用新值，无需选择节点或执行 JSON 写回

#### Scenario: Edit structured parameters
- **WHEN** 设计者展开训练路线中的墙体与颜色
- **THEN** 位置和尺寸可用向量控件调整，颜色可用颜色选择器调整，无需手填字典键

### Requirement: Ownership by gameplay function
配置 MUST 按玩法归属。训练路线、巢穴、成长、同伴、战斗和油液反应 MUST 覆盖原三份阶段配置的全部有效字段，每项只有一个可编辑来源。

#### Scenario: Independent spawn locations
- **WHEN** 仅修改训练关出生点
- **THEN** 训练关使用新位置，巢穴出生点与路线内部出生点保持原值

#### Scenario: Preserve effective settings
- **WHEN** 使用迁移后的默认资源加载游戏
- **THEN** 油液覆盖结果、形态配方与前置条件、体积上限、同伴行为参数和战斗数值与迁移前一致，移除旧阶段 JSON 后仍可加载

#### Scenario: Reject invalid references
- **WHEN** 换形配方引用未知物品
- **THEN** 报错指出对应配置与无效引用，未通过校验的数据不会替换已生效的生存表

### Requirement: Shared definitions and independent instances
运行时 MUST 保持资源定义与实例状态分离，场景生成器 MUST 保持原有两个场景且不引入纯配置节点。

#### Scenario: Two instances share a definition
- **WHEN** 两个实例引用同一份成长配置，其中一个损失体积
- **THEN** 另一个实例的体积和共享的出生体积均保持不变

#### Scenario: Preserve procedural generation
- **WHEN** 使用相同种子和默认环境配置分别运行迁移前后的 PCG
- **THEN** 基础风向、地形与物种分布保持一致，编辑临时天气不会改写资源
