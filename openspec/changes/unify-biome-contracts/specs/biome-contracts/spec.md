## ADDED Requirements

### Requirement: 环境匹配
群系 SHALL 依据地形、水位、区域参数和热源提供的轻量环境采样和蓝图需求匹配，保留地貌独立性。

#### Scenario: 同山多群系
- **WHEN** 山脚、山腰、山顶满足不同条件
- **THEN** 允许分别生成草地、森林和雪地且高度连续

#### Scenario: 热源缺失
- **WHEN** 陡坡无火山热源
- **THEN** 拒绝火山生态并报告原因

### Requirement: 过渡资源
过渡 SHALL 允许 Inspector 配置宽度、曲线、通道和默认组合。

#### Scenario: 反向采样
- **WHEN** 从另一侧查询相同世界位置
- **THEN** 得到相同混合结果，未启用通道遵守主群系规则

#### Scenario: 三方交界
- **WHEN** 缺少专属配对规则
- **THEN** 使用默认过渡，权重非负且总和为一，实例不重复

### Requirement: 集成复核
发布 WorldPlan 前 SHALL 检查连通性、空间规则及生物环境条件。

#### Scenario: 道路整地
- **WHEN** 局部高度变化导致候选不再满足坡度限制
- **THEN** 更新采样并拒绝失效候选，必选条件失败交回规划器
