## ADDED Requirements

### Requirement: 共享蓝图
目录 SHALL 以独立资源为物种权威定义，按 ID 查询并隔离实例状态。

#### Scenario: 跨群系复用
- **WHEN** 两个群系引用同一物种并设置不同权重
- **THEN** 两者读取同一尺寸，权重和实例状态互不影响

### Requirement: 可变名册
每类物种 SHALL 允许零至多个条目。物种归属按引用推导，挂载状态按世界预设推导。

#### Scenario: 新增或留空
- **WHEN** 森林增加第四种动物，另一群系无树且包含两种怪物
- **THEN** 有效引用均通过，不强制配额

#### Scenario: 目录与挂载
- **WHEN** 读取现有六群系及四种未归属动物
- **THEN** 报告四个已挂载群系、两个待满足条件的群系及四种无归属动物

### Requirement: 鹿的身份
野生动物、配方和名册 SHALL 使用 sika_deer，fawn 和 adult 为变体。

#### Scenario: 实例化
- **WHEN** 分别生成幼鹿和成年鹿
- **THEN** 均按 record.species 读取配方，按 record.variant 保留体型、姿态及行为

### Requirement: 聚落与地标
目录 SHALL 按配置验证占地和地块，capital 仅作为半径 580 m 且有外圈影响范围的地标。

#### Scenario: 庭院
- **WHEN** 启用完整城池的西侧庭院
- **THEN** 校验合并边界及对应建议地块，保留基础占地

#### Scenario: 旧草稿
- **WHEN** 本地草稿 kind 或 other 含 kingdom
- **THEN** 加载前迁移为 walled_town，仅保存新值。正式布局使用旧值时拒绝并提示替代名

### Requirement: 校验
检查器 SHALL 对缺文件、重复 ID、错误引用和缺少必需尺寸返回非零。

#### Scenario: 错误引用
- **WHEN** 群系引用未知物种
- **THEN** 报告资源路径、群系及未知 ID

#### Scenario: 正常目录
- **WHEN** 验证全部类型
- **THEN** 返回零并报告各类实际数量

### Requirement: 物种公共字段
SpeciesDef SHALL 校验 id、kind、name_key、模型或生成配方引用和分类能力。变体可空，放置时须解析 height_m、radius_m 和 layer。

#### Scenario: 梅花鹿动作与模型
- **WHEN** 查看梅花鹿蓝图并调整步幅或吃草角度后重新生成
- **THEN** 两种年龄均使用蓝图引用的模型和动作参数，无需编辑共享 JSON 路径

#### Scenario: 无变体
- **WHEN** 基础配方可加载且无变体
- **THEN** 直接使用基础定义，未归属任何群系也可注册

#### Scenario: 变体覆盖
- **WHEN** 幼体仅覆盖高度
- **THEN** 继承占地半径和层，不修改基础值或其他变体

#### Scenario: 放置数据缺失
- **WHEN** 只有可视树冠和树干碰撞数据且无占地推导定义
- **THEN** 返回非零并报告物种、变体、字段与来源

### Requirement: 字段归属
目录 SHALL 登记独立 TerrainDef，并对每个物种属性保留唯一可编辑来源或可追溯推导。

#### Scenario: 双写
- **WHEN** 同一尺寸同时由手填和生成器维护
- **THEN** 拒绝迁移并列出两处来源

#### Scenario: 地形复用
- **WHEN** 同一大陆用不同种子多次生成
- **THEN** 共用地形蓝图及内嵌剖面，结果互不回写

### Requirement: 规划元数据
规划 SHALL 通过显式值、离线元数据或轻量计算获取尺寸，禁止依赖完整场景或视觉网格。

#### Scenario: 禁用视觉构建
- **WHEN** 关闭视觉构建并查询物种和变体的放置尺寸
- **THEN** 合法定义仍返回确定结果，依赖环或来源缺失时报告字段并失败
