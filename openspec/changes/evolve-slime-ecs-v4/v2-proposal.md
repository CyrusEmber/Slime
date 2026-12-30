# Change: Slime 2.0 世界实体与 AI 批量执行

> Historical 2.0 record. [4.0 design](design.md) and [4.0 tasks](tasks.md) supersede the rollout and version dependencies below. Prior measurements keep their original scope.

## Why

我们希望一只动物走出画面、卸载模型、再次出现时仍是同一个游戏对象，也希望一群动物能用一次原生调用完成相同的计算。当前角色的存活依赖场景树，分级已经用 C++，却仍逐只调用。把每种动物或行为都做成一个 Processor，既解决不了离树销毁，也可能增加遍历和提交成本。

## What Changes

- 复用现有 SlimeECS、WorldObject、空间索引和物理回调。明确逻辑生命、表现绑定、存档身份三个期限，按对象需要选择。
- 以草甸动物为第一条可回退的路径。比较群组候选和逐只分级，保留行动顺序。将移动中的占位遍历与落点检测合为一次原生调用。独立验收无节点模拟。
- 以已接入的湖区锦鲤核对常驻模拟。优先隔离批次失败、限制跨区扫描并核算字段容量，再验证直接列访问、计算阶段复用和按需提交。补齐实际游玩证据后逐族推广。见[五阶段任务](v2-tasks.md#本轮执行顺序)。
- 在现有 C++ Query 和 Chunk 上分别试验 Chunk Fragment（块级调度信息）和行 Mask（块内参与掩码），再对照组合路径。沿用现有分级、错峰和唤醒规则，按实测决定保留哪种机制。见[块级与行级筛选实验](v2-design.md#9-块级与行级筛选实验)。
- 将其余 AI 和世界系统按实际工作分类接入。允许保留专用实现。只有同等行为下可重复减少端到端成本的计算才替换默认路径。
- 为并行保留清晰边界。先用已有串行顺序证明正确性与收益，再按实测决定是否增加任务。

## Impact

本变更新增 entity-execution 契约，沿用 [1.0 的数据契约和未完成项](../introduce-native-ecs/tasks.md)。首批修复涉及 WorldObject、活动运行时、分级、动物行动和觅食兔补充期，见[局部测量](burrow-measurements.md)。后续接入覆盖[居民静止提交](worker-measurements.md)、兔穴恢复与地下攻击的同一步保护。保留原有 C++ 分级、存档格式、场景和旧任务状态。跨服迁移、事务、通用任务图和引擎替换不在本轮范围内。

[架构方案](v2-design.md) · [执行契约](specs/entity-execution/spec.md) · [分阶段验收](v2-tasks.md) · [动物与湖区实测](animal-measurements.md) · [Lean 评审](lean-review.md)
